// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import type { LiveFields } from "./LiveFields.ts";
import type { ShipInfo } from "./protocol.ts";

/** Active ship signals and an on-demand query for the entire fleet. */
export class Ships {
    /** Ship identifier within this commander's fleet. */
    public readonly id;
    /** Player-assigned name. */
    public readonly name;
    /** Player-assigned ship identification. */
    public readonly ident;
    /** Internal ship type. */
    public readonly type;
    /** Remaining hull integrity as a fraction. */
    public readonly hullHealth;
    /** Main tank fuel level. */
    public readonly fuel;
    /** Main tank capacity. */
    public readonly fuelCapacity;
    /** Current cargo count. */
    public readonly cargo;
    /** Maximum cargo count. */
    public readonly cargoCapacity;
    /** Maximum reported jump range in light years. */
    public readonly maxJumpRange;
    /** Last reported system name. */
    public readonly systemName;
    /** Last reported system address. */
    public readonly systemAddress;
    /** Docked market or carrier. */
    public readonly marketId;
    /** Queries all known ships for the selected commander. */
    public readonly getShips: () => Promise<readonly ShipInfo[]>;

    /** @internal */
    public constructor(fields: LiveFields<ShipInfo>, getShips: () => Promise<readonly ShipInfo[]>) {
        this.id = fields.field("id");
        this.name = fields.field("name");
        this.ident = fields.field("ident");
        this.type = fields.field("type");
        this.hullHealth = fields.field("hullHealth");
        this.fuel = fields.field("fuel");
        this.fuelCapacity = fields.field("fuelCapacity");
        this.cargo = fields.field("cargo");
        this.cargoCapacity = fields.field("cargoCapacity");
        this.maxJumpRange = fields.field("maxJumpRange");
        this.systemName = fields.field("systemName");
        this.systemAddress = fields.field("systemAddress");
        this.marketId = fields.field("marketId");
        this.getShips = getShips;
    }
}
