// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import assert from "node:assert/strict";
import { existsSync } from "node:fs";
import { appendFile, mkdtemp, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { it } from "node:test";
import { injector } from "@kayahr/di";
import { resetRootScopeAsync } from "@kayahr/scope";

import { Commander, Edna, EdnaDatabase, Galaxy, JournalReader, type JournalSubscription, journalOptions, registerJournalConsumer } from "../main/index.ts";

class Music implements Disposable {
    readonly #subscription: JournalSubscription;

    public constructor(database: EdnaDatabase, reader: JournalReader) {
        this.#subscription = reader.subscribe("Music", async ({ data }) => {
            await database.sql.run("INSERT INTO music VALUES (?)", [ data.MusicTrack ]);
        });
    }

    /** @inheritdoc */
    public [Symbol.dispose](): void {
        this.#subscription();
    }
}

registerJournalConsumer(Music, [ EdnaDatabase, JournalReader ]);

it("lazily opens one EDNA database and starts all imported consumers before replay", async () => {
    const directory = await mkdtemp(join(tmpdir(), "edna-bootstrap-"));
    const cwd = process.cwd();
    const previousPath = process.env.EDNA_DB;
    try {
        process.chdir(directory);
        delete process.env.EDNA_DB;
        const path = join(directory, "data", "edna.db");
        await writeFile(join(directory, "Journal.2026-01-01T120000.01.log"),
            '{"event":"LoadGame","timestamp":"2026-01-01T11:59:59Z","FID":"F1","Commander":"First","Credits":500,"GameMode":"Solo"}\n'
            + '{"event":"Location","timestamp":"2026-01-01T12:00:00Z","StarSystem":"Test","SystemAddress":42}\n'
            + '{"event":"Music","timestamp":"2026-01-01T12:00:01Z","MusicTrack":"Exploration"}\n');
        injector.setValue({ directory }, journalOptions);
        assert.ok(injector.has(Galaxy));
        assert.ok(injector.has(EdnaDatabase));
        assert.ok(!existsSync(path));
        const commander = await injector.getAsync(Commander);
        assert.equal(commander.name(), null);
        assert.deepEqual(await commander.getGameSessions(), []);
        for (const method of [ "restore", "save", "publish", "pendingTravel", "state" ]) {
            assert.equal(method in commander, false);
        }
        const edna = await injector.getAsync(Edna);
        assert.ok(existsSync(path));
        assert.equal(edna.database, await injector.getAsync(EdnaDatabase));
        assert.equal(edna.journal, await injector.getAsync(JournalReader));
        const db = edna.database.sql;
        await db.run("CREATE TABLE music (track TEXT)");
        let events = 0;
        await edna.readJournal({ onProgress: progress => { events = progress.processedEvents; } });
        assert.equal(events, 3);
        assert.equal(await injector.getAsync(Commander), commander);
        assert.equal(commander.name(), "First");
        assert.equal(commander.credits(), 500);
        assert.equal(commander.systemAddress(), 42n);
        assert.deepEqual(await commander.getGameSessions(), [ {
            id: commander.sessionId(), startedAt: "2026-01-01T11:59:59Z", endedAt: null, interrupted: false,
            gameMode: "Solo", privateGroup: null, gameVersion: null, build: null, startCredits: 500, endCredits: null
        } ]);
        assert.deepEqual(await db.all("SELECT name FROM system"), [ { name: "Test" } ]);
        assert.deepEqual(await db.all("SELECT track FROM music"), [ { track: "Exploration" } ]);
        assert.equal((await db.get("SELECT system_address FROM journal_read"))?.system_address, 42n);
        await appendFile(join(directory, "Journal.2026-01-01T120000.01.log"),
            '{"event":"Location","timestamp":"2026-01-01T12:00:02Z","StarSystem":"Other","SystemAddress":99}\n'
            + '{"event":"Music","timestamp":"2026-01-01T12:00:03Z","MusicTrack":"Combat"}\n');
        await assert.rejects(edna.readJournal({ onProgress: () => { throw new Error("Abort batch"); } }), /Abort batch/);
        assert.equal(commander.systemAddress(), 42n);
        assert.deepEqual(await db.all("SELECT track FROM music"), [ { track: "Exploration" } ]);
        assert.equal(await db.get("SELECT * FROM system WHERE address=99"), undefined);
        assert.equal((await db.get("SELECT system_address FROM journal_read"))?.system_address, 42n);
    } finally {
        process.chdir(cwd);
        if (previousPath != null) {
            process.env.EDNA_DB = previousPath;
        }
        await resetRootScopeAsync();
        await rm(directory, { recursive: true, force: true });
    }
});
