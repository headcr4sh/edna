// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import assert from "node:assert/strict";
import { mkdtemp, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, beforeEach, describe, it } from "node:test";

import { Database } from "../main/index.ts";

const create = "CREATE TABLE items (id INTEGER PRIMARY KEY, label TEXT UNIQUE)";
const insert = "INSERT INTO items VALUES (?, ?)";
const select = "SELECT * FROM items ORDER BY id";

describe("Database", { timeout: 15000 }, () => {
    let directory: string;
    let file: string;

    beforeEach(async () => {
        directory = await mkdtemp(join(tmpdir(), "edna-db-"));
        file = join(directory, "test.db");
    });
    afterEach(async () => { await rm(directory, { recursive: true, force: true }); });

    it("migrates in order, rejects newer schemas and rolls back failed upgrades", async () => {
        {
            await using db = await Database.open(file, { migrations: [ create ] });
            await db.run(insert, [ 1, "original" ]);
        }
        const upgrade = "ALTER TABLE items ADD COLUMN value INTEGER DEFAULT 42";
        await assert.rejects(Database.open(file, { migrations: [ create, upgrade, "BAD SQL" ] }), /syntax/i);
        {
            await using db = await Database.open(file, { migrations: [ create ] });
            assert.deepEqual(await db.get("PRAGMA user_version"), { user_version: 1 });
            assert.deepEqual(await db.get(select), { id: 1, label: "original" });
        }
        {
            await using db = await Database.open(file, { migrations: [ create, upgrade ] });
            assert.deepEqual(await db.get("PRAGMA user_version"), { user_version: 2 });
            assert.deepEqual(await db.get(select), { id: 1, label: "original", value: 42 });
        }
        await assert.rejects(Database.open(file, { migrations: [ create ] }), /newer/);
    });

    it("orders packets and flushes before reads without exposing uncommitted changes", async () => {
        await using db = await Database.open(file, { migrations: [ create ], batchSize: 2 });
        const started = Promise.withResolvers<void>();
        const release = Promise.withResolvers<void>();
        const work = db.transaction(async () => {
            for (let id = 1; id <= 11; id++) {
                await db.batch([ [ insert, [ id, String(id) ] ] ]);
            }
            assert.equal((await db.all(select)).length, 11);
            started.resolve();
            await release.promise;
            return 123;
        });
        await started.promise;
        try {
            const results = await Promise.all([ db.all(select), db.get(select), db.get("PRAGMA query_only") ]);
            assert.deepEqual(results, [ [], undefined, { query_only: 1 } ]);
            await assert.rejects(db.get("INSERT INTO items VALUES (50, 'wrong') RETURNING id"), /readonly/i);
        } finally {
            release.resolve();
        }
        assert.equal(await work, 123);
        assert.equal((await db.all(select)).length, 11);
    });

    it("uses savepoints for nested writes and serializes independent callers", async () => {
        await using db = await Database.open(file, { migrations: [ create ] });
        await Promise.all([
            db.transaction(async () => {
                db.batch([ [ insert, [ 1, "one" ] ] ]);
                await assert.rejects(db.transaction(async () => {
                    await db.run(insert, [ 2, "undo" ]);
                    await db.commitAndContinue();
                }), /outer transaction/);
                await db.transaction(async () => {
                    await db.run(insert, [ 2, "two" ]);
                });
                assert.equal((await db.all(select)).length, 2);
            }),
            db.transaction(async () => {
                assert.equal((await db.all(select)).length, 2);
                await db.run(insert, [ 3, "three" ]);
            })
        ]);
        await assert.rejects(db.transaction(async () => {
            await db.transaction(() => db.run(insert, [ 4, "four" ]));
            throw new Error("outer failure");
        }), /outer failure/);
        assert.deepEqual((await db.all(select)).map(row => row.id), [ 1, 2, 3 ]);
    });

    it("retains earlier chunks and rolls back a whole failed packet", async () => {
        await using db = await Database.open(file, { migrations: [ create ], batchSize: 2 });
        await assert.rejects(db.transaction(async () => {
            await db.run(insert, [ 1, "persist" ]);
            await db.commitAndContinue();
            await db.batch([ [ insert, [ 2, "undo" ] ], [ insert, [ 3, "persist" ] ] ]);
            await db.batch([ [ insert, [ 4, "never" ] ] ]);
        }), /UNIQUE/);
        assert.deepEqual(await db.all(select), [ { id: 1, label: "persist" } ]);
        await db.run(insert, [ 2, "recovered" ]);
    });

    it("retains configured integer IDs through aliases while keeping flags and counts numeric", async () => {
        await using db = await Database.open(file, { migrations: [ create ], bigIntColumns: [ "items.id" ] });
        const query = "SELECT id AS itemId, 1 AS active, count(*) AS id FROM items";
        const expected = { itemId: 0n, active: 1, id: 1 };
        await db.transaction(async () => {
            await db.run(insert, [ 0n, "First" ]);
            assert.deepEqual(await db.get(query), expected);
        });
        assert.deepEqual(await db.all(query), [ expected ]);
    });

    it("preserves large integers and closes after queued requests", async () => {
        const db = await Database.open(file, { migrations: [ create ] });
        const id = 9007199254740993n;
        assert.deepEqual(await db.run(insert, [ id, "large" ]), { changes: 1, lastInsertRowid: id });
        const reads = Array.from({ length: 10 }, () => db.get(select));
        const closing = db.close();
        for (const result of await Promise.all(reads)) {
            assert.deepEqual(result, { id, label: "large" });
        }
        await closing;
        await db.close();
        await assert.rejects(db.get(select), /closed/);
    });
});
