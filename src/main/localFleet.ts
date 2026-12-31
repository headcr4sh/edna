// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import { injector } from "@kayahr/di";
import { batch } from "@kayahr/signal";

import { FleetCarrier } from "./common/FleetCarrier.ts";
import { LiveFields } from "./common/LiveFields.ts";
import { Ships } from "./common/Ships.ts";
import { FleetData } from "./server/FleetData.ts";

export { FleetCarrier } from "./common/FleetCarrier.ts";
export { Ships } from "./common/Ships.ts";

injector.setFactory(Ships, (source: FleetData) => {
    const fields = new LiveFields(source.current.ships);
    source.subscribe(() => batch(() => fields.update(source.current.ships)));
    return new Ships(fields, () => source.getShips());
}, { inject: [ FleetData ] });

injector.setFactory(FleetCarrier, (source: FleetData) => {
    const fields = new LiveFields(source.current.carrier);
    source.subscribe(() => batch(() => fields.update(source.current.carrier)));
    return new FleetCarrier(fields, () => source.getVisits());
}, { inject: [ FleetData ] });
