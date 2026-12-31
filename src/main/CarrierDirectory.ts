// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import { JournalReader, type JournalSubscription } from "./ed-journal/index.ts";
import { EdnaDatabase } from "./EdnaDatabase.ts";
import { id as gameId } from "./ids.ts";
import { type JournalConsumer, registerJournalConsumerFactory } from "./journal.ts";
import { JournalContext } from "./JournalContext.ts";
import type { Write } from "./sqlite/protocol.ts";

interface Carrier {
    id: bigint;
    callsign: string;
    name: string | null;
    type: "fleet" | "squadron";
    fid: string | null;
    updated_at: string;
}

function readCarriers(database: EdnaDatabase): Promise<Carrier[]> {
    return database.sql.all<Carrier>(`SELECT id,callsign,name,type,NULL AS fid,updated_at FROM carrier
        UNION ALL SELECT id,callsign,name,'fleet',fid,updated_at FROM commander_carrier WHERE callsign IS NOT NULL`);
}

const saveForeign = `INSERT INTO carrier(id,callsign,name,type,updated_at) VALUES (?,?,?,?,?)
    ON CONFLICT(id) DO UPDATE SET callsign=excluded.callsign, name=excluded.name, type=excluded.type, updated_at=excluded.updated_at`;
// Signals and destination drops include a name. Docking usually gives only the callsign.
const fleet = /^(?:(.+?)\s+)?([A-Z0-9]{3}-[A-Z0-9]{3})$/u;
const squadron = /^(.+?)\s*\|\s*([A-Z0-9]{4})$/u;
const tag = /^[A-Z0-9]{4}$/u;

/** Matches carrier names to numeric market IDs without persisting anonymous FSS signals. */
export class CarrierDirectory implements JournalConsumer {
    /** Open application database. */
    readonly #database: EdnaDatabase;

    /** Identity observations from the shared journal. */
    readonly #subscription: JournalSubscription;

    /** Known identities indexed by their numeric key and by their current callsign. */
    readonly #carriers = new Map<bigint, Carrier>();
    /** Secondary index for signals without a market ID. */
    readonly #callsigns = new Map<string, Carrier>();

    /** Pending names in the current system until an encounter establishes the ID. */
    readonly #names = new Map<string, string>();
    /** System to which the pending signals belong. */
    #system: bigint | undefined;

    /** Rows changed since the previous checkpoint. */
    readonly #changed = new Set<Carrier>();

    /**
     * Collects carrier identities, including observations before and after docking.
     *
     * @param database - Shared application database.
     * @param reader   - Shared journal reader.
     * @param context  - Active session context.
     * @returns The populated carrier directory.
     */
    public static async create(database: EdnaDatabase, reader: JournalReader, context: JournalContext): Promise<CarrierDirectory> {
        const carriers = await readCarriers(database);
        return new CarrierDirectory(database, reader, context, carriers);
    }

    private constructor(database: EdnaDatabase, reader: JournalReader, context: JournalContext, carriers: Carrier[]) {
        this.#database = database;
        for (const carrier of carriers) {
            this.#carriers.set(carrier.id, carrier);
            this.#callsigns.set(carrier.callsign, carrier);
        }
        this.#subscription = reader.subscribe([
            "FSSSignalDiscovered", "SupercruiseDestinationDrop", "DockingRequested", "Docked", "Undocked", "Location", "CarrierJump",
            "CarrierStats", "CarrierBuy", "CarrierNameChange"
        ], ({ data }) => {
            const time = data.timestamp;
            const address = "SystemAddress" in data ? gameId(data.SystemAddress) : null;
            if (address != null && address !== this.#system) {
                this.#system = address;
                this.#names.clear();
            }
            switch (data.event) {
                case "CarrierStats":
                case "CarrierNameChange":
                case "CarrierBuy": {
                    const personal = data.CarrierType !== "SquadronCarrier" && !tag.test(data.Callsign);
                    this.#observe(data.CarrierID, data.Callsign, "Name" in data ? data.Name : null, time, personal ? context.fid : null, !personal);
                    return;
                }
                case "FSSSignalDiscovered":
                case "SupercruiseDestinationDrop": {
                    const signal = data.event === "FSSSignalDiscovered";
                    if (signal && data.SignalType != null && data.SignalType !== "FleetCarrier" && data.SignalType !== "SquadronCarrier") {
                        return;
                    }
                    const text = (signal ? data.SignalName : data.Type).trim();
                    const match = fleet.exec(text) ?? squadron.exec(text);
                    if (match == null) {
                        return;
                    }
                    const [ , name, callsign ] = match;
                    if (name != null) {
                        this.#names.set(callsign, name);
                    }
                    const id = signal ? this.#callsigns.get(callsign)?.id : data.MarketID;
                    this.#observe(id, callsign, name ?? null, time);
                    return;
                }
                default: {
                    const type: string | undefined = data.StationType;
                    if ((type === "FleetCarrier" || type === "SquadronCarrier") && data.StationName != null) {
                        const text = data.StationName.trim();
                        const match = fleet.exec(text) ?? squadron.exec(text);
                        const callsign = match?.[2] ?? text;
                        this.#observe(data.MarketID, callsign, match?.[1] ?? this.#names.get(callsign) ?? null, time, null,
                            type === "SquadronCarrier");
                    }
                }
            }
        });
    }

    #observe(rawId: unknown, callsign: string, name: string | null, time: string, fid: string | null = null, isSquadron = false): void {
        const id = gameId(rawId);
        if (id == null || !callsign) {
            return;
        }
        // Even a squadron carrier can report StationType "FleetCarrier" while docking.
        const type = isSquadron || tag.test(callsign) ? "squadron" : "fleet";
        let carrier = this.#carriers.get(id);
        if (carrier == null) {
            carrier = { id, callsign, name, type, fid, updated_at: time };
            this.#carriers.set(id, carrier);
        } else {
            if (time < carrier.updated_at) {
                return;
            }
            name ||= carrier.name;
            fid ??= carrier.fid;
            if (carrier.callsign === callsign && carrier.type === type && carrier.name === name && carrier.fid === fid) {
                return;
            }
            this.#callsigns.delete(carrier.callsign);
            Object.assign(carrier, { callsign, name, type, fid, updated_at: time });
        }
        this.#callsigns.set(callsign, carrier);
        this.#changed.add(carrier);
    }

    /**
     * Looks up a personal carrier's owner.
     *
     * @param market - Carrier market ID.
     * @returns The owner's Frontier ID if known.
     */
    public owner(market: bigint): string | null {
        return this.#carriers.get(market)?.fid ?? null;
    }

    /** @inheritdoc */
    public resetForReplay(): void {
        this.#names.clear();
        this.#system = undefined;
    }

    /** @inheritdoc */
    public save(): void | Promise<void> {
        if (this.#changed.size === 0) {
            return;
        }
        const writes: Write[] = [];
        for (const { id, fid, callsign, name, type, updated_at } of this.#changed) {
            if (fid == null) {
                writes.push([ saveForeign, [ id, callsign, name, type, updated_at ] ]);
            } else {
                writes.push([ "DELETE FROM carrier WHERE id=?", [ id ] ]);
            }
        }
        this.#changed.clear();
        return this.#database.sql.batch(writes);
    }

    /** @inheritdoc */
    public [Symbol.dispose](): void {
        this.#subscription();
    }
}

registerJournalConsumerFactory(CarrierDirectory, [ EdnaDatabase, JournalReader, JournalContext ]);
