// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import { type ArrayMutator, type Getter, batch, createArraySignal, createSignal } from "@kayahr/signal";

import type { CommanderConsumer } from "./CommanderConsumer.ts";
import type {
    CommanderStatistic, CrewMember, Engineer, Equipment, EquipmentMod, InventoryItem, LoadoutWeapon, Material, Mission, PilotRank, Reputation, SuitLoadout
} from "./commanderTypes.ts";
import { id } from "./ids.ts";
import type { Row } from "./sqlite/Database.ts";
import { type StateTable, num, text } from "./state.ts";

/** A field reads the initial value once, then tracks changes to the same entry. */
type Field = <T>(column: string, decode: (value: unknown) => T) => Getter<T>;
type Update = (row: Readonly<Row>) => void;

function readBoolean(value: unknown): boolean | null {
    return value == null ? null : Boolean(value);
}

/** Freeze only the public array. The mutator retains its own writable backing store. */
function collection<T>(): [Getter<readonly T[]>, ArrayMutator<T>] {
    const [ read, mutate ] = createArraySignal<T>([]);
    return [ () => Object.freeze(read()), mutate ];
}

/** Optional local client for in-process tools. The web server never constructs these signals. */
export class CommanderSignals {
    public readonly fid = createSignal<string | null>(null);
    public readonly active = createSignal(false);
    public readonly name = createSignal<string | null>(null);
    public readonly updatedAt = createSignal<string | null>(null);
    public readonly sessionId = createSignal<string | null>(null);
    public readonly credits = createSignal<number | null>(null);
    public readonly loan = createSignal<number | null>(null);
    public readonly gameMode = createSignal<string | null>(null);
    public readonly privateGroup = createSignal<string | null>(null);
    public readonly gameVersion = createSignal<string | null>(null);
    public readonly build = createSignal<string | null>(null);
    public readonly language = createSignal<string | null>(null);
    public readonly horizons = createSignal<boolean | null>(null);
    public readonly odyssey = createSignal<boolean | null>(null);
    public readonly activity = createSignal<string | null>(null);
    public readonly activeShipId = createSignal<bigint | null>(null);
    public readonly vehicle = createSignal<string | null>(null);
    public readonly onFoot = createSignal<boolean | null>(null);
    public readonly taxi = createSignal<boolean | null>(null);
    public readonly multicrew = createSignal<boolean | null>(null);
    public readonly landed = createSignal<boolean | null>(null);
    public readonly dead = createSignal<boolean | null>(null);
    public readonly systemAddress = createSignal<bigint | null>(null);
    public readonly bodyId = createSignal<bigint | null>(null);
    public readonly bodyName = createSignal<string | null>(null);
    public readonly latitude = createSignal<number | null>(null);
    public readonly longitude = createSignal<number | null>(null);
    public readonly stationId = createSignal<bigint | null>(null);
    public readonly stationName = createSignal<string | null>(null);
    public readonly stationType = createSignal<string | null>(null);
    public readonly carrierAddress = createSignal<bigint | null>(null);
    public readonly docked = createSignal<boolean | null>(null);
    public readonly suitId = createSignal<bigint | null>(null);
    public readonly loadoutId = createSignal<bigint | null>(null);
    public readonly power = createSignal<string | null>(null);
    public readonly powerRank = createSignal<number | null>(null);
    public readonly merits = createSignal<number | null>(null);
    public readonly votes = createSignal<number | null>(null);
    public readonly pledgedSeconds = createSignal<number | null>(null);
    public readonly squadron = createSignal<string | null>(null);
    public readonly squadronId = createSignal<bigint | null>(null);
    public readonly squadronRank = createSignal<number | null>(null);
    public readonly squadronRankName = createSignal<string | null>(null);
    public readonly inventory = collection<InventoryItem>();
    public readonly materials = collection<Material>();
    public readonly equipment = collection<Equipment>();
    public readonly equipmentMods = collection<EquipmentMod>();
    public readonly loadouts = collection<SuitLoadout>();
    public readonly loadoutWeapons = collection<LoadoutWeapon>();
    public readonly ranks = collection<PilotRank>();
    public readonly reputation = collection<Reputation>();
    public readonly statistics = collection<CommanderStatistic>();
    public readonly engineers = collection<Engineer>();
    public readonly crew = collection<CrewMember>();
    public readonly missions = collection<Mission>();

    readonly #tables: StateTable[] = [];
    #last?: Readonly<Row>;

    public constructor(consumer: CommanderConsumer) {
        const signals = this;
        this.#project(consumer.inventory.inventory, signals.inventory[1], (row, field) => ({
            container: row.container === "ShipLocker" ? "ShipLocker" : "Backpack",
            category: String(row.category), name: String(row.name), quantity: field("quantity", num),
            ownerId: id(row.owner_id) ?? 0n, missionId: id(row.mission_id) ?? 0n
        }));
        this.#project(consumer.inventory.materials, signals.materials[1], (row, field) => ({
            category: String(row.category), name: String(row.name), quantity: field("quantity", num)
        }));
        this.#project(consumer.inventory.equipment, signals.equipment[1], (row, field) => ({
            id: id(row.id)!, type: row.type === "suit" ? "suit" : "weapon", name: field("name", text), grade: field("grade", num)
        }));
        this.#project(consumer.inventory.mods, signals.equipmentMods[1], row => ({ equipmentId: id(row.id)!, name: String(row.name) }));
        this.#project(consumer.inventory.loadouts, signals.loadouts[1], (row, field) => ({
            id: id(row.id)!, name: field("name", text), suitId: field("suit_id", id)
        }));
        this.#project(consumer.inventory.weapons, signals.loadoutWeapons[1], (row, field) => ({
            loadoutId: id(row.loadout_id)!, slot: String(row.slot), weaponId: field("weapon_id", value => id(value)!)
        }));
        this.#project(consumer.profile.ranks, signals.ranks[1], (row, field) => ({
            discipline: String(row.discipline), rank: field("rank", num), progress: field("progress", num)
        }));
        this.#project(consumer.profile.reputation, signals.reputation[1], (row, field) => ({
            faction: String(row.faction), reputation: field("reputation", num)
        }));
        this.#project(consumer.profile.statistics, signals.statistics[1], (row, field) => ({
            category: String(row.category), statistic: String(row.statistic),
            value: field("value", value => typeof value === "number" || typeof value === "bigint" ? value : String(value))
        }));
        this.#project(consumer.profile.engineers, signals.engineers[1], (row, field) => ({
            name: String(row.name), engineerId: field("engineer_id", id), progress: field("progress", text),
            rank: field("rank", num), rankProgress: field("rank_progress", num)
        }));
        this.#project(consumer.profile.crew, signals.crew[1], (row, field) => ({
            crewId: id(row.crew_id)!, name: field("name", text), role: field("role", text), faction: field("faction", text), rank: field("rank", num)
        }));
        this.#project(consumer.profile.missions, signals.missions[1], (row, field) => ({
            missionId: id(row.mission_id)!, name: field("name", text), status: field("status", text), faction: field("faction", text),
            destination: field("destination", text), station: field("station", text), expiry: field("expiry", text), reward: field("reward", num),
            commodity: field("commodity", text), quantity: field("quantity", num), passenger: field("passenger", readBoolean)
        }));
        const publish = (): void => batch(() => this.#publish(consumer));
        consumer.onCommit(publish);
        publish();
    }

    /** Bind stable entries to their primary keys. Only additions and removals change the array. */
    #project<T extends object>(table: StateTable, list: ArrayMutator<T>, create: (row: Readonly<Row>, field: Field) => T): void {
        const entries = new Map<string, Update[]>();
        const order: string[] = [];
        this.#tables.push(table);
        table.project((rows, changes) => {
            if (changes == null) {
                entries.clear();
                order.length = 0;
                list.clear();
            }
            for (const key of changes ?? rows.keys()) {
                const row = rows.get(key);
                const existing = entries.get(key);
                if (row == null) {
                    if (existing != null) {
                        const index = order.indexOf(key);
                        order.splice(index, 1);
                        list.splice(index, 1);
                        entries.delete(key);
                    }
                } else if (existing != null) {
                    for (const update of existing) {
                        update(row);
                    }
                } else {
                    const updates: Update[] = [];
                    const item = create(row, (column, decode) => {
                        const [ read, write ] = createSignal(decode(row[column]));
                        updates.push(next => write(decode(next[column])));
                        return read;
                    });
                    entries.set(key, updates);
                    order.push(key);
                    list.push(Object.freeze(item));
                }
            }
        });
    }

    #publish(consumer: CommanderConsumer): void {
        const signals = this;
        const { fid, active, row } = consumer.current;
        signals.fid[1](fid);
        signals.active[1](active);
        if (row !== this.#last) {
            signals.name[1](text(row?.name));
            signals.updatedAt[1](text(row?.updated_at));
            signals.sessionId[1](text(row?.session_id));
            signals.credits[1](num(row?.credits));
            signals.loan[1](num(row?.loan));
            signals.gameMode[1](text(row?.mode));
            signals.privateGroup[1](text(row?.private_group));
            signals.gameVersion[1](text(row?.game_version));
            signals.build[1](text(row?.build));
            signals.language[1](text(row?.language));
            signals.horizons[1](readBoolean(row?.horizons));
            signals.odyssey[1](readBoolean(row?.odyssey));
            signals.activity[1](text(row?.activity));
            signals.activeShipId[1](id(row?.active_ship_id));
            signals.vehicle[1](text(row?.vehicle));
            signals.onFoot[1](readBoolean(row?.on_foot));
            signals.taxi[1](readBoolean(row?.taxi));
            signals.multicrew[1](readBoolean(row?.multicrew));
            signals.landed[1](readBoolean(row?.landed));
            signals.dead[1](readBoolean(row?.dead));
            signals.systemAddress[1](id(row?.system_address));
            signals.bodyId[1](id(row?.body_id));
            signals.bodyName[1](text(row?.body_name));
            signals.latitude[1](num(row?.latitude));
            signals.longitude[1](num(row?.longitude));
            signals.stationId[1](id(row?.station_id));
            signals.stationName[1](text(row?.station_name));
            signals.stationType[1](text(row?.station_type));
            signals.carrierAddress[1](id(row?.carrier_address));
            signals.docked[1](readBoolean(row?.docked));
            signals.suitId[1](id(row?.suit_id));
            signals.loadoutId[1](id(row?.loadout_id));
            signals.power[1](text(row?.power));
            signals.powerRank[1](num(row?.power_rank));
            signals.merits[1](num(row?.merits));
            signals.votes[1](num(row?.votes));
            signals.pledgedSeconds[1](num(row?.pledged_seconds));
            signals.squadron[1](text(row?.squadron));
            signals.squadronId[1](id(row?.squadron_id));
            signals.squadronRank[1](num(row?.squadron_rank));
            signals.squadronRankName[1](text(row?.squadron_rank_name));
            this.#last = row;
        }
        for (const table of this.#tables) {
            table.publish(fid);
        }
    }
}
