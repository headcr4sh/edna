// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import { injector } from "@kayahr/di";

import { CommanderConsumer } from "../CommanderConsumer.ts";
import { EdnaDatabase } from "../EdnaDatabase.ts";
import { FleetCarrierConsumer } from "../FleetCarrierConsumer.ts";
import { ShipsConsumer } from "../ShipsConsumer.ts";
import type { CarrierInfo, CarrierVisit, ShipInfo, Topics } from "../common/protocol.ts";
import { id } from "../ids.ts";
import type { Row } from "../sqlite/Database.ts";
import { num, text } from "../state.ts";

function shipInfo(row?: Readonly<Row>): ShipInfo {
    return {
        id: id(row?.id), name: text(row?.name), ident: text(row?.ident), type: text(row?.type),
        hullHealth: num(row?.hull_health), fuel: num(row?.fuel), fuelCapacity: num(row?.fuel_capacity),
        cargo: num(row?.cargo_count), cargoCapacity: num(row?.cargo_capacity), maxJumpRange: num(row?.max_jump_range),
        systemName: text(row?.system_name), systemAddress: id(row?.system_address), marketId: id(row?.market_id)
    };
}

function carrierInfo(row?: Readonly<Row>): CarrierInfo {
    return {
        id: id(row?.id), name: text(row?.name), callsign: text(row?.callsign), balance: num(row?.balance),
        fuel: num(row?.fuel), capacity: num(row?.capacity), freeSpace: num(row?.free_space),
        systemName: text(row?.system_name), systemAddress: id(row?.system_address), bodyId: id(row?.body_id)
    };
}

/** Keeps only committed values for the active commander available to clients. */
export class FleetData implements Disposable {
    readonly #database: EdnaDatabase;
    readonly #stop: () => void;
    readonly #listeners = new Set<() => void>();
    #current: Topics = { commander: { name: null, active: false, credits: null }, ships: shipInfo(), carrier: carrierInfo() };
    #fid: string | null = null;

    public constructor(database: EdnaDatabase, commander: CommanderConsumer, ships: ShipsConsumer, carrier: FleetCarrierConsumer) {
        this.#database = database;
        let lastCommander: typeof commander.current | undefined;
        let lastShip: Readonly<Row> | undefined;
        let lastCarrier: Readonly<Row> | undefined;
        const refresh = (): void => {
            const { fid, row, active } = commander.current;
            const key = id(row?.active_ship_id);
            const ship = fid != null && key != null ? ships.committed(fid, key) : undefined;
            const own = fid == null ? undefined : carrier.committed(fid);
            if (commander.current === lastCommander && ship === lastShip && own === lastCarrier) {
                return;
            }
            this.#fid = fid;
            this.#current = {
                commander: commander.current === lastCommander ? this.#current.commander : { active, name: text(row?.name), credits: num(row?.credits) },
                ships: ship === lastShip ? this.#current.ships : shipInfo(ship),
                carrier: own === lastCarrier ? this.#current.carrier : carrierInfo(own)
            };
            lastCommander = commander.current;
            lastShip = ship;
            lastCarrier = own;
            for (const listener of this.#listeners) {
                listener();
            }
        };
        refresh();
        this.#stop = commander.onCommit(refresh);
    }

    public get current(): Readonly<Topics> {
        return this.#current;
    }

    public get fid(): string | null {
        return this.#fid;
    }

    public subscribe(listener: () => void): () => void {
        this.#listeners.add(listener);
        return () => { this.#listeners.delete(listener); };
    }

    public async getShips(): Promise<readonly ShipInfo[]> {
        if (this.#fid == null) {
            return [];
        }
        return (await this.#database.sql.all("SELECT * FROM ship WHERE fid=? ORDER BY name COLLATE NOCASE,id", [ this.#fid ])).map(shipInfo);
    }

    public async getVisits(): Promise<readonly CarrierVisit[]> {
        const key = this.#current.carrier.id;
        if (key == null) {
            return [];
        }
        return this.#database.sql.all<CarrierVisit>(`SELECT at, system_address AS systemAddress, system_name AS systemName,
            body_id AS bodyId, body_name AS bodyName FROM carrier_visit WHERE carrier_id=? ORDER BY at DESC`, [ key ]);
    }

    /** @inheritdoc */
    public [Symbol.dispose](): void {
        this.#stop();
        this.#listeners.clear();
    }
}

injector.setClass(FleetData, { inject: [ EdnaDatabase, CommanderConsumer, ShipsConsumer, FleetCarrierConsumer ] });
