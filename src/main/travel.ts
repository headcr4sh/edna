// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import { id } from "./ids.ts";
import type { Row } from "./sqlite/Database.ts";
import type { Write } from "./sqlite/protocol.ts";
import { type Event, text } from "./state.ts";

const visit = `INSERT INTO visit (fid,system_address,at,transport,carrier_id) VALUES (?,?,?,?,?)
    ON CONFLICT(fid,at,system_address) DO NOTHING`;

function carrierId(state: Row): bigint | null {
    return state.station_type === "FleetCarrier" || state.station_type === "SquadronCarrier" ? id(state.station_id) : null;
}

/** Update the commander's position, recording a visit only on an actual change of system. */
export function travel(fid: string, state: Row, data: Event, writes: Write[]): void {
    const previousCarrier = carrierId(state);
    if (data.event === "CarrierLocation") {
        // A remote carrier jump alone never moves the commander.
        if (previousCarrier != null && previousCarrier === id(data.CarrierID) && id(data.SystemAddress) != null) {
            state.carrier_address = id(data.SystemAddress);
        }
        return;
    }
    const previousAddress = id(state.system_address);
    const arrival = data.event !== "Docked" && data.event !== "Undocked";
    const address = arrival ? id(data.SystemAddress) : previousAddress;
    if (arrival && address == null) {
        return;
    }

    state.system_address = address;
    state.docked = Number(data.event === "Docked" || data.Docked === true);
    // On foot, Elite can report just the carrier's parent star after logging in again.
    const aboard = data.event === "Location" && data.OnFoot && data.BodyType === "Star" && state.carrier_address === address;
    const keepCarrier = (data.event === "CarrierJump" || aboard) && previousCarrier != null && data.MarketID == null && data.StationName == null;
    if (!keepCarrier) {
        const station = state.docked || data.OnFoot;
        state.station_id = station ? id(data.MarketID) : null;
        state.station_name = station ? text(data.StationName) : null;
        state.station_type = station ? text(data.StationType) : null;
    }
    const carrier = carrierId(state);
    state.carrier_address = carrier == null ? null : address;
    if (arrival && address !== previousAddress) {
        const byCarrier = data.event === "CarrierJump" || (carrier != null && carrier === previousCarrier);
        const flight = data.event === "FSDJump" ? "ship" : "unknown";
        const transport = byCarrier ? "carrier" : (data.Taxi ? "taxi" : flight);
        writes.push([ visit, [ fid, address, data.timestamp, transport, byCarrier ? carrier : null ] ]);
    }
}
