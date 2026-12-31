// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import { CarrierDirectory } from "./CarrierDirectory.ts";
import { CommanderInventory, inventoryEvents } from "./CommanderInventory.ts";
import { CommanderProfile, profileEvents } from "./CommanderProfile.ts";
import { type JournalPosition, JournalReader } from "./ed-journal/index.ts";
import { EdnaDatabase } from "./EdnaDatabase.ts";
import { id } from "./ids.ts";
import { registerJournalConsumerFactory } from "./journal.ts";
import { JournalContext } from "./JournalContext.ts";
import { paymentEvents, payments } from "./payments.ts";
import type { Row } from "./sqlite/Database.ts";
import type { Write } from "./sqlite/protocol.ts";
import { type Event, JournalState, flag, items, num, symbol, text } from "./state.ts";
import { travel } from "./travel.ts";

const start = `INSERT INTO game_session(id,fid,started_at,mode,private_group,game_version,build,start_credits)
    VALUES(?,?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET ended_at=NULL, interrupted=0, end_credits=NULL`;
const finish = "UPDATE game_session SET ended_at=?, interrupted=?, end_credits=? WHERE id=?";
const payment = `INSERT INTO credit_transaction(session_id,journal_file,journal_offset,part,at,system_address,station_id,station_name,
    event,activity,amount,description,quantity,internal,inferred) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
    ON CONFLICT(journal_file,journal_offset,part) DO UPDATE SET amount=excluded.amount, internal=excluded.internal,
    session_id=excluded.session_id,system_address=excluded.system_address,station_id=excluded.station_id,station_name=excluded.station_name`;

/** Recognizes real ships without mistaking spacesuit or auxiliary vehicle IDs for ship IDs. */
export function shipId(data: Event): bigint | null {
    if (/suit|taxi|dropshiptaxi|^testbuggy|^buggy|^fighter|^lander|^srv/u.test(symbol(data.Ship))) {
        return null;
    }
    return id(data.NewShipID ?? data.ShipID);
}

/** Maintains the commander's current circumstances, game sessions and credit ledger. */
export class CommanderConsumer extends JournalState {
    /** Last known state per commander. */
    readonly #state = this.table("commander");

    /** Profile and inventory use this consumer's tables and checkpoint lifecycle. */
    public readonly profile = new CommanderProfile(this.table.bind(this));
    public readonly inventory = new CommanderInventory(this.table.bind(this));

    /** Commander displayed after replay, including after logout. */
    #selected: string | null = null;

    /** Only committed data can reach the HTTP server and local clients. */
    #current: { fid: string | null; active: boolean; row?: Readonly<Row> } = { fid: null, active: false };
    readonly #listeners = new Set<() => void>();

    /** Payments reported by the currently visited construction depot. */
    readonly #prices = this.table("depot_payment", "market_id", "commodity");

    /** Commander and session currently receiving payments. */
    #active: { fid: string; id: string } | undefined;

    /** Identity of the commander's personal carrier for internal transfers. */
    readonly #directory: CarrierDirectory;

    private constructor(database: EdnaDatabase, directory: CarrierDirectory) {
        super(database);
        this.#directory = directory;
    }

    /**
     * Loads the last played commander and subscribes to subsequent journal changes.
     *
     * @param database  - Application database.
     * @param reader    - Shared journal reader.
     * @param context   - Current commander and crew status.
     * @param directory - Carrier identities.
     * @returns A consumer initialized from the database.
     */
    public static async create(database: EdnaDatabase, reader: JournalReader, context: JournalContext,
            directory: CarrierDirectory): Promise<CommanderConsumer> {
        const consumer = new CommanderConsumer(database, directory);
        await consumer.load();
        consumer.publish();
        consumer.#subscribe(reader, context);
        return consumer;
    }

    #subscribe(reader: JournalReader, context: JournalContext): void {
        this.listen(reader, profileEvents, data => {
            if (context.fid != null) {
                this.profile.update(context.fid, data);
            }
        });
        this.listen(reader, inventoryEvents, data => {
            if (context.fid != null) {
                this.inventory.update(context.fid, data);
            }
        });
        this.listen(reader, [
            "Commander", "NewCommander", "LoadGame", "Shutdown", "Music", "GameModeChange",
            "Location", "CarrierJump", "CarrierLocation", "FSDJump", "Docked", "Undocked",
            "SupercruiseExit", "SupercruiseEntry", "ApproachBody", "LeaveBody", "Touchdown", "Liftoff", "Embark", "Disembark", "Died",
            "LaunchSRV", "DockSRV", "LaunchFighter", "DockFighter", "VehicleSwitch", "Loadout", "ShipyardSwap", "ShipyardNew",
            "Powerplay", "PowerplayJoin", "PowerplayLeave", "PowerplayDefect", "PowerplayRank", "PowerplayMerits",
            "SquadronStartup", "JoinedSquadron", "SquadronCreated", "LeftSquadron", "KickedFromSquadron", "DisbandedSquadron",
            "SquadronPromotion", "SquadronDemotion", "SuitLoadout", "SwitchSuitLoadout", "ColonisationConstructionDepot", ...paymentEvents
        ], (data, pos) => {
            if (data.event === "Music" && data.MusicTrack !== "MainMenu") {
                return;
            }
            const fid = context.fid;
            const writes: Write[] = [];
            if (data.event === "Shutdown" || data.event === "Music") {
                this.#end(writes, data.timestamp, false);
            } else if (fid != null && (data.event === "Commander" || data.event === "NewCommander" || data.event === "LoadGame")) {
                const state = this.#state.edit(fid);
                this.#selected = fid;
                const name = text(data.Name ?? data.Commander) ?? state.name;
                if (state.name == null) {
                    // Sessions and observations can reference a new commander before the first checkpoint.
                    writes.push([ "INSERT INTO commander(fid,name,updated_at) VALUES(?,?,?) ON CONFLICT(fid) DO NOTHING", [ fid, name, data.timestamp ] ]);
                }
                state.name = name;
                state.updated_at = data.timestamp;
                if (data.event === "LoadGame") {
                    this.#start(fid, data, pos, writes);
                }
            } else if (fid != null && !context.telepresence) {
                const state = this.#state.edit(fid);
                if (data.event === "CarrierLocation") {
                    // A remote carrier report does not imply the player returned from the menu.
                    travel(fid, state, data, writes);
                    return;
                }
                // MainMenu also plays during some in-game transitions. If gameplay continues
                // without another LoadGame in this file, keep the same session and balance.
                const last = text(state.session_id);
                if (this.#active == null && last?.startsWith(`${pos.file}:`) === true) {
                    this.#active = { fid, id: last };
                    writes.push([ "UPDATE game_session SET ended_at=NULL,end_credits=NULL WHERE id=?", [ last ] ]);
                }
                state.updated_at = data.timestamp;
                switch (data.event) {
                    case "Location": case "CarrierJump": case "FSDJump": case "Docked": case "Undocked":
                        travel(fid, state, data, writes);
                        break;
                }
                this.#update(state, data);
                if (data.event === "ColonisationConstructionDepot" && id(data.MarketID) != null) {
                    this.#prices.clear(fid);
                    for (const item of items(data.ResourcesRequired)) {
                        this.#prices.put(fid, { market_id: id(data.MarketID), commodity: symbol(item.Name), price: num(item.Payment) });
                    }
                } else if (data.event === "Undocked") {
                    this.#prices.clear(fid);
                } else if (this.#active?.fid === fid && paymentEvents.includes(data.event)) {
                    this.#payments(fid, this.#active.id, state, data, pos, writes);
                }
            }
            if (writes.length > 0) {
                return this.database.sql.batch(writes);
            }
        });
    }

    /** @inheritdoc */
    protected override async load(): Promise<void> {
        await super.load();
        const current = await this.database.sql.get<{ fid: string; session_id: string | null; active: number }>(
            "SELECT fid,session_id,active FROM current_commander"
        );
        this.#selected = current?.fid ?? null;
        this.#active = current?.active && current.session_id != null ? { fid: current.fid, id: current.session_id } : undefined;
    }

    /** @inheritdoc */
    public override resetForReplay(): void {
        // Keep identities referenced by historical rows while rebuilding the current state.
        const identities = this.#state.identities();
        super.resetForReplay();
        for (const [ fid, row ] of identities) {
            this.#state.put(fid, { name: row.name, updated_at: row.updated_at });
        }
        this.#active = undefined;
        this.#selected = null;
    }

    /** Last committed commander. Changes during a transaction stay private. */
    public get current(): { fid: string | null; active: boolean; row?: Readonly<Row> } {
        return this.#current;
    }

    /** Observe commits until the returned function is called. */
    public onCommit(listener: () => void): () => void {
        this.#listeners.add(listener);
        return () => { this.#listeners.delete(listener); };
    }

    /** @inheritdoc */
    public publish(): void {
        const fid = this.#selected;
        const active = this.#active?.fid === fid;
        const row = this.#state.committed(fid);
        if (row !== this.#current.row || fid !== this.#current.fid || active !== this.#current.active) {
            this.#current = { fid, active, row };
        }
        for (const listener of this.#listeners) {
            listener();
        }
    }

    /**
     * Supplies location and ship changes to other consumers within the same transaction.
     *
     * @internal
     */
    public pendingTravel(fid: string): { shipId: bigint | null; stationId: bigint | null; stationName: string | null } {
        const row = this.#state.get(fid);
        return { shipId: id(row?.active_ship_id), stationId: id(row?.station_id), stationName: text(row?.station_name) };
    }

    #end(writes: Write[], at: string, interrupted: boolean): void {
        if (this.#active != null) {
            const { fid, id: session } = this.#active;
            const state = this.#state.get(fid);
            writes.push([ finish, [ at, Number(interrupted), state?.credits ?? null, session ] ]);
            this.#active = undefined;
        }
    }

    #start(fid: string, data: Event, pos: JournalPosition, writes: Write[]): void {
        this.#end(writes, data.timestamp, true);
        this.#prices.clear(fid);
        const state = this.#state.edit(fid);
        const session = `${pos.file}:${pos.offset}`;
        const credits = num(data.Credits);
        // Operations report their settlement only through the next LoadGame balance.
        const last = text(state.session_id);
        if (state.activity === "Operation" && last?.startsWith(`${pos.file}:`) === true && credits != null && typeof state.credits === "number") {
            const difference = credits - state.credits;
            if (difference > 0) {
                writes.push([ payment, [ last, pos.file, pos.offset, 0, data.timestamp, state.system_address ?? null,
                    id(state.station_id), state.station_name ?? null, data.event, "operations", difference, null, null, 0, 1 ] ]);
                writes.push([ "UPDATE game_session SET end_credits=? WHERE id=?", [ credits, last ] ]);
            }
        }
        const ship = symbol(data.Ship);
        const foot = ship.includes("suit");
        const taxi = ship.includes("taxi") || data.Taxi === true;
        const vehicle = ship.includes("buggy") || ship.startsWith("lander") ? "srv" : "ship";
        Object.assign(state, {
            session_id: session, mode: text(data.GameMode), private_group: text(data.Group), credits: credits ?? state.credits ?? null,
            loan: num(data.Loan), horizons: flag(data.Horizons), odyssey: flag(data.Odyssey), game_version: text(data.gameversion),
            build: text(data.build), language: text(data.language), updated_at: data.timestamp, activity: null,
            vehicle: foot ? "foot" : (taxi ? "taxi" : vehicle), on_foot: Number(foot), taxi: Number(taxi), multicrew: 0,
            dead: Number(data.StartDead === true), landed: Number(data.StartLanded === true), active_ship_id: shipId(data) ?? state.active_ship_id ?? null
        });
        this.#active = { fid, id: session };
        writes.push([ start, [ session, fid, data.timestamp, state.mode, state.private_group, state.game_version, state.build, credits ] ]);
    }

    #payments(fid: string, session: string, state: Row, data: Event, pos: JournalPosition, writes: Write[]): void {
        const market = id(data.MarketID) ?? id(state.station_id);
        const internal = data.event === "CarrierBankTransfer" || ((data.event === "MarketBuy" || data.event === "MarketSell")
            && market != null && this.#directory.owner(market) === fid);
        let part = 0;
        for (const entry of payments(data, commodity => num(this.#prices.get(fid, market, commodity)?.price))) {
            writes.push([ payment, [ session, pos.file, pos.offset, part++, data.timestamp, state.system_address ?? null,
                market, state.station_id === market ? state.station_name ?? null : null, data.event, entry.activity, entry.amount, entry.description,
                entry.quantity, Number(internal), 0 ] ]);
            if (typeof state.credits === "number") {
                state.credits += entry.amount;
            }
        }
        if (data.event === "CarrierBankTransfer" && typeof data.PlayerBalance === "number") {
            state.credits = data.PlayerBalance;
        }
    }

    #update(state: Row, data: Event): void {
        if (data.Taxi != null) {
            state.taxi = flag(data.Taxi);
        }
        if (data.Multicrew != null) {
            state.multicrew = flag(data.Multicrew);
        }
        switch (data.event) {
            case "Powerplay": case "PowerplayLeave": case "PowerplayJoin": case "PowerplayDefect":
                state.power = data.event === "PowerplayLeave" ? null : text(data.ToPower ?? data.Power);
                state.power_rank = num(data.Rank);
                state.merits = num(data.Merits);
                state.votes = num(data.Votes);
                state.pledged_seconds = num(data.TimePledged);
                break;
            case "PowerplayRank":
                state.power_rank = num(data.Rank);
                break;
            case "PowerplayMerits":
                state.merits = num(data.TotalMerits);
                break;
            case "SquadronStartup": case "JoinedSquadron": case "SquadronCreated": case "SquadronPromotion": case "SquadronDemotion":
                state.squadron = text(data.SquadronName);
                state.squadron_id = id(data.SquadronID);
                state.squadron_rank = num(data.CurrentRank ?? data.NewRank);
                state.squadron_rank_name = text(data.CurrentRankName ?? data.NewRankName);
                break;
            case "LeftSquadron": case "KickedFromSquadron": case "DisbandedSquadron":
                state.squadron = state.squadron_id = state.squadron_rank = state.squadron_rank_name = null;
                break;
            case "GameModeChange":
                state.activity = text(data.GameMode);
                break;
            case "Loadout": case "ShipyardSwap": case "ShipyardNew":
                state.active_ship_id = shipId(data) ?? state.active_ship_id ?? null;
                break;
            case "SwitchSuitLoadout": case "SuitLoadout":
                state.suit_id = id(data.SuitID);
                state.loadout_id = id(data.LoadoutID);
                break;
            case "Died": case "Resurrect":
                state.dead = Number(data.event === "Died");
                break;
            case "LaunchSRV": case "LaunchFighter":
                if (data.PlayerControlled !== false) {
                    state.vehicle = data.event === "LaunchSRV" ? "srv" : "fighter";
                }
                break;
            case "VehicleSwitch":
                state.vehicle = symbol(data.To);
                break;
            case "DockSRV": case "DockFighter":
                state.vehicle = "ship";
                break;
            case "Disembark": case "Embark":
                state.on_foot = Number(data.event === "Disembark");
                state.vehicle = data.Taxi ? "taxi" : "ship";
                if (state.on_foot || data.SRV) {
                    state.vehicle = state.on_foot ? "foot" : "srv";
                }
                state.body_id = id(data.BodyID);
                state.body_name = text(data.Body);
                break;
            case "Location": case "CarrierJump": case "FSDJump": case "SupercruiseExit": case "ApproachBody":
                if (data.OnFoot != null || data.event === "FSDJump") {
                    state.on_foot = Number(data.OnFoot === true);
                    state.vehicle = state.on_foot ? "foot" : (data.Taxi ? "taxi" : "ship");
                }
                if (data.InSRV === true) {
                    state.vehicle = "srv";
                }
                state.body_id = id(data.BodyID);
                state.body_name = text(data.Body);
                state.latitude = num(data.Latitude);
                state.longitude = num(data.Longitude);
                break;
            case "Undocked":
                state.landed = 0;
                state.latitude = state.longitude = null;
                break;
            case "SupercruiseEntry": case "LeaveBody":
                state.body_id = state.body_name = state.latitude = state.longitude = null;
                break;
            case "Liftoff": case "Touchdown":
                if (data.PlayerControlled !== false) {
                    state.landed = Number(data.event === "Touchdown");
                    state.latitude = state.landed ? num(data.Latitude) : null;
                    state.longitude = state.landed ? num(data.Longitude) : null;
                }
                break;
        }
    }
}

registerJournalConsumerFactory(CommanderConsumer, [ EdnaDatabase, JournalReader, JournalContext, CarrierDirectory ]);
