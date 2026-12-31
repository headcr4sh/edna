// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import type { GameSession } from "../commanderTypes.ts";

/** Public fields of the Commander page. */
export interface CommanderInfo {
    name: string | null;
    credits: number | null;
    active: boolean;
}

/** One ship. Null values denote unknown properties or a missing current ship. */
export interface ShipInfo {
    /** Local ship identifier within this commander's fleet. */
    id: bigint | null;
    /** Player-assigned name. */
    name: string | null;
    /** Player-assigned ship identification. */
    ident: string | null;
    /** Journal ship type. */
    type: string | null;
    /** Remaining hull integrity as a fraction. */
    hullHealth: number | null;
    /** Fuel in the main tank. */
    fuel: number | null;
    /** Capacity of the main tank. */
    fuelCapacity: number | null;
    /** Cargo currently on board. */
    cargo: number | null;
    /** Maximum cargo capacity. */
    cargoCapacity: number | null;
    /** Last reported maximum jump range in light years. */
    maxJumpRange: number | null;
    /** System of the current or stored ship. */
    systemName: string | null;
    /** Last known system address. */
    systemAddress: bigint | null;
    /** Docked market or carrier. */
    marketId: bigint | null;
}

/** Current personal carrier. */
export interface CarrierInfo {
    id: bigint | null;
    name: string | null;
    callsign: string | null;
    balance: number | null;
    fuel: number | null;
    capacity: number | null;
    freeSpace: number | null;
    systemName: string | null;
    systemAddress: bigint | null;
    bodyId: bigint | null;
}

/** A confirmed carrier position. */
export interface CarrierVisit {
    /** UTC time of observation. */
    at: string;
    /** Destination system address. */
    systemAddress: bigint;
    /** System name, if reported. */
    systemName: string | null;
    /** Body in the destination system. */
    bodyId: bigint | null;
    /** Name of the body, if reported. */
    bodyName: string | null;
}

export interface Topics {
    commander: CommanderInfo;
    ships: ShipInfo;
    carrier: CarrierInfo;
}

export type Topic = keyof Topics;

export interface Subscription {
    type: "subscribe" | "unsubscribe";
    topic: Topic;
}

export type Change<K extends Topic = Topic> = K extends Topic
    ? { topic: K; type: "initial"; data: Topics[K] } | { topic: K; type: "update"; data: Partial<Topics[K]> }
    : never;

export type CommanderMessage = Change<"commander">;
export type Message = Change | { type: "batch"; changes: Change[] };

/** The fleet API uses decimal strings for numeric IDs. Session IDs remain opaque strings. */
export function encode(value: unknown): string {
    return JSON.stringify(value, (_key, item: unknown) => typeof item === "bigint" ? String(item) : item);
}

/** Decode the fleet endpoints and topic messages, preserving even small IDs as bigint. */
export function decode<T>(json: string): T {
    return JSON.parse(json, (key, value: unknown) => {
        if (typeof value === "string" && (key === "id" || key === "marketId" || key === "systemAddress" || key === "bodyId")) {
            return BigInt(value);
        }
        return value;
    }) as T;
}

/** A page of the last played commander's sessions, newest first. */
export interface SessionPage {
    commander: string | null;
    sessions: readonly GameSession[];
    more: boolean;
}

export const pageSize = 12;
