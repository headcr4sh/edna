// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import { injector } from "@kayahr/di";

import { migrations } from "./schema.ts";
import { Database } from "./sqlite/Database.ts";

// Only game identifiers use bigint. Counts, flags, credit balances and cursor offsets stay numbers.
const bigIntColumns = [
    "address", "system_address", "jump_address", "carrier_address", "body_id", "parent_id", "jump_body_id",
    "ship.id", "ship_id", "active_ship_id", "market_id", "station_id", "bought_at_market", "carrier_id",
    "carrier.id", "commander_carrier.id", "squadron_id", "mission_id", "entry_id", "crew_id", "owner_id",
    "engineer_id", "blueprint_id", "suit_id", "weapon_id", "loadout_id", "commander_equipment.id", "equipment_mod.id", "suit_loadout.id"
];

/**
 * The application database shared by EDNA services.
 */
export class EdnaDatabase implements AsyncDisposable {
    /** SQLite connections and transaction operations. */
    public readonly sql: Database;

    private constructor(sql: Database) {
        this.sql = sql;
    }

    /**
     * Opens the application database and applies pending schema migrations.
     *
     * @param filename - Path to the dedicated EDNA 2 file. Defaults to EDNA_DB or data/edna.db.
     * @returns The initialized database.
     *
     * @throws If the file cannot be opened, is incompatible or cannot be migrated.
     */
    public static async open(filename = process.env.EDNA_DB ?? "data/edna.db"): Promise<EdnaDatabase> {
        // EDN2 protects the Flutter database even if the wrong file is selected.
        const sql = await Database.open(filename, { applicationId: 0x45444e32, migrations, bigIntColumns });
        return new EdnaDatabase(sql);
    }

    /** @inheritdoc */
    public async [Symbol.asyncDispose](): Promise<void> {
        await this.sql.close();
    }
}

injector.setFactory(EdnaDatabase, EdnaDatabase.open);
