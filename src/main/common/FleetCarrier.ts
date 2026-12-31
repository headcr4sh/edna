// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import type { LiveFields } from "./LiveFields.ts";
import type { CarrierInfo, CarrierVisit } from "./protocol.ts";

/** Personal carrier signals and an on-demand query for confirmed visits. */
export class FleetCarrier {
    /** Carrier market ID, or null when no carrier is known. */
    public readonly id;
    /** Carrier name. */
    public readonly name;
    /** Carrier callsign. */
    public readonly callsign;
    /** Total carrier balance in credits. */
    public readonly balance;
    /** Tritium in the fuel depot. */
    public readonly fuel;
    /** Total carrier capacity. */
    public readonly capacity;
    /** Remaining carrier capacity. */
    public readonly freeSpace;
    /** Last confirmed system name. */
    public readonly systemName;
    /** Last confirmed system address. */
    public readonly systemAddress;
    /** Body orbited by the carrier. */
    public readonly bodyId;
    /** Queries the selected commander's carrier route in reverse chronological order. */
    public readonly getVisits: () => Promise<readonly CarrierVisit[]>;

    /** @internal */
    public constructor(fields: LiveFields<CarrierInfo>, getVisits: () => Promise<readonly CarrierVisit[]>) {
        this.id = fields.field("id");
        this.name = fields.field("name");
        this.callsign = fields.field("callsign");
        this.balance = fields.field("balance");
        this.fuel = fields.field("fuel");
        this.capacity = fields.field("capacity");
        this.freeSpace = fields.field("freeSpace");
        this.systemName = fields.field("systemName");
        this.systemAddress = fields.field("systemAddress");
        this.bodyId = fields.field("bodyId");
        this.getVisits = getVisits;
    }
}
