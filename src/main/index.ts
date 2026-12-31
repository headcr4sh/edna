// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

/**
 * Public API of the E.D.N.A. 2 prototype.
 *
 * @module edna-prototype
 */

export { CarrierDirectory } from "./CarrierDirectory.ts";
export { Commander } from "./Commander.ts";
export type {
    CommanderStatistic, CrewMember, Engineer, Equipment, EquipmentMod, GameSession, InventoryItem, LoadoutWeapon, Material, Mission, PilotRank, Reputation,
    SuitLoadout
} from "./commanderTypes.ts";
export type { CarrierVisit, ShipInfo } from "./common/protocol.ts";
export { FleetCarrier, Ships } from "./localFleet.ts";
export {
    type ID, type JournalEventName, type JournalPosition, type JournalProgress, JournalReader, type JournalReaderOptions, type JournalRecord,
    type JournalSubscription
} from "./ed-journal/index.ts";
export { Edna, type ImportOptions } from "./Edna.ts";
export { EdnaDatabase } from "./EdnaDatabase.ts";
export { Galaxy } from "./galaxy/Galaxy.ts";
export { type JournalConsumer, JournalConsumers, journalOptions, registerJournalConsumer, registerJournalConsumerFactory } from "./journal.ts";
export { JournalContext } from "./JournalContext.ts";
export { Database, type DatabaseOptions, type Row } from "./sqlite/Database.ts";
export type { SqlValue, Write, WriteResult } from "./sqlite/protocol.ts";
