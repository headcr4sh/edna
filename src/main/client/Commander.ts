// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import { Lifetime, injector } from "@kayahr/di";
import { Scope } from "@kayahr/scope";

import type { LiveFields } from "../common/LiveFields.ts";
import type { CommanderInfo } from "../common/protocol.ts";
import { Connection } from "./Connection.ts";

/** Read-only data for the mounted commander components. */
export class Commander {
    /** Name of the active or last played commander. */
    public readonly name;
    /** Balance in credits. */
    public readonly credits;
    /** Whether the commander has an open game session. */
    public readonly active;

    /** @internal */
    public constructor(fields: LiveFields<CommanderInfo>) {
        this.name = fields.field("name");
        this.credits = fields.field("credits");
        this.active = fields.field("active");
    }
}

injector.setFactory(Commander, (connection: Connection, scope: Scope) => connection.acquire(scope, "commander", fields => new Commander(fields)),
    { inject: [ Connection, Scope ], lifetime: Lifetime.TRANSIENT });
