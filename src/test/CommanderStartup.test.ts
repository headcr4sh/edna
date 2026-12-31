// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import assert from "node:assert/strict";
import { appendFile, mkdtemp, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { it } from "node:test";
import { injector } from "@kayahr/di";
import { resetRootScopeAsync } from "@kayahr/scope";
import { createEffect } from "@kayahr/signal";

import { Commander, Edna, EdnaDatabase, FleetCarrier, JournalContext, journalOptions } from "../main/index.ts";

it("injects persisted data before replay and applies only new events to the same commander", async () => {
    const directory = await mkdtemp(join(tmpdir(), "edna-startup-"));
    const previousPath = process.env.EDNA_DB;
    const path = join(directory, "edna.db");
    const file = "Journal.2026-01-01T120000.01.log";
    const prefix = '{"timestamp":"2026-01-01T12:00:00Z","event":"LoadGame","FID":"F1","Commander":"First","Credits":10}\n';
    try {
        process.env.EDNA_DB = path;
        injector.setValue({ directory }, journalOptions);
        {
            await using database = await EdnaDatabase.open(path);
            const db = database.sql;
            await db.run("INSERT INTO system(address,name,updated_at) VALUES(42,'Test','2026-01-01T12:00:00Z')");
            await db.run("INSERT INTO commander(fid,name,updated_at,credits,system_address) VALUES('F1','First','2026-01-01T12:00:00Z',500,42)");
            await db.run("INSERT INTO game_session(id,fid,started_at) VALUES('session','F1','2026-01-01T12:00:00Z')");
            await db.run("UPDATE commander SET session_id='session' WHERE fid='F1'");
            await db.run("INSERT INTO commander_carrier(id,fid,fuel,updated_at) VALUES(123,'F1',800,'2026-01-01T12:00:00Z')");
            await db.run("INSERT INTO commander_material(fid,name,category,quantity) VALUES('F1','iron','Raw',3)");
            await db.run("INSERT INTO journal_read(id,file,offset,line,commander_fid,system_address,system_name) VALUES(1,?,?,2,'F1',42,'Test')",
                [ file, Buffer.byteLength(prefix) ]);
        }

        // The journal file does not exist until after injection.
        const commander = await injector.getAsync(Commander);
        assert.equal(commander.name(), "First");
        assert.equal(commander.credits(), 500);
        assert.equal(commander.active(), true);
        assert.equal(commander.systemAddress(), 42n);
        assert.equal(commander.materials()[0]?.quantity(), 3);
        assert.equal((await injector.getAsync(JournalContext)).fid, "F1");
        assert.equal((await injector.getAsync(FleetCarrier)).fuel(), 800);

        const edna = await injector.getAsync(Edna);
        assert.equal(injector.getSync(Commander), commander);
        const history: Array<number | null> = [];
        const effect = createEffect(() => history.push(commander.credits()));
        try {
            await writeFile(join(directory, file), `${prefix}{"timestamp":"2026-01-01T12:00:01Z","event":"BuyAmmo","Cost":100}
{"timestamp":"2026-01-01T12:00:02Z","event":"BuyAmmo","Cost":10}
`);
            await edna.readJournal({ onProgress: () => { assert.equal(commander.credits(), 500); } });
            assert.deepEqual(history, [ 500, 390 ]);
            await appendFile(join(directory, file), '{"timestamp":"2026-01-01T12:00:03Z","event":"BuyAmmo","Cost":5}\n');
            await edna.readJournal();
            assert.deepEqual(history, [ 500, 390, 385 ]);
            assert.equal((await edna.database.sql.get("SELECT count(*) n FROM credit_transaction"))?.n, 3);
        } finally {
            effect[Symbol.dispose]();
        }
    } finally {
        if (previousPath == null) {
            delete process.env.EDNA_DB;
        } else {
            process.env.EDNA_DB = previousPath;
        }
        await resetRootScopeAsync();
        await rm(directory, { recursive: true, force: true });
    }
});
