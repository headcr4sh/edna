// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import { AsyncLocalStorage } from "node:async_hooks";
import { mkdir } from "node:fs/promises";
import { dirname, resolve } from "node:path";

import { Connection } from "./Connection.ts";
import type { Request, SqlValue, Write, WriteResult } from "./protocol.ts";

/**
 * Settings for a file-backed SQLite database.
 */
export interface DatabaseOptions {
    /** Number of concurrent read-only connections. Defaults to two. */
    readers?: number;

    /** Flush queued writes after this many statements. Defaults to 100. */
    batchSize?: number;

    /** Trusted SQL scripts for versions 1 to N, without transaction control statements. */
    migrations?: readonly string[];

    /** Optional positive 31-bit SQLite application ID checked before migration. */
    applicationId?: number;

    /** Integer columns to keep as bigint even for small values. Accepts column and table.column names. */
    bigIntColumns?: readonly string[];
}

/** One SQL result row. Integers outside JavaScript's safe range are returned as bigint. */
export type Row = Record<string, SqlValue>;

/** A FIFO of exclusive connection leases. */
class Pool {
    /** All connections in this pool. */
    readonly #connections: Connection[];

    /** Connections ready for immediate use. */
    readonly #idle: Connection[];

    /** Requests waiting for the next free connection. */
    readonly #waiting: Array<(connection: Connection) => void> = [];

    public constructor(connections: Connection[]) {
        this.#connections = connections;
        this.#idle = connections.slice();
    }

    async #acquire(): Promise<Connection> {
        return this.#idle.pop() ?? new Promise(resolve => { this.#waiting.push(resolve); });
    }

    /** Runs a task on one connection and always returns it to the pool. */
    public async use<T>(action: (connection: Connection) => Promise<T>): Promise<T> {
        const connection = await this.#acquire();
        try {
            return await action(connection);
        } finally {
            const next = this.#waiting.shift();
            if (next == null) {
                this.#idle.push(connection);
            } else {
                next(connection);
            }
        }
    }

    /** Waits for queued work before closing every connection. */
    public async close(): Promise<void> {
        await Promise.all(this.#connections.map(async () => (await this.#acquire()).close()));
    }
}

/** A write transaction or nested savepoint on the exclusively leased writer. */
class Session {
    /** Writer shared with the enclosing transaction. */
    public readonly writer: Connection;

    /** Only the outer transaction can commit chunks. */
    public readonly nested: boolean;

    /** Distinct SQL strings in the current packet. */
    readonly #statements = new Map<string, number>();

    /** Statement indices and arguments in execution order. */
    #rows: Array<[number, readonly SqlValue[]]> = [];

    /** Last submitted packet, awaited before dependent statements or commit. */
    #pending?: Promise<void>;

    /** A nested savepoint temporarily owns the connection. */
    public suspended = false;

    /** Reject late work inherited through asynchronous callbacks. */
    public finished = false;

    public constructor(writer: Connection, nested: boolean) {
        this.writer = writer;
        this.nested = nested;
    }

    /** Enqueues writes and applies backpressure once the next packet is ready. */
    public add(writes: readonly Write[], limit: number): void | Promise<void> {
        let previous: Promise<void> | undefined;
        for (const [ sql, args ] of writes) {
            let index = this.#statements.get(sql);
            if (index == null) {
                index = this.#statements.size;
                this.#statements.set(sql, index);
            }
            this.#rows.push([ index, args ]);
            if (this.#rows.length === limit) {
                previous = this.#pending;
                this.#submit();
            }
        }
        return previous;
    }

    #submit(): void {
        const request: Request = { op: "batch", sql: [ ...this.#statements.keys() ], rows: this.#rows };
        this.#statements.clear();
        this.#rows = [];
        const send = (): Promise<void> => this.writer.send(request);
        this.#pending = this.#pending == null ? send() : this.#pending.then(send);
        // Keep the rejection for flush(), even if the worker fails while the caller is still collecting rows.
        void this.#pending.catch(() => undefined);
    }

    /** Flushes the tail and propagates any failure in the pipeline. */
    public async flush(): Promise<void> {
        if (this.#rows.length > 0) {
            this.#submit();
        }
        await this.#pending;
    }

    /** Discards queued writes and waits for submitted packets before rollback. */
    public async discard(): Promise<void> {
        this.#rows = [];
        await this.#pending?.catch(() => undefined);
    }
}

/**
 * Asynchronous SQLite facade with one writer and independent WAL readers.
 * Each transaction owns the writer across awaits. Queries in its async context see pending writes.
 */
export class Database implements AsyncDisposable {
    /** File opened by all workers. */
    public readonly path: string;

    /** Independent reader leases. */
    readonly #readers: Pool;

    /** Serializes top-level writes and transactions. */
    readonly #writer: Pool;

    /** Current transaction for this asynchronous call chain only. */
    readonly #context = new AsyncLocalStorage<Session>();

    /** Target number of statements per worker message. */
    readonly #batchSize: number;

    /** Shutdown promise shared by concurrent callers. */
    #closing?: Promise<void>;

    private constructor(path: string, writer: Connection, readers: Connection[], batchSize: number) {
        this.path = path;
        this.#writer = new Pool([ writer ]);
        this.#readers = new Pool(readers);
        this.#batchSize = batchSize;
    }

    /**
     * Opens a database, applies pending migrations atomically and starts the readers.
     *
     * @param filename - Path to a persistent database file.
     * @param options  - Worker and schema settings.
     * @returns The open database.
     *
     * @throws If the configuration or schema is incompatible or a connection cannot be opened.
     */
    public static async open(filename: string,
            { readers = 2, batchSize = 100, migrations, applicationId, bigIntColumns }: DatabaseOptions = {}): Promise<Database> {
        if (!filename || filename === ":memory:") {
            throw new Error("A shared SQLite database file is required");
        }
        if (!Number.isSafeInteger(readers) || readers < 1 || !Number.isSafeInteger(batchSize) || batchSize < 1) {
            throw new RangeError("Reader count and batch size must be positive integers");
        }
        if (applicationId != null && (!Number.isInteger(applicationId) || applicationId < 1 || applicationId > 0x7fffffff)) {
            throw new RangeError("Invalid SQLite application ID");
        }
        const path = resolve(filename);
        await mkdir(dirname(path), { recursive: true });
        const writer = await Connection.open({ path, readOnly: false, migrations, applicationId, bigIntColumns });
        const pool: Connection[] = [];
        try {
            for (let i = 0; i < readers; i++) {
                pool.push(await Connection.open({ path, readOnly: true, bigIntColumns }));
            }
            return new Database(path, writer, pool, batchSize);
        } catch (error) {
            await Promise.all([ writer, ...pool ].map(connection => connection.close()));
            throw error;
        }
    }

    #session(): Session | undefined {
        const session = this.#context.getStore();
        if (session?.finished || session?.suspended) {
            throw new Error("Transaction is no longer active in this context");
        }
        if (this.#closing != null && session == null) {
            throw new Error("Database is closed");
        }
        return session;
    }

    async #execute<T>(request: Request): Promise<T> {
        const session = this.#session();
        if (session != null) {
            await session.flush();
            return session.writer.send(request);
        }
        const pool = request.op === "run" ? this.#writer : this.#readers;
        return pool.use(connection => connection.send<T>(request));
    }

    /**
     * Queries all matching rows on a free reader or the current transaction.
     *
     * @param sql  - A single read statement with positional placeholders.
     * @param args - Bound values.
     * @returns Matching rows.
     */
    public all<T = Row>(sql: string, args: readonly SqlValue[] = []): Promise<T[]> {
        return this.#execute({ op: "all", sql, args });
    }

    /**
     * Queries the first matching row.
     *
     * @param sql  - A single read statement with positional placeholders.
     * @param args - Bound values.
     * @returns The first row or undefined.
     */
    public get<T = Row>(sql: string, args: readonly SqlValue[] = []): Promise<T | undefined> {
        return this.#execute({ op: "get", sql, args });
    }

    /**
     * Executes a single write, after flushing any queued writes in this transaction.
     *
     * @param sql  - SQL statement.
     * @param args - Bound values.
     * @returns Affected row count and last inserted row ID.
     */
    public run(sql: string, args: readonly SqlValue[] = []): Promise<WriteResult> {
        return this.#execute({ op: "run", sql, args });
    }

    /**
     * Queues ordered writes in the current transaction. Return or await the result for bounded buffering.
     * Parameters must remain unchanged until the transaction flushes.
     *
     * @param writes - SQL statements and positional arguments.
     * @returns A promise when a previous packet needs to finish, otherwise nothing.
     *
     * @throws If called outside a transaction.
     */
    public batch(writes: readonly Write[]): void | Promise<void> {
        const session = this.#session();
        if (session == null) {
            throw new Error("Batch writes require a transaction");
        }
        return session.add(writes, this.#batchSize);
    }

    /**
     * Runs a serialized transaction. Nested calls use savepoints. Await each nested transaction before continuing.
     *
     * @param action - Operations to commit together.
     * @returns The result of the action after commit.
     *
     * @throws If the action or a statement fails. Uncommitted writes are rolled back.
     */
    public async transaction<T>(action: () => T | Promise<T>): Promise<T> {
        const parent = this.#session();
        if (parent == null) {
            return this.#writer.use(writer => this.#transaction(writer, action, false));
        }
        parent.suspended = true;
        try {
            await parent.flush();
            return await this.#transaction(parent.writer, action, true);
        } finally {
            parent.suspended = false;
        }
    }

    async #transaction<T>(writer: Connection, action: () => T | Promise<T>, nested: boolean): Promise<T> {
        const session = new Session(writer, nested);
        const control = (sql: string): Promise<void> => writer.send({ op: "control", sql });
        await control(nested ? "SAVEPOINT nested" : "BEGIN IMMEDIATE");
        try {
            const result = await this.#context.run(session, action);
            session.finished = true;
            await session.flush();
            await control(nested ? "RELEASE nested" : "COMMIT");
            return result;
        } catch (error) {
            session.finished = true;
            await session.discard();
            await control(nested ? "ROLLBACK TO nested; RELEASE nested" : "ROLLBACK");
            throw error;
        }
    }

    /**
     * Commits a completed chunk and starts another transaction without giving up the writer.
     * Previous chunks survive a later rollback.
     */
    public async commitAndContinue(): Promise<void> {
        const session = this.#session();
        if (session == null || session.nested) {
            throw new Error("Only an outer transaction can commit a chunk");
        }
        await session.flush();
        await session.writer.send({ op: "control", sql: "COMMIT; BEGIN IMMEDIATE" });
    }

    /** Stops accepting new work and drains the connection pool. */
    public async close(): Promise<void> {
        if (this.#context.getStore() != null) {
            throw new Error("Cannot close a database from its transaction");
        }
        this.#closing ??= Promise.all([ this.#readers.close(), this.#writer.close() ]).then(() => undefined);
        await this.#closing;
    }

    /** @inheritdoc */
    public async [Symbol.asyncDispose](): Promise<void> {
        await this.close();
    }
}
