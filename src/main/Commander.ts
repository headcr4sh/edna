// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import { injector } from "@kayahr/di";

import { CommanderConsumer } from "./CommanderConsumer.ts";
import { CommanderSignals } from "./CommanderSignals.ts";
import type { GameSession } from "./commanderTypes.ts";
import { EdnaDatabase } from "./EdnaDatabase.ts";
import { readGameSessions } from "./server/gameSessions.ts";

/** Read-only data for the active or last played commander. */
export class Commander {
    /** Used only for explicit history queries. */
    readonly #database: EdnaDatabase;

    /** Frontier ID of the active or last played commander. */
    public readonly fid;

    /** Whether the selected commander has an open game session. */
    public readonly active;

    /** Commander name. */
    public readonly name;

    /** UTC time of the last recorded commander update. */
    public readonly updatedAt;

    /** Last game session identifier. */
    public readonly sessionId;

    /** Current credit balance. */
    public readonly credits;

    /** Outstanding loan in credits. */
    public readonly loan;

    /** Game mode selected at login. */
    public readonly gameMode;

    /** Private group name. */
    public readonly privateGroup;

    /** Game version reported at login. */
    public readonly gameVersion;

    /** Game build. */
    public readonly build;

    /** Game language. */
    public readonly language;

    /** Whether Horizons is enabled. */
    public readonly horizons;

    /** Whether Odyssey is enabled. */
    public readonly odyssey;

    /** Current game activity. */
    public readonly activity;

    /** Last real ship ID, including while on foot. */
    public readonly activeShipId;

    /** Current vehicle or foot travel mode. */
    public readonly vehicle;

    /** Whether the commander is on foot. */
    public readonly onFoot;

    /** Whether the commander is using a taxi. */
    public readonly taxi;

    /** Whether the commander is in multicrew. */
    public readonly multicrew;

    /** Whether the ship has landed. */
    public readonly landed;

    /** Whether the commander is dead. */
    public readonly dead;

    /** Last confirmed system address. */
    public readonly systemAddress;

    /** Current body ID within the system. */
    public readonly bodyId;

    /** Current body name. */
    public readonly bodyName;

    /** Latitude in degrees. */
    public readonly latitude;

    /** Longitude in degrees. */
    public readonly longitude;

    /** Current station or carrier market ID. */
    public readonly stationId;

    /** Station name or carrier callsign. */
    public readonly stationName;

    /** Type of the current station. */
    public readonly stationType;

    /** Last reported system address of the carrier the commander boarded. */
    public readonly carrierAddress;

    /** Whether the commander is docked. */
    public readonly docked;

    /** Current suit ID. */
    public readonly suitId;

    /** Current suit loadout ID. */
    public readonly loadoutId;

    /** Power to which the commander is pledged. */
    public readonly power;

    /** Rank with the current power. */
    public readonly powerRank;

    /** Merits with the current power. */
    public readonly merits;

    /** Available votes. */
    public readonly votes;

    /** Time pledged to the current power in seconds. */
    public readonly pledgedSeconds;

    /** Squadron name. */
    public readonly squadron;

    /** Squadron ID. */
    public readonly squadronId;

    /** Squadron rank. */
    public readonly squadronRank;

    /** Squadron rank name. */
    public readonly squadronRankName;

    /** Personal inventory, including backpack and ship locker contents. */
    public readonly inventory;

    /** Engineering materials by category. */
    public readonly materials;

    /** Known suits and weapons. */
    public readonly equipment;

    /** Modifications installed on suits and weapons. */
    public readonly equipmentMods;

    /** Known suit loadouts. */
    public readonly loadouts;

    /** Weapons assigned to each suit loadout. */
    public readonly loadoutWeapons;

    /** Pilot ranks and progress. */
    public readonly ranks;

    /** Reputation by faction. */
    public readonly reputation;

    /** Latest journal statistics. */
    public readonly statistics;

    /** Known engineers and unlock progress. */
    public readonly engineers;

    /** Hired crew members. */
    public readonly crew;

    /** Current missions. */
    public readonly missions;

    /** @internal */
    public constructor(database: EdnaDatabase, consumer: CommanderConsumer) {
        const signals = new CommanderSignals(consumer);
        this.#database = database;
        this.fid = signals.fid[0];
        this.active = signals.active[0];
        this.name = signals.name[0];
        this.updatedAt = signals.updatedAt[0];
        this.sessionId = signals.sessionId[0];
        this.credits = signals.credits[0];
        this.loan = signals.loan[0];
        this.gameMode = signals.gameMode[0];
        this.privateGroup = signals.privateGroup[0];
        this.gameVersion = signals.gameVersion[0];
        this.build = signals.build[0];
        this.language = signals.language[0];
        this.horizons = signals.horizons[0];
        this.odyssey = signals.odyssey[0];
        this.activity = signals.activity[0];
        this.activeShipId = signals.activeShipId[0];
        this.vehicle = signals.vehicle[0];
        this.onFoot = signals.onFoot[0];
        this.taxi = signals.taxi[0];
        this.multicrew = signals.multicrew[0];
        this.landed = signals.landed[0];
        this.dead = signals.dead[0];
        this.systemAddress = signals.systemAddress[0];
        this.bodyId = signals.bodyId[0];
        this.bodyName = signals.bodyName[0];
        this.latitude = signals.latitude[0];
        this.longitude = signals.longitude[0];
        this.stationId = signals.stationId[0];
        this.stationName = signals.stationName[0];
        this.stationType = signals.stationType[0];
        this.carrierAddress = signals.carrierAddress[0];
        this.docked = signals.docked[0];
        this.suitId = signals.suitId[0];
        this.loadoutId = signals.loadoutId[0];
        this.power = signals.power[0];
        this.powerRank = signals.powerRank[0];
        this.merits = signals.merits[0];
        this.votes = signals.votes[0];
        this.pledgedSeconds = signals.pledgedSeconds[0];
        this.squadron = signals.squadron[0];
        this.squadronId = signals.squadronId[0];
        this.squadronRank = signals.squadronRank[0];
        this.squadronRankName = signals.squadronRankName[0];
        this.inventory = signals.inventory[0];
        this.materials = signals.materials[0];
        this.equipment = signals.equipment[0];
        this.equipmentMods = signals.equipmentMods[0];
        this.loadouts = signals.loadouts[0];
        this.loadoutWeapons = signals.loadoutWeapons[0];
        this.ranks = signals.ranks[0];
        this.reputation = signals.reputation[0];
        this.statistics = signals.statistics[0];
        this.engineers = signals.engineers[0];
        this.crew = signals.crew[0];
        this.missions = signals.missions[0];
    }

    /**
     * Reads the selected commander's game sessions on demand, newest first.
     *
     * @returns The recorded sessions, or an empty list before a commander is known.
     */
    public async getGameSessions(): Promise<readonly GameSession[]> {
        const fid = this.fid();
        if (fid == null) {
            return [];
        }
        return readGameSessions(this.#database, fid);
    }
}

injector.setClass(Commander, { inject: [ EdnaDatabase, CommanderConsumer ] });
