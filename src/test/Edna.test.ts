// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import assert from "node:assert/strict";
import { appendFile, mkdtemp, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, beforeEach, describe, it } from "node:test";
import { setTimeout as sleep } from "node:timers/promises";
import { createEffect } from "@kayahr/signal";

import { CommanderConsumer } from "../main/CommanderConsumer.ts";
import { FleetCarrierConsumer } from "../main/FleetCarrierConsumer.ts";
import { ShipsConsumer } from "../main/ShipsConsumer.ts";
import {
    CarrierDirectory, Commander, Database, Edna, EdnaDatabase, Galaxy,
    JournalConsumers, JournalContext, JournalReader, type JournalReaderOptions
} from "../main/index.ts";

const first = "Journal.211231235959.01.log";
const second = "Journal.2022-01-01T120000.01.log";

function event(type: string, fields: object, second = 0): string {
    return `${JSON.stringify({ timestamp: `2021-12-31T23:59:${String(second).padStart(2, "0")}Z`, event: type, ...fields })}\r\n`;
}

async function openEdna(path: string, options: JournalReaderOptions) {
    const database = await EdnaDatabase.open(path);
    const reader = new JournalReader(options);
    const context = await JournalContext.create(database, reader);
    const galaxy = new Galaxy(database, reader, context);
    const carriers = await CarrierDirectory.create(database, reader, context);
    const consumer = await CommanderConsumer.create(database, reader, context, carriers);
    const commander = new Commander(database, consumer);
    const carrier = await FleetCarrierConsumer.create(database, reader, context, consumer);
    const ships = await ShipsConsumer.create(database, reader, context, consumer, carrier);
    const services = [ galaxy, carriers, consumer, carrier, ships ];
    const edna = new Edna(database, reader, context, new JournalConsumers(services));
    return {
        edna,
        commander,
        db: database.sql,
        async [Symbol.asyncDispose](): Promise<void> {
            await reader.close();
            for (const service of services) {
                service[Symbol.dispose]();
            }
            context[Symbol.dispose]();
            await database[Symbol.asyncDispose]();
        }
    };
}

const arrival = event("Location", { StarSystem: "Test", SystemAddress: 42, StarPos: [ 1, 2, 3 ] });
const scan = event("Scan", {
    BodyID: 0, BodyName: "Test A", StarType: "K", StellarMass: 1.1, Radius: 1234, MeanAnomaly: 15, ScanType: "Detailed"
}, 1);

describe("Edna", { timeout: 15000 }, () => {
    let directory: string;
    let path: string;

    beforeEach(async () => {
        directory = await mkdtemp(join(tmpdir(), "edna-galaxy-"));
        path = join(directory, "edna.db");
    });
    afterEach(async () => { await rm(directory, { recursive: true, force: true }); });

    it("replays without duplicates and keeps detailed measurements after a partial scan", async () => {
        const planet = event("Scan", {
            SystemAddress: 42, BodyName: "Test 1", BodyID: 1, PlanetClass: "Icy body", MassEM: 0.3,
            Landable: true, TidalLock: false, ScanType: "Detailed", RotationPeriod: -120, MeanAnomaly: 32,
            Materials: { iron: 10, nickel: 5 }, Composition: { Ice: 0.8, Rock: 0.2, Metal: 0 },
            AtmosphereComposition: [ { Name: "Oxygen", Percent: 12 } ],
            Rings: [ { Name: "Test 1 A Ring", RingClass: "eRingClass_Icy", MassMT: 1, InnerRad: 2, OuterRad: 3 } ],
            Parents: [ { Null: 7 }, { Star: 0 } ]
        }, 2);
        const update = event("Scan", {
            SystemAddress: 42, BodyName: "Renamed", BodyID: 1, PlanetClass: "Icy body", Radius: 222, ScanType: "AutoScan",
            Materials: [ { Name: "iron", Percent: 21 } ]
        }, 3);
        await writeFile(join(directory, first), arrival + scan + planet + update);
        await using app = await openEdna(path, { directory });
        const { edna, db } = app;
        const end = await edna.readJournal();
        assert.deepEqual(await edna.readJournal({ fromStart: true }), end);
        assert.deepEqual(await db.all("SELECT address, name, x,y,z FROM system"), [ { address: 42n, name: "Test", x: 1, y: 2, z: 3 } ]);
        assert.deepEqual(await db.all("SELECT body_id, name, radius, mean_anomaly, anomaly_epoch FROM body ORDER BY body_id"), [
            { body_id: 0n, name: "Test A", radius: 1234, mean_anomaly: 15, anomaly_epoch: "2021-12-31T23:59:01Z" },
            { body_id: 1n, name: "Renamed", radius: 222, mean_anomaly: 32, anomaly_epoch: "2021-12-31T23:59:02Z" }
        ]);
        assert.deepEqual(await db.all("SELECT name,percent FROM body_material"), [ { name: "iron", percent: 21 } ]);
        assert.deepEqual(await db.all("SELECT parent_id FROM body_parent ORDER BY depth"), [ { parent_id: 7n }, { parent_id: 0n } ]);
        assert.deepEqual(await db.get("SELECT landable, tidal_lock, ice, rotation_period FROM body WHERE body_id=1"),
            { landable: 1, tidal_lock: 0, ice: 0.8, rotation_period: -120 });
        assert.deepEqual(await db.get("SELECT count(*) n FROM body_ring"), { n: 1 });
        assert.deepEqual(await db.get("SELECT count(*) n FROM body_gas"), { n: 1 });
        assert.deepEqual(await db.get("SELECT detailed FROM commander_body WHERE body_id=1"), { detailed: 1 });
        assert.deepEqual(await db.all("PRAGMA foreign_key_check"), []);
    });

    it("discards unknown IDs and never uses a jump target or another session for missing addresses", async () => {
        const target = event("FSDTarget", { Name: "Target", SystemAddress: 999, StarClass: "F" });
        await writeFile(join(directory, first), scan + target + scan + arrival + target + scan
            + event("Scan", { StarSystem: "Elsewhere", BodyName: "Not here", BodyID: 2 })
            + event("Scan", { SystemAddress: 123, BodyName: "Missing ID" }));
        await writeFile(join(directory, second), event("Fileheader", { part: 1 }) + event("Scan", { BodyID: 2, BodyName: "Unknown" }));
        await using app = await openEdna(path, { directory });
        const { edna, db } = app;
        await edna.readJournal();
        assert.deepEqual(await db.all("SELECT system_address, body_id FROM body"), [ { system_address: 42n, body_id: 0n } ]);
        assert.deepEqual(await db.all("SELECT address FROM system ORDER BY address"), [ { address: 42n }, { address: 999n } ]);
    });

    it("restores the confirmed system and commander across restarts and keeps progress separate", async () => {
        const file = join(directory, first);
        await writeFile(file, event("Commander", { FID: "F1", Name: "First" }) + arrival);
        {
            await using app = await openEdna(path, { directory });
            await app.edna.readJournal();
        }
        await appendFile(file, scan + event("SAAScanComplete", { BodyID: 0, ProbesUsed: 4, EfficiencyTarget: 5 })
            + event("Commander", { FID: "F2", Name: "Second" }) + arrival + scan);
        await using app = await openEdna(path, { directory });
        const { edna, db } = app;
        let events = 0;
        await edna.readJournal({ onProgress: progress => { events = progress.processedEvents; } });
        assert.equal(events, 5);
        assert.deepEqual(await db.all("SELECT fid, probes_used FROM commander_body ORDER BY fid"),
            [ { fid: "F1", probes_used: 4 }, { fid: "F2", probes_used: null } ]);
        await edna.readJournal({ onProgress: progress => { events = progress.processedEvents; } });
        assert.equal(events, 0);
    });

    it("maps barycentres, body signals, exploration and biological scans", async () => {
        const key = { SystemAddress: 42, BodyID: 5, BodyName: "Test 5" };
        const signal = { Type: "Biological", Count: 3 };
        await writeFile(join(directory, first), arrival
            + event("ScanBaryCentre", { SystemAddress: 42, BodyID: 9, Eccentricity: 0.03 })
            + event("FSSDiscoveryScan", { BodyCount: 6, Progress: 0.5 })
            + event("FSSAllBodiesFound", { SystemAddress: 42, Count: 6 })
            + event("FSSBodySignals", { ...key, Signals: [ signal ] })
            + event("SAASignalsFound", { ...key, Signals: [ signal ], Genuses: [ { Genus: "A" } ] })
            + event("ScanOrganic", { Body: 5, SystemAddress: 42, Genus: "A", Species: "B", ScanType: "Analyse" })
            + event("CodexEntry", { ...key, EntryID: 1, Name: "B", Traits: [ "X" ], Latitude: 5 }));
        await using app = await openEdna(path, { directory });
        const { edna, db } = app;
        await edna.readJournal();
        await edna.readJournal({ fromStart: true });
        assert.deepEqual(await db.get("SELECT kind, eccentricity FROM body WHERE body_id=9"), { kind: "Barycentre", eccentricity: 0.03 });
        assert.deepEqual(await db.get("SELECT body_count,found_count FROM commander_system"), { body_count: 6, found_count: 6 });
        assert.deepEqual(await db.all("SELECT count,dss FROM body_signal"), [ { count: 3, dss: 1 } ]);
        assert.deepEqual(await db.all("SELECT genus FROM body_genus"), [ { genus: "A" } ]);
        assert.deepEqual(await db.all("SELECT species FROM organic_scan"), [ { species: "B" } ]);
        assert.deepEqual(await db.all("SELECT latitude FROM codex_entry"), [ { latitude: 5 } ]);
        assert.deepEqual(await db.all("SELECT trait FROM codex_trait"), [ { trait: "X" } ]);
    });

    it("commits the cursor together with live data and catches appends before watch starts", async () => {
        const file = join(directory, first);
        await writeFile(file, arrival);
        await using app = await openEdna(path, { directory });
        const { edna, db } = app;
        await edna.readJournal();
        await appendFile(file, scan);
        const stop = edna.watchJournal();
        for (let i = 0; i < 200 && edna.position()?.line !== 3; i++) {
            await sleep(10);
        }
        await stop();
        assert.equal(edna.position()?.line, 3);
        assert.deepEqual(await db.get("SELECT offset FROM journal_read"), { offset: Buffer.byteLength(arrival + scan) });
        assert.deepEqual(await db.get("SELECT count(*) n FROM body"), { n: 1 });
    });

    it("rolls back a live event when another subscriber fails and retries it on restart", async () => {
        const file = join(directory, first);
        await writeFile(file, arrival);
        const failure = Promise.withResolvers<Error>();
        {
            await using app = await openEdna(path, { directory, onError: error => { failure.resolve(error); } });
            const { edna, db } = app;
            const saved = await edna.readJournal();
            edna.journal.subscribe("Scan", async () => {
                assert.equal((await db.get("SELECT count(*) n FROM body"))?.n, 1);
                throw new Error("Cannot process scan");
            });
            const stop = edna.watchJournal();
            await appendFile(file, scan);
            assert.equal((await failure.promise).message, "Cannot process scan");
            await stop();
            assert.equal(await db.get("SELECT * FROM body"), undefined);
            assert.equal((await db.get("SELECT offset FROM journal_read"))?.offset, saved.offset);
            assert.deepEqual(edna.position(), saved);
            assert.throws(() => edna.watchJournal(), /closed/);
            await assert.rejects(edna.readJournal(), /closed/);
        }
        await using restarted = await openEdna(path, { directory });
        await restarted.edna.readJournal();
        assert.equal((await restarted.db.get("SELECT count(*) n FROM body"))?.n, 1);
    });

    it("rolls back both scans and the cursor on import failure", async () => {
        await writeFile(join(directory, first), arrival + scan);
        await using app = await openEdna(path, { directory });
        const { edna, db } = app;
        await assert.rejects(edna.readJournal({ onProgress: () => { throw new Error("Save failed"); } }), /Save failed/);
        assert.equal(await db.get("SELECT * FROM journal_read"), undefined);
        assert.equal(await db.get("SELECT * FROM system"), undefined);
        assert.equal(edna.position(), null);
    });

    it("resumes from the last committed chunk after a later file fails", async () => {
        for (let index = 1; index <= 51; index++) {
            await writeFile(join(directory, `Journal.2022-01-01T120000.${String(index).padStart(2, "0")}.log`),
                event("Scan", { BodyID: index, BodyName: `Body ${index}`, SystemAddress: 10 }));
        }
        {
            await using app = await openEdna(path, { directory });
            const { edna, db } = app;
            await assert.rejects(edna.readJournal({
                onProgress: ({ processedFiles }) => {
                    if (processedFiles === 51) {
                        throw new Error("Last file failed");
                    }
                }
            }), /Last file failed/);
            assert.equal((await db.get("SELECT count(*) n FROM body"))?.n, 50);
            assert.equal((await db.get("SELECT file FROM journal_read"))?.file, "Journal.2022-01-01T120000.50.log");
        }
        await using restarted = await openEdna(path, { directory });
        let delivered = 0;
        await restarted.edna.readJournal({ onProgress: progress => { delivered = progress.processedEvents; } });
        assert.equal(delivered, 1);
        assert.equal((await restarted.db.get("SELECT count(*) n FROM body"))?.n, 51);
    });

    it("resumes a trip on a foreign carrier after logout and a different commander, including renames", async () => {
        const file = join(directory, first);
        const commander = event("Commander", { FID: "F1", Name: "First" });
        const carrier = { StationName: "W7H-6DZ", StationType: "FleetCarrier", MarketID: 3708671488 };
        await writeFile(file, commander + arrival
            + event("FSSSignalDiscovered", { SystemAddress: 42, SignalName: "First Name W7H-6DZ" }, 1)
            + event("Docked", carrier, 2) + event("Shutdown", {}, 3)
            + event("Commander", { FID: "F2", Name: "Second" }, 4) + arrival);
        {
            await using app = await openEdna(path, { directory });
            await app.edna.readJournal();
            assert.deepEqual(await app.db.get("SELECT name, type FROM carrier"), { name: "First Name", type: "fleet" });
        }
        const target = { SystemAddress: 77, StarSystem: "Destination" };
        const position = { ...target, ...carrier, Docked: true };
        await appendFile(file, commander + event("Location", position, 5) + event("Location", position, 6)
            + event("CarrierJump", position, 7)
            + event("FSSSignalDiscovered", { SystemAddress: 77, SignalName: "Renamed W7H-6DZ", SignalType: "FleetCarrier" }, 8)
            + event("FSSSignalDiscovered", { SystemAddress: 77, SignalName: "Unrelated ABC-123", SignalType: "FleetCarrier" }, 9)
            + event("FSSSignalDiscovered", { SystemAddress: 77, SignalName: "W7H-6DZ", SignalType: "FleetCarrier" }, 10));
        await using app = await openEdna(path, { directory });
        for (const fromStart of [ false, true ]) {
            await app.edna.readJournal({ fromStart });
            assert.deepEqual(await app.db.all("SELECT fid,system_address,transport,carrier_id FROM visit ORDER BY fid,at"), [
                { fid: "F1", system_address: 42n, transport: "unknown", carrier_id: null },
                { fid: "F1", system_address: 77n, transport: "carrier", carrier_id: 3708671488n },
                { fid: "F2", system_address: 42n, transport: "unknown", carrier_id: null }
            ]);
            assert.deepEqual(await app.db.all("SELECT id,name,callsign FROM carrier"),
                [ { id: 3708671488n, name: "Renamed", callsign: "W7H-6DZ" } ]);
            assert.deepEqual(await app.db.all("SELECT fid,system_address,station_id FROM commander ORDER BY fid"), [
                { fid: "F1", system_address: 77n, station_id: 3708671488n }, { fid: "F2", system_address: 42n, station_id: null }
            ]);
        }
    });

    it("separates personal carriers, recognizes squadron tags and ignores remote travel", async () => {
        const carrier = { StationName: "XZJ-4XZ", StationType: "FleetCarrier", MarketID: 3704616192 };
        const file = join(directory, first);
        await writeFile(file, event("Commander", { FID: "F1", Name: "First" }) + arrival
            + event("SupercruiseDestinationDrop", { MarketID: 3713127424, Type: "Example | TEST" }, 1)
            + event("DockingRequested", { MarketID: 3713127424, StationType: "FleetCarrier", StationName: "TEST" }, 2)
            + event("Docked", carrier, 3));
        await using app = await openEdna(path, { directory });
        await app.edna.readJournal();
        await appendFile(file, event("CarrierStats", { CarrierID: carrier.MarketID, Callsign: carrier.StationName, Name: "Home", Finance: {} }, 4)
            + event("CarrierLocation", { CarrierID: 123, SystemAddress: 999 }, 5)
            + event("CarrierJump", { Docked: false, OnFoot: true, SystemAddress: 43, StarSystem: "Third" }, 6)
            + event("JoinACrew", { Telepresence: true }, 7));
        await app.edna.readJournal();
        await appendFile(file, event("FSDJump", { SystemAddress: 44, StarSystem: "Remote" }, 8)
            + event("QuitACrew", {}, 9)
            + event("CarrierLocation", { CarrierID: carrier.MarketID, SystemAddress: 45 }, 10)
            + event("Location", { SystemAddress: 45, StarSystem: "Fourth", OnFoot: true, BodyType: "Star" }, 11)
            + event("Undocked", carrier, 12)
            + event("Location", { SystemAddress: 46, StarSystem: "Fifth", ...carrier, Docked: true }, 13)
            + event("FSDJump", { SystemAddress: 47, StarSystem: "Sixth", Taxi: true }, 14)
            + event("FSDJump", { SystemAddress: 48, StarSystem: "Seventh" }, 15));
        await app.edna.readJournal();
        assert.deepEqual(await app.db.all("SELECT callsign, name, type FROM carrier"), [ { callsign: "TEST", name: "Example", type: "squadron" } ]);
        assert.deepEqual(await app.db.all("SELECT id, fid, name FROM commander_carrier"), [ { id: 3704616192n, fid: "F1", name: "Home" } ]);
        assert.deepEqual(await app.db.all("SELECT system_address, transport, carrier_id FROM visit ORDER BY at"), [
            { system_address: 42n, transport: "unknown", carrier_id: null },
            { system_address: 43n, transport: "carrier", carrier_id: 3704616192n },
            { system_address: 45n, transport: "carrier", carrier_id: 3704616192n },
            { system_address: 46n, transport: "unknown", carrier_id: null },
            { system_address: 47n, transport: "taxi", carrier_id: null },
            { system_address: 48n, transport: "ship", carrier_id: null }
        ]);
    });

    it("rolls back visits, pending positions and carrier names with the journal cursor", async () => {
        const file = join(directory, first);
        await writeFile(file, event("Commander", { FID: "F1", Name: "First" }) + arrival);
        {
            await using app = await openEdna(path, { directory });
            const start = await app.edna.readJournal();
            await appendFile(file, event("CarrierJump", {
                SystemAddress: 99, StarSystem: "Destination", StationName: "ABC-123", MarketID: 123, Docked: true, StationType: "FleetCarrier"
            }, 1));
            await app.db.run("CREATE TRIGGER reject_update BEFORE UPDATE ON journal_read BEGIN SELECT RAISE(ABORT,'Bad cursor'); END");
            await assert.rejects(app.edna.readJournal(), /Bad cursor/);
            assert.equal((await app.db.get("SELECT offset FROM journal_read"))?.offset, start.offset);
            assert.equal(await app.db.get("SELECT * FROM carrier"), undefined);
            assert.equal((await app.db.get("SELECT system_address FROM commander"))?.system_address, 42n);
            assert.equal((await app.db.get("SELECT count(*) n FROM visit"))?.n, 1);
        }
        await using restarted = await openEdna(path, { directory });
        await restarted.db.run("DROP TRIGGER reject_update");
        await restarted.edna.readJournal();
        assert.equal((await restarted.db.get("SELECT system_address FROM commander"))?.system_address, 99n);
        assert.equal((await restarted.db.get("SELECT count(*) n FROM visit"))?.n, 2);
        assert.equal((await restarted.db.get("SELECT callsign FROM carrier"))?.callsign, "ABC-123");
    });

    it("persists separate sessions, ends interrupted ones and records actual credit changes at their locations", async () => {
        const file = join(directory, first);
        await writeFile(file, event("LoadGame", { FID: "F1", Commander: "First", Credits: 500, ShipID: 2, Ship: "Cobra" }) + arrival
            + event("Docked", { StationName: "Hub", StationType: "Coriolis", MarketID: 57 }, 1)
            + event("MarketBuy", { Type: "Steel", Count: 3, TotalCost: 150, MarketID: 57 }, 2)
            + event("MissionCompleted", { MissionID: 23, Reward: 40, Name: "Rescue" }, 3)
            + event("Rank", { Combat: 5 }, 4) + event("Progress", { Combat: 17 }, 5)
            + event("Materials", { Raw: [ { Name: "Iron", Count: 8 } ] }, 6)
            + event("MaterialDiscarded", { Category: "Raw", Name: "iron", Count: 2 }, 7));
        {
            await using app = await openEdna(path, { directory });
            await app.edna.readJournal();
            assert.deepEqual(await app.db.get("SELECT name,credits,active,station_name FROM current_commander"),
                { name: "First", credits: 390, active: 1, station_name: "Hub" });
        }
        await appendFile(file, event("LoadGame", { FID: "F2", Commander: "Second", Credits: 100 }, 8)
            + event("Disembark", { BodyID: 0, Body: "Moon" }, 9) + event("BuyAmmo", { Cost: 8 }, 10)
            + event("Shutdown", {}, 11));
        await using app = await openEdna(path, { directory });
        for (const fromStart of [ false, true ]) {
            await app.edna.readJournal({ fromStart });
            assert.deepEqual(await app.db.all("SELECT fid,ended_at,interrupted,end_credits FROM game_session ORDER BY started_at"), [
                { fid: "F1", ended_at: "2021-12-31T23:59:08Z", interrupted: 1, end_credits: 390 },
                { fid: "F2", ended_at: "2021-12-31T23:59:11Z", interrupted: 0, end_credits: 92 }
            ]);
            assert.deepEqual(await app.db.get("SELECT name,credits,active,vehicle,body_id FROM current_commander"),
                { name: "Second", credits: 92, active: 0, vehicle: "foot", body_id: 0n });
            assert.deepEqual(await app.db.all("SELECT system_address,station_id,activity,amount FROM credit_transaction ORDER BY at"), [
                { system_address: 42n, station_id: 57n, activity: "trade", amount: -150 },
                { system_address: 42n, station_id: 57n, activity: "missions", amount: 40 },
                { system_address: null, station_id: null, activity: "maintenance", amount: -8 }
            ]);
            assert.deepEqual(await app.db.get("SELECT rank,progress FROM commander_rank"), { rank: 5, progress: 17 });
            assert.equal((await app.db.get("SELECT quantity FROM commander_material"))?.quantity, 6);
        }
    });

    it("replays the personal carrier with separate movements, fuel, services, cargo, orders and finances", async () => {
        const carrier = { CarrierID: 901, Callsign: "ABC-123" };
        const target = { SystemAddress: 44, BodyID: 0 };
        await writeFile(join(directory, first), event("LoadGame", { FID: "F1", Commander: "First", Credits: 9000 }) + arrival
            + event("CarrierBuy", { ...carrier, Price: 5000, SystemAddress: 42, Location: "Test", Variant: "A" }, 1)
            + event("CarrierStats", { ...carrier, Name: "Base", Finance: { TaxRate: 10, CarrierBalance: 10 },
                SpaceUsage: { TotalCapacity: 100, FreeSpace: 100, Cargo: 0, CargoSpaceReserved: 0, Crew: 0 }, FuelLevel: 800, Crew: [] }, 2)
            + event("Docked", { StationType: "FleetCarrier", MarketID: 901, StationName: "ABC-123" }, 3)
            + event("CargoTransfer", { Transfers: [ { Type: "Steel", Direction: "tocarrier", Count: 5 } ] }, 4)
            + event("MarketBuy", { MarketID: 901, Type: "steel", Count: 2, TotalCost: 300 }, 5)
            + event("CarrierTradeOrder", { ...carrier, Commodity: "water", PurchaseOrder: 20, Price: 10 }, 6)
            + event("CarrierCrewServices", { ...carrier, CrewRole: "Bartender", CrewName: "Test", Operation: "Activate" }, 7)
            + event("CarrierCrewServices", { ...carrier, CrewRole: "Bartender", Operation: "Pause" }, 8)
            + event("CarrierBankTransfer", { ...carrier, Deposit: 100, PlayerBalance: 3600, CarrierBalance: 410 }, 9)
            + event("Undocked", { MarketID: 901 }, 10)
            + event("CarrierJumpRequest", { ...carrier, SystemAddress: 43, SystemName: "Cancelled" }, 11)
            + event("CarrierJumpCancelled", carrier, 12)
            + event("CarrierLocation", { ...carrier, ...target, StarSystem: "Destination" }, 13)
            + event("CarrierLocation", { ...carrier, ...target, StarSystem: "Destination" }, 14)
            + event("CarrierDepositFuel", { ...carrier, Total: 900 }, 15)
            + event("CarrierStats", { CarrierType: "SquadronCarrier", CarrierID: 902, Callsign: "TEST", Name: "Squadron", Finance: {} }, 16));
        await using app = await openEdna(path, { directory });
        for (const fromStart of [ false, true ]) {
            await app.edna.readJournal({ fromStart });
            const { db } = app;
            assert.deepEqual(await db.get("SELECT credits,system_address FROM current_commander"), { credits: 3600, system_address: 42n });
            assert.deepEqual(await db.all("SELECT system_address FROM carrier_visit ORDER BY at"), [ { system_address: 42n }, { system_address: 44n } ]);
            assert.deepEqual(await db.get("SELECT id,purchased_at,balance,cargo,reserved,fuel,body_id,jump_address FROM commander_carrier"),
                { id: 901n, purchased_at: "2021-12-31T23:59:01Z", balance: 410, cargo: 3, reserved: 20, fuel: 900, body_id: 0n, jump_address: null });
            assert.deepEqual(await db.get("SELECT commodity,quantity FROM carrier_cargo"), { commodity: "steel", quantity: 3 });
            assert.deepEqual(await db.get("SELECT active,enabled,crew_name FROM carrier_service"), { active: 1, enabled: 0, crew_name: "Test" });
            assert.equal((await db.get("SELECT count(*) n FROM carrier_tariff WHERE rate=10"))?.n, 6);
            assert.equal((await db.get("SELECT sum(amount) net FROM credit_transaction WHERE internal=0"))?.net, -5000);
        }
    });

    it("preserves wide journal IDs through cargo updates, SQLite, restart and full replay", async () => {
        const address = 9007199254740993n;
        const ship = 9007199254740995n;
        const mission = 9223372036854775807n;
        // Write the original decimal tokens directly, without conversion to JavaScript numbers.
        await writeFile(join(directory, first), [
            `{ "timestamp":"2021-12-31T23:59:00Z", "event":"LoadGame", "FID":"F1", "Commander":"First", "Ship":"Cobra", "ShipID":${ship} }`,
            `{ "timestamp":"2021-12-31T23:59:01Z", "event":"Location", "SystemAddress":${address}, "StarSystem":"Test" }`,
            `{ "timestamp":"2021-12-31T23:59:02Z", "event":"CollectCargo", "Type":"Steel", "MissionID":${mission} }`,
            `{ "timestamp":"2021-12-31T23:59:03Z", "event":"CollectCargo", "Type":"Steel", "MissionID":${mission - 1n} }`,
            `{ "timestamp":"2021-12-31T23:59:04Z", "event":"NpcCrewRank", "NpcCrewId":${mission}, "NpcCrewName":"Test", "RankCombat":3 }`,
            ""
        ].join("\r\n"));
        const expected = [ { ship_id: ship, mission_id: mission - 1n, quantity: 1 }, { ship_id: ship, mission_id: mission, quantity: 1 } ];
        const query = "SELECT ship_id,mission_id,quantity FROM ship_cargo ORDER BY mission_id";
        {
            await using app = await openEdna(path, { directory });
            await app.edna.readJournal();
            assert.equal(app.commander.systemAddress(), address);
            assert.equal(app.commander.activeShipId(), ship);
            assert.equal(app.commander.crew()[0].crewId, mission);
            assert.deepEqual(await app.db.all(query), expected);
        }
        await using restarted = await openEdna(path, { directory });
        assert.equal(restarted.commander.systemAddress(), address);
        assert.equal(restarted.commander.activeShipId(), ship);
        assert.deepEqual(await restarted.db.all(query), expected);
        await restarted.edna.readJournal({ fromStart: true });
        assert.deepEqual(await restarted.db.all(query), expected);
        assert.deepEqual(await restarted.db.all("PRAGMA foreign_key_check"), []);
    });

    it("keeps fitted modules by ship, filters unsigned missing IDs and removes sold ships", async () => {
        const file = join(directory, first);
        const loadout = { ShipID: 0, Ship: "Cobra", ShipName: "Home", Modules: [
            { Item: "drive", Slot: "FSD", Health: 0.6, Engineering: { BlueprintName: "Range", Level: 5, Modifiers: [
                { Label: "Mass", Value: 7, OriginalValue: 9 }
            ] } }
        ] };
        await writeFile(file, event("LoadGame", { FID: "F1", Commander: "First", Ship: "Cobra", ShipID: 0 }) + arrival
            + event("Loadout", loadout, 1)
            + event("Missions", { Active: [ { Name: "Mission", MissionID: "missing" } ] }, 2).replace('"missing"', "18446744073709551615")
            + event("Scan", { BodyID: "missing", SystemAddress: 42 }, 3).replace('"missing"', "18446744073709551615")
            + event("StoredShips", { ShipsHere: [], ShipsRemote: [ { ShipID: 2, ShipType: "Cutter", ShipMarketID: "missing" } ] }, 4)
                .replace('"missing"', "18446744073709551615"));
        await using app = await openEdna(path, { directory });
        await app.edna.readJournal();
        const { db } = app;
        assert.equal((await db.get("SELECT market_id FROM ship WHERE id=2"))?.market_id, null);
        assert.equal(await db.get("SELECT * FROM commander_mission"), undefined);
        assert.equal(await db.get("SELECT * FROM body"), undefined);
        await appendFile(file, event("ShipyardSwap", { ShipID: 2, ShipType: "Cutter", StoreShipID: 0, StoreOldShip: "Cobra" }, 5)
            + event("Loadout", { ShipID: 2, Ship: "Cutter", Modules: [], HullHealth: 0.9 }, 6)
            + event("HullDamage", { Health: 0.5 }, 7)
            + event("Location", { SystemAddress: 42, StarSystem: "Test", OnFoot: true }, 8));
        await app.edna.readJournal();
        assert.deepEqual(await db.get("SELECT active_ship_id,on_foot FROM current_commander"), { active_ship_id: 2n, on_foot: 1 });
        assert.deepEqual(await db.get("SELECT ship_id,slot,level FROM ship_module"), { ship_id: 0n, slot: "FSD", level: 5 });
        assert.equal((await db.get("SELECT value FROM ship_modifier"))?.value, 7);
        await appendFile(file, event("ShipyardSell", { SellShipID: 0, ShipPrice: 42 }, 9));
        await app.edna.readJournal();
        assert.deepEqual(await db.all("SELECT id,hull_health FROM ship"), [ { id: 2n, hull_health: 0.5 } ]);
        assert.equal(await db.get("SELECT * FROM ship_modifier"), undefined);
        assert.deepEqual(await db.all("PRAGMA foreign_key_check"), []);
    });

    it("commits watched payments and resumes gameplay after transient menu music", async () => {
        const file = join(directory, first);
        await writeFile(file, event("LoadGame", { FID: "F1", Commander: "First", Credits: 500 }) + arrival
            + event("Music", { MusicTrack: "MainMenu" }, 1));
        await using app = await openEdna(path, { directory });
        await app.edna.readJournal();
        assert.equal((await app.db.get("SELECT active FROM current_commander"))?.active, 0);
        const stop = app.edna.watchJournal();
        try {
            await appendFile(file, event("FSDJump", { SystemAddress: 20, StarSystem: "New" }, 2)
                + event("MarketBuy", { Type: "Steel", Count: 3, TotalCost: 150 }, 3));
            for (let i = 0; i < 200 && app.edna.position()?.line !== 5; i++) {
                await sleep(10);
            }
            assert.deepEqual(await app.db.get("SELECT active,credits,system_address FROM current_commander"),
                { active: 1, credits: 350, system_address: 20n });
            assert.equal((await app.db.get("SELECT count(*) n FROM game_session"))?.n, 1);
            assert.equal((await app.db.get("SELECT amount FROM credit_transaction"))?.amount, -150);
        } finally {
            await stop();
        }
        await app.edna.readJournal();
        assert.equal((await app.db.get("SELECT credits FROM current_commander"))?.credits, 350);
    });

    it("tracks commander fields independently across live payments, power changes and logout", async () => {
        const file = join(directory, first);
        await writeFile(file, event("LoadGame", { FID: "F1", Commander: "First", Credits: 500, ShipID: 0, Ship: "Cobra" })
            + event("Powerplay", { Power: "First Power", Rank: 2, Merits: 42 }, 1)
            + event("Location", { SystemAddress: 42, StarSystem: "Test", BodyID: 0, Docked: false }, 2)
            + event("ShipLocker", { Items: [ { Name: "Sample", OwnerID: 10, MissionID: 20, Count: 3 } ] }, 3));
        await using app = await openEdna(path, { directory });
        const { edna, commander } = app;
        const names: Array<string | null> = [];
        const powers: Array<string | null> = [];
        const credits: Array<number | null> = [];
        const active: boolean[] = [];
        const effects = [
            createEffect(() => names.push(commander.name())),
            createEffect(() => powers.push(commander.power())),
            createEffect(() => credits.push(commander.credits())),
            createEffect(() => active.push(commander.active()))
        ];
        try {
            await edna.readJournal();
            assert.equal(commander.activeShipId(), 0n);
            assert.equal(commander.bodyId(), 0n);
            assert.equal(commander.docked(), false);
            assert.equal(commander.latitude(), null);
            assert.equal(commander.onFoot(), false);
            const [ sample ] = commander.inventory();
            assert.deepEqual({ ...sample, quantity: sample.quantity() },
                { name: "sample", container: "ShipLocker", category: "Items", quantity: 3, ownerId: 10n, missionId: 20n });
            const inventory = commander.inventory();
            const stop = edna.watchJournal();
            try {
                await appendFile(file, event("BuyAmmo", { Cost: 100 }, 4)
                    + event("PowerplayRank", { Power: "First Power", Rank: 3 }, 5)
                    + event("PowerplayDefect", { FromPower: "First Power", ToPower: "Second Power" }, 6)
                    + event("Shutdown", {}, 7));
                for (let i = 0; i < 200 && commander.active(); i++) {
                    await sleep(10);
                }
            } finally {
                await stop();
            }
            assert.deepEqual(names, [ null, "First" ]);
            assert.deepEqual(powers, [ null, "First Power", "Second Power" ]);
            assert.deepEqual(credits, [ null, 500, 400 ]);
            assert.deepEqual(active, [ false, true, false ]);
            assert.equal(commander.powerRank(), null);
            assert.equal(commander.inventory(), inventory);
        } finally {
            for (const effect of effects) {
                effect[Symbol.dispose]();
            }
        }
    });

    it("publishes commander data and inventory together after replay and only changes affected signals while watching", async () => {
        const file = join(directory, first);
        await writeFile(file, event("LoadGame", { FID: "F1", Commander: "First", Credits: 500, ShipID: 2, Ship: "Cobra" }) + arrival
            + event("ShipLocker", { Items: [ { Name: "Sample", Count: 3 } ] }, 1)
            + event("Rank", { Combat: 2 }, 2) + event("Progress", { Combat: 30 }, 3));
        const options = { directory };
        {
            await using app = await openEdna(path, options);
            const { edna, commander } = app;
            const snapshots: unknown[] = [];
            const counts: number[] = [];
            const stateEffect = createEffect(() => {
                snapshots.push([ commander.fid(), commander.credits(), commander.inventory()[0]?.quantity(), commander.ranks()[0]?.progress() ]);
            });
            const inventoryEffect = createEffect(() => {
                counts.push(commander.inventory().length);
            });
            try {
                await edna.readJournal({ onProgress: () => { assert.equal(commander.name(), null); } });
                assert.deepEqual(snapshots, [ [ null, null, undefined, undefined ], [ "F1", 500, 3, 30 ] ]);
                assert.equal(commander.systemAddress(), 42n);
                const before = commander.inventory();
                assert.ok(Object.isFrozen(before) && Object.isFrozen(before[0]));
                const stop = edna.watchJournal();
                try {
                    await appendFile(file, event("BuyAmmo", { Cost: 100 }, 4) + event("Backpack", { Items: [ { Name: "Item", Count: 2 } ] }, 5));
                    for (let i = 0; i < 200 && commander.inventory().length < 2; i++) {
                        await sleep(10);
                    }
                } finally {
                    await stop();
                }
                assert.equal(commander.credits(), 400);
                assert.deepEqual(counts, [ 0, 1, 2 ]);
                assert.equal(before.length, 1);
                assert.equal(commander.inventory().find(item => item.container === "Backpack")?.quantity(), 2);
                assert.equal(snapshots.length, 4);
                await appendFile(file, event("LoadGame", { FID: "F2", Commander: "Second", Credits: 42 }, 6));
                await edna.readJournal();
                assert.deepEqual(snapshots.at(-1), [ "F2", 42, undefined, undefined ]);
                assert.deepEqual((await commander.getGameSessions()).map(session => session.startCredits), [ 42 ]);
                await appendFile(file, event("LoadGame", { FID: "F1", Commander: "First", Credits: 400 }, 7) + event("Shutdown", {}, 8));
                await edna.readJournal();
                assert.deepEqual(snapshots.at(-1), [ "F1", 400, 3, 30 ]);
                const beforeFailure = snapshots.length;
                await appendFile(file, event("LoadGame", { FID: "F2", Commander: "Second", Credits: 80 }, 9));
                await assert.rejects(edna.readJournal({ onProgress: () => { throw new Error("Interrupt"); } }), /Interrupt/);
                assert.equal(commander.fid(), "F1");
                assert.equal(commander.credits(), 400);
                assert.equal(snapshots.length, beforeFailure);
            } finally {
                inventoryEffect[Symbol.dispose]();
                stateEffect[Symbol.dispose]();
            }
        }
        await using restarted = await openEdna(path, options);
        assert.equal(restarted.edna.position(), null);
        assert.equal(restarted.commander.active(), false);
        assert.equal(restarted.commander.fid(), "F1");
        assert.equal(restarted.commander.inventory().length, 2);
        assert.equal(restarted.commander.credits(), 400);
        const sessions = await restarted.commander.getGameSessions();
        assert.deepEqual(sessions.map(session => [ session.startCredits, session.endCredits, session.interrupted ]),
            [ [ 400, 400, false ], [ 500, 400, true ] ]);
        assert.deepEqual(await restarted.db.get("SELECT name,system_address,credits,active_ship_id FROM commander WHERE fid='F1'"),
            { name: "First", system_address: 42n, credits: 400, active_ship_id: 2n });
    });

    it("keeps entry identity and only updates the changed quantity, including full inventory reports", async () => {
        const file = join(directory, first);
        const firstItem = { Name: "Sample", OwnerID: 1, Count: 3 };
        const secondItem = { Name: "Sample", OwnerID: 2, Count: 5 };
        await writeFile(file, event("LoadGame", { FID: "F1", Commander: "First" })
            + event("ShipLocker", { Items: [ firstItem, secondItem ] }, 1));
        await using app = await openEdna(path, { directory });
        const { edna, commander } = app;
        await edna.readJournal();
        const original = commander.inventory();
        const [ one, two ] = original;
        const lengths: number[] = [];
        const firstCounts: Array<number | null> = [];
        const secondCounts: Array<number | null> = [];
        const effects = [
            createEffect(() => lengths.push(commander.inventory().length)),
            createEffect(() => firstCounts.push(one.quantity())),
            createEffect(() => secondCounts.push(two.quantity()))
        ];
        try {
            await appendFile(file, event("ShipLocker", { Items: [ { ...firstItem, Count: 4 }, secondItem ] }, 2));
            await edna.readJournal({ onProgress: () => { assert.equal(one.quantity(), 3); } });
            assert.equal(commander.inventory(), original);
            assert.deepEqual(lengths, [ 2 ]);
            assert.deepEqual(firstCounts, [ 3, 4 ]);
            assert.deepEqual(secondCounts, [ 5 ]);

            await appendFile(file, event("ShipLocker", { Items: [ secondItem, { Name: "Other", Count: 8 } ] }, 3));
            await edna.readJournal();
            assert.notEqual(commander.inventory(), original);
            assert.equal(commander.inventory()[0], two);
            assert.equal(commander.inventory()[1].name, "other");
            assert.deepEqual(lengths, [ 2, 2 ]);
            assert.deepEqual(secondCounts, [ 5 ]);

            await appendFile(file, event("ShipLocker", { Items: [ { ...secondItem, Count: 7 } ] }, 4));
            await edna.readJournal();
            assert.equal(commander.inventory()[0], two);
            assert.deepEqual(secondCounts, [ 5, 7 ]);
            assert.deepEqual(lengths, [ 2, 2, 1 ]);
            await appendFile(file, event("LoadGame", { FID: "F2", Commander: "Second" }, 5)
                + event("ShipLocker", { Items: [ secondItem ] }, 6));
            await edna.readJournal();
            assert.notEqual(commander.inventory()[0], two);
            assert.equal(commander.inventory()[0].quantity(), 5);
            assert.deepEqual(firstCounts, [ 3, 4 ]);
            assert.deepEqual(secondCounts, [ 5, 7 ]);
        } finally {
            for (const effect of effects) {
                effect[Symbol.dispose]();
            }
        }
    });

    it("updates rank progress independently while watching and never publishes failed writes", async () => {
        const file = join(directory, first);
        await writeFile(file, event("LoadGame", { FID: "F1", Commander: "First" })
            + event("Rank", { Combat: 2 }, 1) + event("Progress", { Combat: 5 }, 2));
        await using app = await openEdna(path, { directory });
        const { edna, commander, db } = app;
        await edna.readJournal();
        const ranks = commander.ranks();
        const [ combat ] = ranks;
        const grades: Array<number | null> = [];
        const progress: Array<number | null> = [];
        const gradeEffect = createEffect(() => grades.push(commander.ranks()[0].rank()));
        const progressEffect = createEffect(() => progress.push(combat.progress()));
        try {
            const stop = edna.watchJournal();
            try {
                await appendFile(file, event("Progress", { Combat: 15 }, 3));
                for (let i = 0; i < 200 && combat.progress() !== 15; i++) {
                    await sleep(10);
                }
            } finally {
                await stop();
            }
            assert.equal(commander.ranks(), ranks);
            assert.deepEqual(grades, [ 2 ]);
            assert.deepEqual(progress, [ 5, 15 ]);
            await db.run("CREATE TRIGGER reject_update BEFORE UPDATE ON journal_read BEGIN SELECT RAISE(ABORT,'Bad cursor'); END");
            await appendFile(file, event("Promotion", { Combat: 3 }, 4));
            await assert.rejects(edna.readJournal(), /Bad cursor/);
            assert.deepEqual(grades, [ 2 ]);
            assert.deepEqual(progress, [ 5, 15 ]);
        } finally {
            gradeEffect[Symbol.dispose]();
            progressEffect[Symbol.dispose]();
        }
    });

    it("keeps a single personal carrier row when the commander replaces the carrier", async () => {
        const file = join(directory, first);
        await writeFile(file, event("Commander", { FID: "F1", Name: "First" })
            + event("CarrierBuy", { CarrierID: 101, Callsign: "OLD-111", Price: 50 }, 1)
            + event("CarrierStats", { CarrierID: 101, Callsign: "OLD-111", Name: "Old", Finance: { CarrierBalance: 10 } }, 2));
        await using app = await openEdna(path, { directory });
        await app.edna.readJournal();
        await appendFile(file, event("CarrierBuy", { CarrierID: 202, Callsign: "NEW-222", Price: 60 }, 3)
            + event("CarrierNameChange", { CarrierID: 202, Callsign: "NEW-222", Name: "New" }, 4));
        await app.edna.readJournal();
        assert.deepEqual(await app.db.all("SELECT fid,id,name,callsign,purchase_price,balance FROM commander_carrier"),
            [ { fid: "F1", id: 202n, name: "New", callsign: "NEW-222", purchase_price: 60, balance: null } ]);
        assert.deepEqual(await app.db.all("PRAGMA foreign_key_check"), []);
    });

    it("refuses an unrelated SQLite file", async () => {
        {
            await using other = await Database.open(path);
            await other.run("CREATE TABLE unrelated (id INTEGER)");
        }
        await assert.rejects(EdnaDatabase.open(path), /different application/);
    });
});
