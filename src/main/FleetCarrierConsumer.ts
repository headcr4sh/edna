// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import { CommanderConsumer } from "./CommanderConsumer.ts";
import { JournalReader } from "./ed-journal/index.ts";
import { EdnaDatabase } from "./EdnaDatabase.ts";
import { id } from "./ids.ts";
import { registerJournalConsumerFactory } from "./journal.ts";
import { JournalContext } from "./JournalContext.ts";
import type { Row } from "./sqlite/Database.ts";
import { type Event, type Fields, JournalState, fields, flag, items, num, symbol, text } from "./state.ts";

const serviceSpace: Record<string, number> = {
    bartender: 150, blackmarket: 250, exploration: 120, outfitting: 1750, pioneersupplies: 200, rearm: 250, refuel: 500,
    repair: 180, shipyard: 3000, vistagenomics: 120, voucherredemption: 100
};
const tariffs = [ "rearm", "refuel", "repair", "outfitting", "shipyard", "pioneersupplies" ];
const arrival = `INSERT INTO carrier_visit(carrier_id,at,system_address,system_name,body_id,body_name)
    VALUES(?,?,?,?,?,?) ON CONFLICT(carrier_id,at,system_address) DO NOTHING`;

function adjust(row: Row, key: string, delta: number): void {
    const value = num(row[key]);
    if (value != null) {
        row[key] = value + delta;
    }
}

/** Personal fleet carrier, including confirmed movements independent of the commander's own journey. */
export class FleetCarrierConsumer extends JournalState {
    readonly #state = this.table("commander_carrier");
    readonly #tariffs = this.table("carrier_tariff", "service");
    readonly #services = this.table("carrier_service", "role");
    readonly #packs = this.table("carrier_pack", "type", "theme", "tier");
    readonly #orders = this.table("carrier_order", "commodity", "black_market");
    readonly #cargo = this.table("carrier_cargo", "commodity");

    /**
     * Tracks a personal carrier for each commander.
     *
     * @param database  - Application database.
     * @param reader    - Shared journal reader.
     * @param context   - Current commander.
     * @param commander - Docking context for cargo movements.
     *
     * @internal
     */
    public static async create(database: EdnaDatabase, reader: JournalReader, context: JournalContext,
            commander: CommanderConsumer): Promise<FleetCarrierConsumer> {
        const consumer = new FleetCarrierConsumer(database);
        await consumer.load();
        consumer.#subscribe(reader, context, commander);
        return consumer;
    }

    private constructor(database: EdnaDatabase) {
        super(database);
    }

    #subscribe(reader: JournalReader, context: JournalContext, commander: CommanderConsumer): void {
        this.listen(reader, [
            "CarrierBuy", "CarrierStats", "CarrierNameChange", "CarrierFinance", "CarrierBankTransfer", "CarrierDepositFuel", "CarrierCrewServices",
            "CarrierDockingPermission", "CarrierShipPack", "CarrierModulePack", "CarrierTradeOrder", "CarrierDecommission",
            "CarrierCancelDecommission", "CarrierJumpRequest", "CarrierJumpCancelled", "CarrierJump", "CarrierLocation",
            "CargoTransfer", "MarketBuy", "MarketSell", "Location", "Docked"
        ], data => {
            const fid = context.fid;
            if (fid == null || data.CarrierType === "SquadronCarrier" || context.telepresence) {
                return;
            }
            const previous = this.#state.get(fid);
            const aboard = commander.pendingTravel(fid).stationId;
            const key = id(data.CarrierID ?? data.MarketID ?? aboard);
            if (key == null) {
                return;
            }
            if (key !== previous?.id) {
                const firstLocation = data.event === "CarrierLocation" && previous == null;
                if (!firstLocation && ![ "CarrierBuy", "CarrierStats", "CarrierNameChange" ].includes(data.event)) {
                    return;
                }
                this.clear(fid);
            }
            const state = this.#state.edit(fid);
            state.id = key;
            if (data.event === "CarrierBuy" || data.event === "CarrierStats" || data.event === "CarrierNameChange") {
                state.callsign = text(data.Callsign) ?? state.callsign ?? null;
                state.name = text(data.Name) ?? state.name ?? null;
            }
            state.updated_at = data.timestamp;
            switch (data.event) {
                case "CarrierBuy":
                    state.purchased_at = data.timestamp;
                    state.purchase_price = num(data.Price);
                    state.variant = text(data.Variant);
                    state.bought_at_market = id(data.BoughtAtMarket);
                    state.cargo = 0;
                    return this.#arrive(state, key, data);
                case "CarrierLocation": case "CarrierJump": case "Location": case "Docked":
                    return this.#arrive(state, key, data);
                case "CarrierJumpRequest":
                    state.jump_system = text(data.SystemName);
                    state.jump_address = id(data.SystemAddress);
                    state.jump_body = text(data.Body);
                    state.jump_body_id = id(data.BodyID);
                    state.departure_time = text(data.DepartureTime);
                    break;
                case "CarrierJumpCancelled":
                    this.#clearJump(state);
                    break;
                case "CarrierStats":
                    this.#stats(fid, state, data);
                    break;
                case "CarrierFinance": case "CarrierBankTransfer":
                    this.#finance(fid, state, data);
                    break;
                case "CarrierDockingPermission":
                    state.docking_access = text(data.DockingAccess);
                    state.allow_notorious = flag(data.AllowNotorious);
                    break;
                case "CarrierDepositFuel":
                    state.fuel = num(data.Total);
                    break;
                case "CarrierDecommission": case "CarrierCancelDecommission":
                    state.pending_decommission = Number(data.event === "CarrierDecommission");
                    state.scrap_time = text(data.ScrapTime);
                    break;
                case "CarrierCrewServices":
                    this.#crew(fid, state, data);
                    break;
                case "CarrierModulePack": case "CarrierShipPack":
                    this.#pack(fid, state, data);
                    break;
                case "CarrierTradeOrder": {
                    const commodity = symbol(data.Commodity);
                    const black = Number(data.BlackMarket === true);
                    const buy = num(data.PurchaseOrder);
                    const quantity = buy ?? num(data.SaleOrder) ?? 0;
                    const order = this.#orders.get(fid, commodity, black);
                    const reserved = order?.direction === "buy" ? num(order.quantity) ?? 0 : 0;
                    const delta = (data.CancelTrade ? 0 : buy ?? 0) - reserved;
                    if (num(state.reserved) != null && Number(state.reserved) + delta >= 0) {
                        adjust(state, "reserved", delta);
                        adjust(state, "free_space", -delta);
                    }
                    if (data.CancelTrade || quantity <= 0) {
                        this.#orders.remove(fid, commodity, black);
                    } else {
                        this.#orders.put(fid, { commodity, black_market: black, direction: buy == null ? "sell" : "buy",
                            quantity, price: num(data.Price) });
                    }
                    break;
                }
                case "CargoTransfer":
                    for (const move of items(data.Transfers)) {
                        const direction = symbol(move.Direction);
                        if (direction === "tocarrier" || direction === "toship") {
                            this.#move(fid, state, symbol(move.Type), (num(move.Count) ?? 0) * (direction === "tocarrier" ? 1 : -1));
                        }
                    }
                    break;
                case "MarketBuy": case "MarketSell":
                    this.#move(fid, state, symbol(data.Type), (num(data.Count) ?? 0) * (data.event === "MarketBuy" ? -1 : 1),
                        Number(data.BlackMarket === true));
                    const change = (num(data.TotalCost) ?? 0) - (num(data.TotalSale) ?? 0);
                    adjust(state, "balance", change);
                    adjust(state, "available_balance", change);
                    break;
            }
        });
    }

    /** Returns the last flushed carrier for the specified commander. */
    public committed(fid: string): Readonly<Row> | undefined {
        return this.#state.committed(fid);
    }

    /**
     * Returns the carrier location for moving stored ships along with their carrier.
     *
     * @param fid - Commander ID.
     * @returns Last known carrier state.
     */
    public current(fid: string): Readonly<Row> | undefined {
        return this.#state.get(fid);
    }

    #clearJump(state: Row): void {
        state.jump_address = state.jump_system = state.jump_body_id = state.jump_body = state.departure_time = null;
    }

    #arrive(state: Row, key: bigint, data: Event): void | Promise<void> {
        const address = id(data.SystemAddress);
        if (address == null) {
            return;
        }
        const system = text(data.StarSystem ?? data.Location);
        const orbit = data.event === "CarrierLocation" || data.event === "CarrierJump";
        const body = orbit ? id(data.BodyID) : null;
        const changed = address !== state.system_address || (body != null && state.body_id != null && body !== state.body_id);
        const reached = address === state.jump_address && (state.jump_body_id == null || body === state.jump_body_id);
        if (changed) {
            if (state.system_address != null) {
                state.fuel = state.current_range = null;
            }
            state.system_address = address;
            state.system_name = system;
            state.body_id = state.body_name = null;
        }
        if (body != null) {
            state.body_id = body;
            state.body_name = text(data.Body) ?? (reached ? state.jump_body : state.body_name) ?? null;
        }
        if (reached || data.event === "CarrierJump") {
            this.#clearJump(state);
        }
        if (changed) {
            return this.database.sql.batch([ [ arrival, [ key, data.timestamp, address, system, body, state.body_name ] ] ]);
        }
    }

    #stats(fid: string, state: Row, data: Event): void {
        const space = fields(data.SpaceUsage);
        const free = num(space.FreeSpace);
        Object.assign(state, {
            fuel: num(data.FuelLevel), current_range: num(data.JumpRangeCurr), max_range: num(data.JumpRangeMax),
            docking_access: text(data.DockingAccess), allow_notorious: flag(data.AllowNotorious),
            pending_decommission: flag(data.PendingDecommission), capacity: num(space.TotalCapacity),
            free_space: free == null ? null : free | 0, services_space: num(space.Crew), cargo: num(space.Cargo),
            reserved: num(space.CargoSpaceReserved), ship_space: num(space.ShipPacks), module_space: num(space.ModulePacks)
        });
        if (state.cargo === 0) {
            this.#cargo.clear(fid);
        }
        if (state.reserved === 0) {
            this.#orders.clear(fid, order => order.direction === "buy");
        }
        this.#finance(fid, state, fields(data.Finance));
        if (Array.isArray(data.Crew)) {
            this.#services.clear(fid);
            for (const crew of items(data.Crew)) {
                if (typeof crew.CrewRole === "string") {
                    this.#services.put(fid, { role: crew.CrewRole, active: flag(crew.Activated), enabled: flag(crew.Enabled),
                        crew_name: text(crew.CrewName) });
                }
            }
        }
        for (const type of [ "ShipPacks", "ModulePacks" ]) {
            if (Array.isArray(data[type])) {
                this.#packs.clear(fid, row => row.type === type);
                for (const pack of items(data[type])) {
                    this.#packs.put(fid, { type, theme: text(pack.PackTheme), tier: num(pack.PackTier) });
                }
            }
        }
    }

    #finance(fid: string, state: Row, data: Fields): void {
        state.balance = num(data.CarrierBalance) ?? state.balance ?? null;
        state.reserve_balance = num(data.ReserveBalance) ?? state.reserve_balance ?? null;
        const available = typeof state.balance === "number" && typeof state.reserve_balance === "number" ? state.balance - state.reserve_balance : null;
        state.available_balance = num(data.AvailableBalance) ?? available;
        state.reserve_percent = num(data.ReservePercent) ?? state.reserve_percent ?? null;
        // ed-journal expands legacy TaxRate into just the three original service rates.
        const legacy = data.TaxRate_rearm === data.TaxRate_refuel && data.TaxRate_rearm === data.TaxRate_repair
            && data.TaxRate_outfitting == null && data.TaxRate_shipyard == null && data.TaxRate_pioneersupplies == null;
        const common = num(data.TaxRate) ?? (legacy ? num(data.TaxRate_rearm) : null);
        for (const service of tariffs) {
            const rate = num(data[`TaxRate_${service}`]) ?? common;
            if (rate != null) {
                this.#tariffs.put(fid, { service, rate });
            }
        }
    }

    #crew(fid: string, state: Row, data: Event): void {
        const role = text(data.CrewRole);
        if (role == null) {
            return;
        }
        const row = this.#services.edit(fid, role);
        const previous = num(row.active) ?? 0;
        const operation = symbol(data.Operation);
        if (operation !== "replace") {
            row.active = Number(operation !== "deactivate");
            row.enabled = Number(row.active && operation !== "pause");
        }
        row.crew_name = operation === "deactivate" ? null : text(data.CrewName) ?? row.crew_name ?? null;
        const delta = (Number(row.active ?? 0) - previous) * (serviceSpace[role.toLowerCase()] ?? 0);
        adjust(state, "services_space", delta);
        adjust(state, "free_space", -delta);
    }

    #pack(fid: string, state: Row, data: Event): void {
        const type = data.event === "CarrierShipPack" ? "ShipPacks" : "ModulePacks";
        const theme = text(data.PackTheme);
        const tier = num(data.PackTier);
        if (theme == null || tier == null) {
            return;
        }
        if (data.Operation === "SellPack") {
            this.#packs.remove(fid, type, theme, tier);
        } else {
            this.#packs.put(fid, { type, theme, tier });
        }
        adjust(state, "balance", (num(data.Refund) ?? 0) - (num(data.Cost) ?? 0));
        // Pack sizes aren't in the journal. Recover the exact capacity with the next CarrierStats.
        state[type === "ShipPacks" ? "ship_space" : "module_space"] = null;
        state.free_space = null;
    }

    #move(fid: string, state: Row, commodity: string, delta: number, black?: number): void {
        if (!commodity || delta === 0) {
            return;
        }
        const cargo = this.#cargo.edit(fid, commodity);
        cargo.quantity = (num(cargo.quantity) ?? 0) + delta;
        if (cargo.quantity === 0) {
            this.#cargo.remove(fid, commodity);
        }
        adjust(state, "cargo", delta);
        if (state.cargo === 0) {
            this.#cargo.clear(fid);
        }
        let release = 0;
        if (black != null) {
            const order = this.#orders.get(fid, commodity, black);
            if (order?.direction === (delta > 0 ? "buy" : "sell")) {
                const filled = Math.min(Number(order.quantity), Math.abs(delta));
                if (delta > 0) {
                    release = Math.min(filled, num(state.reserved) ?? 0);
                    adjust(state, "reserved", -release);
                }
                const row = this.#orders.edit(fid, commodity, black);
                row.quantity = Number(row.quantity) - filled;
                if (row.quantity === 0) {
                    this.#orders.remove(fid, commodity, black);
                }
            }
        }
        adjust(state, "free_space", release - delta);
    }
}

registerJournalConsumerFactory(FleetCarrierConsumer, [ EdnaDatabase, JournalReader, JournalContext, CommanderConsumer ]);
