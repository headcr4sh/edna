// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import assert from "node:assert/strict";
import { once } from "node:events";
import { appendFile, mkdtemp, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { it } from "node:test";
import { injector } from "@kayahr/di";
import { resetRootScopeAsync } from "@kayahr/scope";
import { WebSocket } from "ws";

import { Edna } from "../main/Edna.ts";
import type { CommanderMessage, SessionPage } from "../main/common/protocol.ts";
import { journalOptions } from "../main/journal.ts";
import { WebServer } from "../main/server/WebServer.ts";

async function next(socket: WebSocket): Promise<CommanderMessage> {
    const [ bytes ] = await once(socket, "message", { signal: AbortSignal.timeout(3000) });
    return JSON.parse(String(bytes)) as CommanderMessage;
}

it("serves only browser assets, watches from the replay cursor and publishes committed changes on demand", { timeout: 15000 }, async () => {
    const directory = await mkdtemp(join(tmpdir(), "edna-http-"));
    const previousPath = process.env.EDNA_DB;
    let socket: WebSocket | undefined;
    let stop: (() => Promise<unknown>) | undefined;
    try {
        process.env.EDNA_DB = join(directory, "test.db");
        injector.setValue({ directory }, journalOptions);
        const file = join(directory, "Journal.2026-01-01T120000.01.log");
        await writeFile(file, '{"timestamp":"2026-01-01T12:00:00Z","event":"LoadGame","FID":"F1","Commander":"First","Credits":500}\n');
        const edna = await injector.getAsync(Edna);
        await edna.readJournal();
        const server = await injector.getAsync(WebServer);
        const url = await server.start(0);
        const html = await (await fetch(url)).text();
        assert.match(html, /type="importmap"/);
        assert.match(html, /@kayahr\/harmless\/jsx-runtime/);
        assert.doesNotMatch(html, /ed-journal/);
        for (const resource of [ "/lib/main/client/app.js", "/public/app.css", "/node_modules/@kayahr/harmless/lib/main/index.js" ]) {
            assert.equal((await fetch(url + resource)).status, 200);
        }
        for (const resource of [ "/data/edna.db", "/lib/main/CommanderConsumer.js", "/node_modules/ws/browser.js", "/package.json" ]) {
            assert.equal((await fetch(url + resource)).status, 404);
        }
        const sessions = `${url}/api/commander/sessions`;
        assert.equal((await fetch(`${sessions}?offset=-1`)).status, 400);
        assert.equal((await fetch(sessions, { headers: { Origin: "https://example.org" } })).status, 403);
        const endpoint = `${url.replace("http:", "ws:")}/ws`;
        const blocked = new WebSocket(endpoint, { origin: "https://example.org" });
        const [ rejection ] = await once(blocked, "error");
        assert.match(String(rejection), /403/);

        socket = new WebSocket(endpoint, { origin: url });
        await once(socket, "open");
        const subscribe = '{"type":"subscribe","topic":"commander"}';
        socket.send(subscribe);
        assert.deepEqual(await next(socket), {
            topic: "commander", type: "initial", data: { name: "First", active: true, credits: 500 }
        });
        // A change written while the HTTP listener starts must reach the client.
        await appendFile(file, '{"timestamp":"2026-01-01T12:00:01Z","event":"BuyAmmo","Cost":100}\n');
        stop = edna.watchJournal();
        assert.deepEqual(await next(socket), { topic: "commander", type: "update", data: { credits: 400 } });
        await appendFile(file, '{"timestamp":"2026-01-01T12:00:02Z","event":"Shutdown"}\n');
        assert.deepEqual(await next(socket), { topic: "commander", type: "update", data: { active: false } });
        const page = await (await fetch(sessions)).json() as SessionPage;
        assert.equal(page.commander, "First");
        assert.equal(page.sessions[0].endCredits, 400);
        assert.equal(page.more, false);

        await appendFile(file, '{"timestamp":"2026-01-01T12:00:03Z","event":"LoadGame","FID":"F2","Commander":"Second","Credits":18}\n');
        assert.deepEqual(await next(socket), {
            topic: "commander", type: "initial", data: { name: "Second", active: true, credits: 18 }
        });
        const second = await (await fetch(sessions)).json() as SessionPage;
        assert.equal(second.sessions.length, 1);
        assert.equal(second.sessions[0].startCredits, 18);
        socket.send('{"type":"unsubscribe","topic":"commander"}');
        socket.ping();
        await once(socket, "pong");
        await stop();
        stop = undefined;
        await appendFile(file, '{"timestamp":"2026-01-01T12:00:04Z","event":"BuyAmmo","Cost":5}\n');
        const received = next(socket);
        await edna.readJournal();
        socket.send(subscribe);
        assert.deepEqual(await received, {
            topic: "commander", type: "initial", data: { name: "Second", active: true, credits: 13 }
        });
    } finally {
        socket?.terminate();
        await stop?.();
        await resetRootScopeAsync();
        if (previousPath == null) {
            delete process.env.EDNA_DB;
        } else {
            process.env.EDNA_DB = previousPath;
        }
        await rm(directory, { recursive: true, force: true });
    }
});
