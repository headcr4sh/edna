// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import { Worker } from "node:worker_threads";

import type { ConnectionOptions, Reply, Request } from "./protocol.ts";

/**
 * Owns one worker and matches its ordered replies to pending requests.
 */
export class Connection {
    /** Worker running the synchronous SQLite connection. */
    readonly #worker: Worker;

    /** FIFO of reply handlers, beginning with the connection handshake. */
    readonly #pending: Array<(reply: Reply) => void> = [];

    /** Terminal worker failure, also reported to future requests. */
    #failure?: Error;

    private constructor(options: ConnectionOptions) {
        const filename = import.meta.url.endsWith(".ts") ? "./worker.ts" : "./worker.js";
        // This is always a module file, even when the caller uses node --input-type=module.
        this.#worker = new Worker(new URL(filename, import.meta.url), { workerData: options, execArgv: [] });
        this.#worker.on("message", (reply: Reply) => this.#pending.shift()?.(reply));
        this.#worker.on("error", (error: Error) => this.#fail(error));
        this.#worker.on("exit", () => this.#fail(new Error("SQLite worker stopped")));
    }

    #fail(error: Error): void {
        this.#failure ??= error;
        for (const receive of this.#pending.splice(0)) {
            receive({ error: this.#failure });
        }
    }

    /**
     * Starts a worker and waits for its connection and migrations.
     *
     * @param options - Settings for the connection.
     * @returns The ready connection.
     */
    public static async open(options: ConnectionOptions): Promise<Connection> {
        const connection = new Connection(options);
        await connection.#exchange();
        return connection;
    }

    #exchange<T>(request?: Request): Promise<T> {
        return new Promise<T>((resolve, reject) => {
            if (this.#failure != null) {
                reject(this.#failure);
                return;
            }
            if (request != null) {
                this.#worker.postMessage(request, []);
            }
            this.#pending.push(reply => {
                if ("error" in reply) {
                    reject(reply.error);
                } else {
                    resolve(reply.value as T);
                }
            });
        });
    }

    /**
     * Executes one request on the owning worker.
     *
     * @param request - Command and bound parameters.
     * @returns The worker result.
     */
    public send<T>(request: Request): Promise<T> {
        return this.#exchange(request);
    }

    /** Closes SQLite before releasing the worker. */
    public async close(): Promise<void> {
        if (this.#failure == null) {
            await this.send({ op: "close" });
        }
    }
}
