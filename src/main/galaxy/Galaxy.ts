// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import { JournalReader, type JournalRecord, type JournalSubscription } from "../ed-journal/index.ts";
import { EdnaDatabase } from "../EdnaDatabase.ts";
import { id } from "../ids.ts";
import { registerJournalConsumer } from "../journal.ts";
import { JournalContext } from "../JournalContext.ts";
import type { Write } from "../sqlite/protocol.ts";
import { observationWrites, scanEvents } from "./observations.ts";

const events = [ "Location", "FSDJump", "CarrierJump", "StartJump", "FSDTarget", ...scanEvents ] as const;

type GalaxyEvent = JournalRecord<typeof events[number]>["data"];

const system = `INSERT INTO system(address,name,x,y,z,star_class,updated_at) VALUES (?,?,?,?,?,?,?)
    ON CONFLICT(address) DO UPDATE SET
    name=coalesce(excluded.name,system.name), x=coalesce(excluded.x,x), y=coalesce(excluded.y,y), z=coalesce(excluded.z,z),
    star_class=coalesce(excluded.star_class,star_class), updated_at=excluded.updated_at WHERE excluded.updated_at >= system.updated_at`;

/**
 * Consumes locations, jump targets and scans to maintain the known galaxy.
 */
export class Galaxy implements Disposable {
    /** Registration owned by this consumer. */
    readonly #subscription: JournalSubscription;

    /** Current commander and confirmed system, shared with the other consumers. */
    readonly #context: JournalContext;

    /**
     * Subscribes to galaxy observations.
     *
     * @param database - Shared application database.
     * @param reader   - Shared journal reader.
     * @param context  - Active session context.
     */
    public constructor(database: EdnaDatabase, reader: JournalReader, context: JournalContext) {
        this.#context = context;
        this.#subscription = reader.subscribe(events, ({ data }) => {
            if (context.telepresence) {
                return;
            }
            const writes = this.#observations(data);
            if (writes.length > 0) {
                return database.sql.batch(writes);
            }
        });
    }

    /** @inheritdoc */
    public [Symbol.dispose](): void {
        this.#subscription();
    }

    #observations(data: GalaxyEvent): Write[] {
        const time = data.timestamp;
        const explicit = id(data.SystemAddress);
        switch (data.event) {
            case "StartJump":
            case "FSDTarget": {
                if (explicit == null || (data.event === "StartJump" && data.JumpType !== "Hyperspace")) {
                    return [];
                }
                const name = data.event === "FSDTarget" ? data.Name : data.StarSystem;
                return [ [ system, [ explicit, name ?? null, null, null, null, data.StarClass ?? null, time ] ] ];
            }
            case "FSDJump":
            case "Location":
            case "CarrierJump": {
                if (explicit == null) {
                    return [];
                }
                const [ x, y, z ] = data.StarPos ?? [];
                return [ [ system, [ explicit, data.StarSystem ?? null, x ?? null, y ?? null, z ?? null, null, time ] ] ];
            }
        }

        let name: string | undefined;
        if ("StarSystem" in data) {
            name = data.StarSystem;
        } else if ("SystemName" in data) {
            name = data.SystemName;
        } else if ("System" in data) {
            name = data.System;
        }
        const address = data.SystemAddress != null ? explicit : (name == null || name === this.#context.name ? this.#context.address : null);
        if (address == null) {
            return [];
        }
        const writes: Write[] = observationWrites(data, address, this.#context.fid);
        if (writes.length === 0) {
            return [];
        }
        if (address !== this.#context.address || (name != null && name !== this.#context.name)) {
            writes.unshift([ system, [ address, name ?? null, null, null, null, null, time ] ]);
        }
        return writes;
    }
}

registerJournalConsumer(Galaxy, [ EdnaDatabase, JournalReader, JournalContext ]);
