// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import { DatabaseSync, type SQLOutputValue, type StatementSync } from "node:sqlite";
import { parentPort, workerData } from "node:worker_threads";

import type { ConnectionOptions, Request } from "./protocol.ts";

const port = parentPort!;
const options = workerData as ConnectionOptions;
const db = new DatabaseSync(options.path, { readOnly: options.readOnly, timeout: 5000, readBigInts: true });
const cache = new Map<string, StatementSync>();
const bigIntColumns = new Set(options.bigIntColumns);
const retained = new WeakMap<StatementSync, Set<string>>();

function version(): number {
    return Number(db.prepare("PRAGMA user_version").get()?.user_version);
}

function checkSchema(): number {
    const { migrations, applicationId } = options;
    const current = version();
    if (migrations != null && current > migrations.length) {
        throw new Error(`Database schema ${current} is newer than supported version ${migrations.length}`);
    }
    if (applicationId != null) {
        const id = Number(db.prepare("PRAGMA application_id").get()?.application_id);
        if (id !== applicationId && (id !== 0 || current !== 0 || db.prepare("SELECT 1 FROM sqlite_schema LIMIT 1").get() != null)) {
            throw new Error("Database belongs to a different application");
        }
    }
    return current;
}

function initialize(): void {
    if (options.readOnly) {
        db.exec("PRAGMA query_only=ON");
        return;
    }
    // Reject incompatible files before making any persistent changes.
    checkSchema();
    db.exec("PRAGMA journal_mode=WAL; PRAGMA synchronous=FULL; PRAGMA foreign_keys=ON");
    if (options.migrations == null && options.applicationId == null) {
        return;
    }
    db.exec("BEGIN IMMEDIATE");
    try {
        const migrations = options.migrations ?? [];
        const current = checkSchema();
        if (options.applicationId != null && current === 0) {
            db.exec(`PRAGMA application_id=${options.applicationId}`);
        }
        for (let i = current; i < migrations.length; i++) {
            db.exec(migrations[i]);
            db.exec(`PRAGMA user_version=${i + 1}`);
        }
        db.exec("COMMIT");
    } catch (error) {
        if (db.isTransaction) {
            db.exec("ROLLBACK");
        }
        throw error;
    }
}

function prepare(sql: string): StatementSync {
    let stmt = cache.get(sql);
    if (stmt == null) {
        stmt = db.prepare(sql);
        if (cache.size >= 256) {
            cache.delete(cache.keys().next().value!);
        }
        cache.set(sql, stmt);
    }
    return stmt;
}

// Keep IDs exact without forcing callers to use bigint for small counts.
function integer(value: number | bigint): number | bigint {
    return Number.isSafeInteger(Number(value)) ? Number(value) : value;
}

// Inspect source columns once per SELECT so aliases keep their type too.
function wideColumns(stmt: StatementSync): ReadonlySet<string> {
    let names = retained.get(stmt);
    if (names == null) {
        names = new Set<string>();
        if (bigIntColumns.size > 0) {
            for (const { column, table, name } of stmt.columns()) {
                if (column != null && (bigIntColumns.has(column) || bigIntColumns.has(`${table}.${column}`))) {
                    names.add(name);
                }
            }
        }
        retained.set(stmt, names);
    }
    return names;
}

function row(values: Record<string, SQLOutputValue>, wide: ReadonlySet<string>): Record<string, SQLOutputValue> {
    for (const key of Object.keys(values)) {
        const value = values[key];
        if (typeof value === "bigint" && !wide.has(key)) {
            values[key] = integer(value);
        }
    }
    return values;
}

function execute(request: Request): unknown {
    switch (request.op) {
        case "control":
            // A conflict with the ROLLBACK policy may already have ended the transaction.
            if (request.sql.startsWith("ROLLBACK") && !db.isTransaction) {
                return;
            }
            return db.exec(request.sql);
        case "batch": {
            if (!db.isTransaction) {
                throw new Error("Write batch outside a transaction");
            }
            const statements = request.sql.map(prepare);
            for (const [ index, args ] of request.rows) {
                statements[index].run(...args);
            }
            return;
        }
        case "run": {
            const result = prepare(request.sql).run(...request.args);
            return { changes: Number(result.changes), lastInsertRowid: integer(result.lastInsertRowid) };
        }
        case "get": {
            const stmt = prepare(request.sql);
            const result = stmt.get(...request.args);
            return result == null ? undefined : row(result, wideColumns(stmt));
        }
        case "all": {
            const stmt = prepare(request.sql);
            const wide = wideColumns(stmt);
            return stmt.all(...request.args).map(values => row(values, wide));
        }
        case "close":
            db.close();
            return;
    }
}

try {
    initialize();
} catch (error) {
    db.close();
    throw error;
}
port.on("message", (request: Request) => {
    try {
        port.postMessage({ value: execute(request) });
        if (request.op === "close") {
            port.close();
        }
    } catch (error) {
        port.postMessage({ error });
    }
});
port.postMessage({ value: undefined });
