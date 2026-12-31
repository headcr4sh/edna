// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import { Lifetime, injector } from "@kayahr/di";
import { Scope } from "@kayahr/scope";

import { FleetCarrier } from "../common/FleetCarrier.ts";
import { Ships } from "../common/Ships.ts";
import { decode } from "../common/protocol.ts";
import { Connection } from "./Connection.ts";

export { FleetCarrier } from "../common/FleetCarrier.ts";
export { Ships } from "../common/Ships.ts";

async function request<T>(path: string): Promise<T> {
    const response = await fetch(path);
    if (!response.ok) {
        throw new Error(`Fleet request failed with HTTP ${response.status}`);
    }
    return decode<T>(await response.text());
}

injector.setFactory(Ships, (connection: Connection, scope: Scope) =>
    connection.acquire(scope, "ships", fields => new Ships(fields, () => request("/api/ships"))),
{ inject: [ Connection, Scope ], lifetime: Lifetime.TRANSIENT });

injector.setFactory(FleetCarrier, (connection: Connection, scope: Scope) =>
    connection.acquire(scope, "carrier", fields => new FleetCarrier(fields, () => request("/api/carrier/visits"))),
{ inject: [ Connection, Scope ], lifetime: Lifetime.TRANSIENT });
