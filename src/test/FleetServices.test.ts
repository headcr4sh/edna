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

import { type CarrierVisit, type Message, type ShipInfo, decode } from "../main/common/protocol.ts";
import { Edna, FleetCarrier, Ships, journalOptions } from "../main/index.ts";
import { WebServer } from "../main/server/WebServer.ts";

async function next(socket: WebSocket): Promise<string> {
    const [ bytes ] = await once(socket, "message", { signal: AbortSignal.timeout(3000) });
    return String(bytes);
}

it("delivers fleet signals, exact IDs, per-topic patches and atomic transfers to local and remote clients", { timeout: 15000 }, async () => {
    const directory = await mkdtemp(join(tmpdir(), "edna-ships-"));
    const previousPath = process.env.EDNA_DB;
    const file = join(directory, "Journal.2026-01-01T120000.01.log");
    let socket: WebSocket | undefined;
    try {
        process.env.EDNA_DB = join(directory, "test.db");
        injector.setValue({ directory }, journalOptions);
        const shipId = 9007199254740995n;
        const carrierId = 9007199254740993n;
        await writeFile(file, [
            `{"timestamp":"2026-01-01T12:00:00Z","event":"LoadGame","FID":"F1","Commander":"First","Credits":500,"ShipID":${shipId},"Ship":"Cobra"}`,
            '{"timestamp":"2026-01-01T12:00:01Z","event":"Location","StarSystem":"Test","SystemAddress":42}',
            `{"timestamp":"2026-01-01T12:00:02Z","event":"Loadout","ShipID":${shipId},"Ship":"Cobra","ShipName":"My ship","HullHealth":1}`,
            `{"timestamp":"2026-01-01T12:00:03Z","event":"CarrierStats","CarrierID":${carrierId},"Name":"Home",`
                + '"Callsign":"ABC-123","Finance":{"CarrierBalance":1000}}',
            `{"timestamp":"2026-01-01T12:00:04Z","event":"CarrierLocation","CarrierID":${carrierId},"SystemAddress":42,"StarSystem":"Test","BodyID":0}`,
            ""
        ].join("\n"));

        const edna = await injector.getAsync(Edna);
        const ships = await injector.getAsync(Ships);
        const carrier = await injector.getAsync(FleetCarrier);
        assert.equal(ships.name(), null);
        assert.equal(carrier.id(), null);
        await edna.readJournal();
        assert.equal(ships.name(), "My ship");
        assert.equal(ships.id(), shipId);
        assert.equal(ships.systemAddress(), 42n);
        assert.equal(carrier.id(), carrierId);
        assert.equal(carrier.bodyId(), 0n);
        assert.equal(carrier.balance(), 1000);
        assert.equal("publish" in ships, false);
        assert.equal("save" in carrier, false);

        const server = await injector.getAsync(WebServer);
        const url = await server.start(0);
        const fleetJson = await (await fetch(`${url}/api/ships`)).text();
        assert.match(fleetJson, /"id":"9007199254740995"/);
        assert.deepEqual(decode<ShipInfo[]>(fleetJson), await ships.getShips());
        const route = decode<CarrierVisit[]>(await (await fetch(`${url}/api/carrier/visits`)).text());
        assert.deepEqual(route, await carrier.getVisits());
        assert.equal(route[0].bodyId, 0n);

        socket = new WebSocket(`${url.replace("http:", "ws:")}/ws`, { origin: url });
        await once(socket, "open");
        for (const topic of [ "commander", "ships", "carrier" ]) {
            socket.send(JSON.stringify({ type: "subscribe", topic }));
            const initial: Message = decode(await next(socket));
            assert.equal(initial.type, "initial");
            assert.equal(initial.topic, topic);
            if (initial.topic === "ships") {
                assert.equal(initial.data.id, shipId);
            } else if (initial.topic === "carrier") {
                assert.equal(initial.data.id, carrierId);
            }
        }
        const transfer = next(socket);
        await appendFile(file, `{"timestamp":"2026-01-01T12:00:05Z","event":"CarrierBankTransfer","CarrierID":${carrierId},`
            + '"Deposit":10,"PlayerBalance":490,"CarrierBalance":1010}\n');
        await edna.readJournal();
        assert.equal(carrier.balance(), 1010);
        assert.deepEqual(decode(await transfer), { type: "batch", changes: [
            { topic: "commander", type: "update", data: { credits: 490 } },
            { topic: "carrier", type: "update", data: { balance: 1010 } }
        ] });

        socket.send('{"type":"unsubscribe","topic":"carrier"}');
        socket.ping();
        await once(socket, "pong");
        const damage = next(socket);
        await appendFile(file, `{"timestamp":"2026-01-01T12:00:06Z","event":"CarrierDepositFuel","CarrierID":${carrierId},"Total":700}
{"timestamp":"2026-01-01T12:00:07Z","event":"HullDamage","Health":0.87,"PlayerPilot":true}
`);
        await edna.readJournal();
        assert.equal(ships.hullHealth(), 0.87);
        assert.equal(carrier.fuel(), 700);
        assert.deepEqual(decode(await damage), { topic: "ships", type: "update", data: { hullHealth: 0.87 } });

        const change = next(socket);
        await appendFile(file, '{"timestamp":"2026-01-01T12:00:08Z","event":"LoadGame","FID":"F2","Commander":"Second","Credits":0}\n');
        await edna.readJournal();
        const message = decode<Message>(await change);
        assert.equal(message.type, "batch");
        assert.deepEqual(message.changes.map(entry => entry.type), [ "initial", "initial" ]);
        assert.equal(ships.id(), null);
        assert.equal(carrier.id(), null);
        assert.equal(carrier.balance(), null);
        assert.deepEqual(await ships.getShips(), []);
        assert.deepEqual(await carrier.getVisits(), []);
    } finally {
        socket?.terminate();
        await resetRootScopeAsync();
        if (previousPath == null) {
            delete process.env.EDNA_DB;
        } else {
            process.env.EDNA_DB = previousPath;
        }
        await rm(directory, { recursive: true, force: true });
    }
});
