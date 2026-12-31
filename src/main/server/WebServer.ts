// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import { randomBytes } from "node:crypto";
import { readFile } from "node:fs/promises";
import { type IncomingMessage, type ServerResponse, createServer } from "node:http";
import { extname, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { injector } from "@kayahr/di";
import { WebSocket, WebSocketServer } from "ws";

import { type Change, type Message, type SessionPage, type Topic, encode, pageSize } from "../common/protocol.ts";
import { EdnaDatabase } from "../EdnaDatabase.ts";
import { FleetData } from "./FleetData.ts";
import { readGameSessions } from "./gameSessions.ts";

// Both src/main/server and lib/main/server resolve to the project root.
const root = fileURLToPath(new URL("../../../", import.meta.url));
const modules = [ "di", "harmless", "observable", "scope", "signal" ];
const directories = [
    "/lib/main/client/", "/lib/main/common/", "/node_modules/symbol-observable/es/",
    ...modules.map(name => `/node_modules/@kayahr/${name}/lib/main/`)
];
const contentTypes: Record<string, string> = {
    ".js": "text/javascript; charset=utf-8", ".css": "text/css; charset=utf-8", ".svg": "image/svg+xml",
    ".ttf": "font/ttf", ".txt": "text/plain; charset=utf-8"
};

async function loadDocument(): Promise<string> {
    const html = await readFile(resolve(root, "public/index.html"), "utf8");
    const { imports } = JSON.parse(await readFile(resolve(root, "importmap.json"), "utf8")) as { imports: Record<string, string> };
    const browser = Object.fromEntries(Object.entries(imports).filter(([ key ]) =>
        key === "symbol-observable" || modules.some(name => key === `@kayahr/${name}` || key.startsWith(`@kayahr/${name}/`))));
    return html.replace("<!-- importmap -->",
        `<script type="importmap" nonce="__NONCE__">${JSON.stringify({ imports: browser }).replaceAll("<", "\\u003c")}</script>`);
}

function send(socket: WebSocket, message: Message): void {
    if (socket.readyState !== WebSocket.OPEN) {
        return;
    }
    if (socket.bufferedAmount > 1024 * 1024) {
        socket.terminate();
        return;
    }
    socket.send(encode(message));
}

function difference<T extends object>(before: T, after: T): Partial<T> | undefined {
    if (before === after) {
        return undefined;
    }
    let changes: Partial<T> | undefined;
    for (const key of Object.keys(after) as Array<keyof T>) {
        if (before[key] !== after[key]) {
            changes ??= {};
            changes[key] = after[key];
        }
    }
    return changes;
}

function topic(value: unknown): value is Topic {
    return value === "commander" || value === "ships" || value === "carrier";
}

function connect(socket: WebSocket, source: FleetData): void {
    const topics = new Set<Topic>();
    let unsubscribe: (() => void) | undefined;
    let previous = source.current;
    let fid = source.fid;

    function update(): void {
        const changes: Change[] = [];
        for (const key of topics) {
            const data = source.current[key];
            const reset = fid !== source.fid || (key !== "commander" && previous[key].id !== source.current[key].id);
            if (reset) {
                changes.push({ topic: key, type: "initial", data } as Change);
            } else {
                const patch = difference(previous[key], data);
                if (patch != null) {
                    changes.push({ topic: key, type: "update", data: patch });
                }
            }
        }
        previous = source.current;
        fid = source.fid;
        if (changes.length === 1) {
            send(socket, changes[0]);
        } else if (changes.length > 1) {
            send(socket, { type: "batch", changes });
        }
    }

    socket.on("error", () => socket.terminate());
    socket.on("close", () => unsubscribe?.());
    socket.on("message", (bytes, binary) => {
        let message: unknown;
        try {
            message = binary ? null : JSON.parse(bytes.toString());
        } catch {
            socket.close(1007, "Invalid JSON");
            return;
        }
        if (typeof message !== "object" || message == null || !("topic" in message) || !topic(message.topic) || !("type" in message)) {
            socket.close(1008, "Unknown subscription");
        } else if (message.type === "subscribe") {
            if (!topics.has(message.topic)) {
                previous = source.current;
                fid = source.fid;
                topics.add(message.topic);
                unsubscribe ??= source.subscribe(update);
                send(socket, { topic: message.topic, type: "initial", data: source.current[message.topic] } as Change);
            }
        } else if (message.type === "unsubscribe") {
            topics.delete(message.topic);
            if (topics.size === 0) {
                unsubscribe?.();
                unsubscribe = undefined;
            }
        } else {
            socket.close(1008, "Unknown operation");
        }
    });
}

/** Loopback server for the Harmless client, session queries and live subscriptions. */
export class WebServer implements AsyncDisposable {
    readonly #http = createServer();
    readonly #sockets = new WebSocketServer({ noServer: true, maxPayload: 4096 });
    readonly #database: EdnaDatabase;
    readonly #source: FleetData;
    #html = "";

    /** @internal */
    public constructor(database: EdnaDatabase, source: FleetData) {
        this.#database = database;
        this.#source = source;
        this.#http.on("request", (request, response) => {
            this.#serve(request, response).catch((error: unknown) => {
                console.error(error);
                response.writeHead(500).end();
            });
        });
        this.#http.on("upgrade", (request, socket, head) => {
            if (request.url !== "/ws" || !this.#allowed(request) || request.headers.origin !== `http://${request.headers.host}`) {
                socket.end("HTTP/1.1 403 Forbidden\r\nConnection: close\r\n\r\n");
                return;
            }
            this.#sockets.handleUpgrade(request, socket, head, client => connect(client, source));
        });
    }

    /** Opens the listener and returns its local URL. Port zero selects a free port for tests. */
    public async start(port: number): Promise<string> {
        this.#html = await loadDocument();
        await new Promise<void>((complete, fail) => {
            this.#http.once("error", fail);
            this.#http.listen(port, "127.0.0.1", () => {
                this.#http.off("error", fail);
                complete();
            });
        });
        const address = this.#http.address();
        if (address == null || typeof address === "string") {
            throw new Error("Missing HTTP listener address");
        }
        return `http://127.0.0.1:${address.port}`;
    }

    #allowed(request: IncomingMessage): boolean {
        const { host, origin } = request.headers;
        const port = request.socket.localPort;
        const suffix = port === 80 ? "" : `:${port}`;
        return (host === `127.0.0.1${suffix}` || host === `localhost${suffix}`) && (origin == null || origin === `http://${host}`);
    }

    async #serve(request: IncomingMessage, response: ServerResponse): Promise<void> {
        response.setHeader("Cache-Control", "no-store");
        response.setHeader("X-Content-Type-Options", "nosniff");
        response.setHeader("Cross-Origin-Resource-Policy", "same-origin");
        if (!this.#allowed(request)) {
            response.writeHead(403).end();
            return;
        }
        if (request.method !== "GET" && request.method !== "HEAD") {
            response.writeHead(405, { Allow: "GET, HEAD" }).end();
            return;
        }
        const url = new URL(request.url ?? "/", "http://localhost");
        const path = url.pathname;
        if (path === "/" || path === "/index.html") {
            const nonce = randomBytes(16).toString("base64");
            response.setHeader("Content-Security-Policy", `default-src 'self'; script-src 'self' 'nonce-${nonce}'; `
                + `connect-src 'self' ws://${request.headers.host}; frame-ancestors 'none'; base-uri 'none'; object-src 'none'`);
            response.writeHead(200, { "Content-Type": "text/html; charset=utf-8" }).end(this.#html.replaceAll("__NONCE__", nonce));
            return;
        }
        if (path === "/api/ships" || path === "/api/carrier/visits") {
            const data = path === "/api/ships" ? await this.#source.getShips() : await this.#source.getVisits();
            response.writeHead(200, { "Content-Type": "application/json" }).end(encode(data));
            return;
        }
        if (path === "/api/commander/sessions") {
            const offset = Number(url.searchParams.get("offset") ?? 0);
            if (!Number.isSafeInteger(offset) || offset < 0) {
                response.writeHead(400).end();
                return;
            }
            const { fid, current } = this.#source;
            const sessions = fid == null ? [] : await readGameSessions(this.#database, fid, pageSize + 1, offset);
            const page: SessionPage = { commander: current.commander.name, sessions: sessions.slice(0, pageSize), more: sessions.length > pageSize };
            response.writeHead(200, { "Content-Type": "application/json" }).end(JSON.stringify(page));
            return;
        }
        const browserModule = path.endsWith(".js") && directories.some(dir => path.startsWith(dir));
        const type = contentTypes[extname(path)];
        if (!type || !/^\/[\w@./-]+$/u.test(path) || path.includes("..") || (!browserModule && !path.startsWith("/public/"))) {
            response.writeHead(404).end();
            return;
        }
        const file = await readFile(resolve(root, path.slice(1))).catch(() => null);
        if (file == null) {
            response.writeHead(404).end();
        } else {
            response.writeHead(200, { "Content-Type": type }).end(file);
        }
    }

    /** @inheritdoc */
    public async [Symbol.asyncDispose](): Promise<void> {
        for (const socket of this.#sockets.clients) {
            socket.terminate();
        }
        this.#sockets.close();
        await new Promise<void>(done => this.#http.close(() => done()));
    }
}

injector.setClass(WebServer, { inject: [ EdnaDatabase, FleetData ] });
