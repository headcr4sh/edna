// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import type { Getter } from "@kayahr/signal";


/** One engineering material or inventory stack. */
export interface Material {
    /** Journal category. */
    readonly category: string;
    /** Internal item name. */
    readonly name: string;
    /** Last reported or calculated quantity. */
    readonly quantity: Getter<number | null>;
}

/** One stack of items in the ship locker or backpack. */
export interface InventoryItem extends Material {
    /** Inventory source. */
    readonly container: "ShipLocker" | "Backpack";
    /** Item owner, or zero when unspecified. */
    readonly ownerId: bigint;
    /** Mission identifier, or zero when unassigned. */
    readonly missionId: bigint;
}

/** A suit or handheld weapon. */
export interface Equipment {
    /** Unique equipment identifier. */
    readonly id: bigint;
    /** Equipment category. */
    readonly type: "suit" | "weapon";
    /** Internal equipment name. */
    readonly name: Getter<string | null>;
    /** Upgrade grade. */
    readonly grade: Getter<number | null>;
}

/** A modification installed on personal equipment. */
export interface EquipmentMod {
    /** Identifier of the modified suit or weapon. */
    readonly equipmentId: bigint;
    /** Modification name. */
    readonly name: string;
}

/** A named suit loadout. */
export interface SuitLoadout {
    /** Loadout identifier. */
    readonly id: bigint;
    /** Player-assigned name. */
    readonly name: Getter<string | null>;
    /** Equipped suit. */
    readonly suitId: Getter<bigint | null>;
}

/** A weapon assignment in a suit loadout. */
export interface LoadoutWeapon {
    /** Loadout identifier. */
    readonly loadoutId: bigint;
    /** Weapon slot name. */
    readonly slot: string;
    /** Equipped weapon. */
    readonly weaponId: Getter<bigint>;
}

/** Rank and progress in one discipline. */
export interface PilotRank {
    /** Discipline such as Combat or Trade. */
    readonly discipline: string;
    /** Numeric rank. */
    readonly rank: Getter<number | null>;
    /** Percentage towards the next rank. */
    readonly progress: Getter<number | null>;
}

/** Reputation with a faction. */
export interface Reputation {
    /** Faction name. */
    readonly faction: string;
    /** Reported reputation. */
    readonly reputation: Getter<number | null>;
}

/** A single statistic reported by the game. */
export interface CommanderStatistic {
    /** Statistics group. */
    readonly category: string;
    /** Journal statistic name. */
    readonly statistic: string;
    /** Current reported value. */
    readonly value: Getter<string | number | bigint>;
}

/** An engineer known to the commander. */
export interface Engineer {
    /** Engineer's name. */
    readonly name: string;
    /** Engineer identifier, if known. */
    readonly engineerId: Getter<bigint | null>;
    /** Unlock status. */
    readonly progress: Getter<string | null>;
    /** Access rank. */
    readonly rank: Getter<number | null>;
    /** Percentage towards the next access rank. */
    readonly rankProgress: Getter<number | null>;
}

/** A hired crew member. */
export interface CrewMember {
    /** Crew member identifier. */
    readonly crewId: bigint;
    /** Crew member's name. */
    readonly name: Getter<string | null>;
    /** Current assignment. */
    readonly role: Getter<string | null>;
    /** Faction at the time of hiring. */
    readonly faction: Getter<string | null>;
    /** Combat rank. */
    readonly rank: Getter<number | null>;
}

/** A mission in the commander's journal. */
export interface Mission {
    /** Mission identifier. */
    readonly missionId: bigint;
    /** Mission title. */
    readonly name: Getter<string | null>;
    /** Most recent mission status. */
    readonly status: Getter<string | null>;
    /** Issuing faction. */
    readonly faction: Getter<string | null>;
    /** Destination system. */
    readonly destination: Getter<string | null>;
    /** Destination station. */
    readonly station: Getter<string | null>;
    /** UTC expiration time. */
    readonly expiry: Getter<string | null>;
    /** Offered reward in credits. */
    readonly reward: Getter<number | null>;
    /** Commodity involved. */
    readonly commodity: Getter<string | null>;
    /** Requested quantity. */
    readonly quantity: Getter<number | null>;
    /** Whether the mission involves passengers. */
    readonly passenger: Getter<boolean | null>;
}

/** One recorded game session. */
export interface GameSession {
    /** Stable session identifier. */
    readonly id: string;
    /** UTC login time. */
    readonly startedAt: string;
    /** UTC end time, or null while the session is open. */
    readonly endedAt: string | null;
    /** True when a subsequent login closed an unfinished session. */
    readonly interrupted: boolean;
    /** Game mode selected at login. */
    readonly gameMode: string | null;
    /** Name of the private group, if any. */
    readonly privateGroup: string | null;
    /** Reported game version. */
    readonly gameVersion: string | null;
    /** Game build at login. */
    readonly build: string | null;
    /** Credit balance at login, if known. */
    readonly startCredits: number | null;
    /** Last balance at the end of the session, if known. */
    readonly endCredits: number | null;
}
