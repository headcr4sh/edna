// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import { CommanderConsumer, shipId } from "./CommanderConsumer.ts";
import { JournalReader } from "./ed-journal/index.ts";
import { EdnaDatabase } from "./EdnaDatabase.ts";
import { FleetCarrierConsumer } from "./FleetCarrierConsumer.ts";
import { id } from "./ids.ts";
import { registerJournalConsumerFactory } from "./journal.ts";
import { JournalContext } from "./JournalContext.ts";
import type { Row } from "./sqlite/Database.ts";
import { type Event, type Fields, JournalState, fields, flag, items, num, symbol, text } from "./state.ts";

const hangar = [ "StoredShips", "ShipyardBuy", "ShipyardNew", "ShipRedeemed", "ShipyardSwap", "ShipyardSell", "SellShipOnRebuy", "ShipyardTransfer" ];
const modules = [ "ModuleBuy", "ModuleSell", "ModuleRetrieve", "ModuleStore", "ModuleSwap", "MassModuleStore", "EngineerCraft" ];

/** Tracks the current fleet and fitted modules by commander and local ship ID. */
export class ShipsConsumer extends JournalState {
    readonly #ships = this.table("ship", "id");
    readonly #modules = this.table("ship_module", "ship_id", "slot");
    readonly #modifiers = this.table("ship_modifier", "ship_id", "slot", "label");
    readonly #cargo = this.table("ship_cargo", "ship_id", "commodity", "mission_id");
    readonly #stored = this.table("stored_module", "slot");

    /**
     * Registers ship, equipment, movement and repair events.
     *
     * @param database  - Application database.
     * @param reader    - Shared journal reader.
     * @param context   - Current commander and system.
     * @param commander - Active ship and activity.
     * @param carrier   - Personal carrier movements.
     *
     * @internal
     */
    public static async create(database: EdnaDatabase, reader: JournalReader, context: JournalContext,
            commander: CommanderConsumer, carrier: FleetCarrierConsumer): Promise<ShipsConsumer> {
        const consumer = new ShipsConsumer(database);
        await consumer.load();
        consumer.#subscribe(reader, context, commander, carrier);
        return consumer;
    }

    private constructor(database: EdnaDatabase) {
        super(database);
    }

    #subscribe(reader: JournalReader, context: JournalContext, commander: CommanderConsumer, carrier: FleetCarrierConsumer): void {
        this.listen(reader, [
            ...hangar, ...modules, "LoadGame", "Loadout", "SetUserShipName", "Location", "CarrierJump", "CarrierLocation", "FSDJump", "Docked",
            "Undocked", "HullDamage", "RepairDrone", "Repair", "RepairAll", "FuelScoop", "RefuelAll", "RefuelPartial", "ReservoirReplenished",
            "Cargo", "StoredModules", "ModuleSellRemote", "FetchRemoteModule", "MarketBuy", "MarketSell", "CargoTransfer", "CollectCargo",
            "MiningRefined", "EjectCargo", "BuyDrones", "SellDrones", "ColonisationContribution"
        ], data => {
            const fid = context.fid;
            if (fid == null || context.telepresence) {
                return;
            }
            const { shipId: active, stationId, stationName } = commander.pendingTravel(fid);
            const here = { system_address: context.address, system_name: context.name, market_id: stationId, station_name: stationName };
            const event = data.event;
            if (event === "CarrierJump" || event === "CarrierLocation") {
                const state = carrier.current(fid);
                if (state != null && state.system_address === id(data.SystemAddress)) {
                    for (const ship of this.#ships.rows(fid)) {
                        if (ship.market_id === state.id) {
                            Object.assign(this.#ships.edit(fid, ship.id), { system_address: state.system_address,
                                system_name: state.system_name, updated_at: data.timestamp });
                        }
                    }
                    for (const module of this.#stored.rows(fid)) {
                        if (module.market_id === state.id) {
                            this.#stored.edit(fid, module.slot).system_name = state.system_name;
                        }
                    }
                }
                if (event === "CarrierLocation" || (data.OnFoot && !here.market_id)) {
                    return;
                }
            }
            if (hangar.includes(event)) {
                this.#hangar(fid, active, data, here);
                return;
            }
            if (event === "StoredModules" || event === "ModuleSellRemote" || event === "FetchRemoteModule") {
                this.#storage(fid, data, here);
                return;
            }
            const key = shipId(data) ?? active;
            if (key == null || ((data.ShipID != null || event === "LoadGame" || event === "Loadout") && shipId(data) == null)
                    || data.Taxi || data.Multicrew) {
                return;
            }
            if (event === "Location" && (data.InSRV || (data.OnFoot && stationId == null))) {
                return;
            }
            const ship = this.#ships.edit(fid, key);
            ship.updated_at = data.timestamp;
            if (data.Ship != null) {
                ship.type = text(data.Ship);
            }
            if (modules.includes(event)) {
                this.#moduleChange(fid, key, data);
                return;
            }
            switch (event) {
                case "LoadGame": case "Loadout":
                    if (data.ShipName != null) {
                        ship.name = text(data.ShipName);
                        ship.ident = text(data.ShipIdent);
                    }
                    if (event === "Loadout") {
                        this.#loadout(fid, key, ship, data);
                    } else {
                        ship.fuel = num(data.FuelLevel);
                        ship.fuel_capacity = num(data.FuelCapacity);
                    }
                    break;
                case "SetUserShipName":
                    ship.name = text(data.UserShipName);
                    ship.ident = text(data.UserShipId);
                    break;
                case "FSDJump": case "Location": case "CarrierJump": case "Docked": case "Undocked":
                    Object.assign(ship, here, { in_transit: 0, arrival_time: null });
                    if (data.FuelLevel != null) {
                        ship.fuel = num(data.FuelLevel);
                    }
                    break;
                case "HullDamage":
                    if (data.PlayerPilot !== false && !data.Fighter) {
                        ship.hull_health = num(data.Health);
                        ship.repaired_points = 0;
                    }
                    break;
                case "RepairDrone":
                    if (num(data.HullRepaired) != null) {
                        // Repair amounts are absolute hit points. The journal does not supply the hull's maximum.
                        ship.repaired_points = (num(ship.repaired_points) ?? 0) + Number(data.HullRepaired);
                        ship.hull_health = null;
                    }
                    break;
                case "Repair": case "RepairAll": {
                    const repaired = new Set((Array.isArray(data.Items) ? data.Items : [ data.Item ]).map(symbol));
                    if (event === "RepairAll" || repaired.has("hull")) {
                        ship.hull_health = 1;
                        ship.repaired_points = 0;
                    }
                    for (const module of this.#modules.rows(fid)) {
                        if (module.ship_id === key && (event === "RepairAll" || repaired.has(symbol(module.item)))) {
                            this.#modules.edit(fid, key, module.slot).health = 1;
                        }
                    }
                    break;
                }
                case "FuelScoop":
                    ship.fuel = num(data.Total);
                    break;
                case "ReservoirReplenished":
                    ship.fuel = num(data.FuelMain);
                    ship.fuel_reserve = num(data.FuelReservoir);
                    break;
                case "RefuelAll":
                    ship.fuel = ship.fuel_capacity ?? null;
                    break;
                case "RefuelPartial":
                    if (typeof ship.fuel === "number") {
                        ship.fuel += num(data.Amount) ?? 0;
                    }
                    break;
                default:
                    this.#cargoChange(fid, key, ship, data);
            }
        });
    }

    /** Returns the last flushed ship for the specified commander. */
    public committed(fid: string, ship: bigint): Readonly<Row> | undefined {
        return this.#ships.committed(fid, ship);
    }

    #sell(fid: string, key: bigint): void {
        this.#ships.remove(fid, key);
        for (const table of [ this.#modules, this.#modifiers, this.#cargo ]) {
            table.clear(fid, row => row.ship_id === key);
        }
    }

    #hangar(fid: string, active: bigint | null, data: Event, here: Row): void {
        const sold = id(data.SellShipID ?? data.SellShipId);
        if (sold != null) {
            this.#sell(fid, sold);
        }
        const stored = id(data.StoreShipID);
        if (stored != null) {
            Object.assign(this.#ships.edit(fid, stored), here, { type: text(data.StoreOldShip), updated_at: data.timestamp });
        }
        if (data.event === "StoredShips") {
            const keep = new Set([ active ]);
            for (const local of [ true, false ]) {
                for (const entry of items(local ? data.ShipsHere : data.ShipsRemote)) {
                    const key = id(entry.ShipID);
                    if (key == null) {
                        continue;
                    }
                    keep.add(key);
                    const row = this.#ships.edit(fid, key);
                    Object.assign(row, { type: text(entry.ShipType), name: text(entry.Name), value: num(entry.Value), hot: Number(entry.Hot === true),
                        transfer_price: num(entry.TransferPrice), transfer_seconds: num(entry.TransferTime),
                        in_transit: Number(entry.InTransit === true), updated_at: data.timestamp });
                    if (!entry.InTransit) {
                        const market = id(local ? data.MarketID : entry.ShipMarketID);
                        const system = text(local ? data.StarSystem : entry.StarSystem);
                        row.station_name = local ? text(data.StationName) : (row.market_id === market ? row.station_name ?? null : null);
                        row.system_address = local ? here.system_address : (row.system_name === system ? row.system_address ?? null : null);
                        row.market_id = market;
                        row.system_name = system;
                        row.arrival_time = null;
                    }
                }
            }
            for (const row of this.#ships.rows(fid)) {
                const key = id(row.id);
                if (key != null && !keep.has(key)) {
                    this.#sell(fid, key);
                }
            }
            return;
        }
        const key = shipId(data);
        if (key == null || data.event === "ShipyardSell" || data.event === "SellShipOnRebuy") {
            return;
        }
        const ship = this.#ships.edit(fid, key);
        Object.assign(ship, here, { type: text(data.ShipType), market_id: id(data.MarketID) ?? here.market_id,
            in_transit: 0, arrival_time: null, updated_at: data.timestamp });
        if (data.event === "ShipyardTransfer") {
            const seconds = num(data.TransferTime);
            ship.transfer_price = num(data.TransferPrice);
            ship.transfer_seconds = seconds;
            ship.in_transit = 1;
            ship.arrival_time = seconds == null ? null : new Date(Date.parse(data.timestamp) + seconds * 1000).toISOString();
        }
    }

    #storage(fid: string, data: Event, here: Row): void {
        if (data.event === "StoredModules" && Array.isArray(data.Items)) {
            this.#stored.clear(fid);
            for (const entry of items(data.Items)) {
                const slot = num(entry.StorageSlot);
                if (slot != null) {
                    this.#stored.put(fid, { slot, item: symbol(entry.Name), market_id: id(entry.MarketID), system_name: text(entry.StarSystem),
                        in_transit: Number(entry.InTransit === true), transfer_cost: num(entry.TransferCost), transfer_seconds: num(entry.TransferTime),
                        buy_price: num(entry.BuyPrice), hot: Number(entry.Hot === true), blueprint: text(entry.EngineerModifications),
                        level: num(entry.Level), quality: num(entry.Quality), experimental: text(entry.ExperimentalEffect) });
                }
            }
        } else if (data.event === "ModuleSellRemote") {
            this.#stored.remove(fid, num(data.StorageSlot));
        } else if (data.event === "FetchRemoteModule" && num(data.StorageSlot) != null) {
            Object.assign(this.#stored.edit(fid, num(data.StorageSlot)), { item: symbol(data.StoredItem), in_transit: 1,
                transfer_cost: num(data.TransferCost), transfer_seconds: num(data.TransferTime), market_id: here.market_id, system_name: here.system_name });
        }
    }

    #loadout(fid: string, key: bigint, ship: Row, data: Event): void {
        const fuel = fields(data.FuelCapacity);
        Object.assign(ship, { hull_value: num(data.HullValue), modules_value: num(data.ModulesValue), rebuy: num(data.Rebuy),
            hull_health: num(data.HullHealth), repaired_points: 0, hot: flag(data.Hot), unladen_mass: num(data.UnladenMass),
            cargo_capacity: num(data.CargoCapacity), fuel_capacity: num(fuel.Main) ?? ship.fuel_capacity ?? null,
            reserve_capacity: num(fuel.Reserve), max_jump_range: num(data.MaxJumpRange) });
        if (Array.isArray(data.Modules)) {
            this.#modules.clear(fid, row => row.ship_id === key);
            this.#modifiers.clear(fid, row => row.ship_id === key);
            for (const module of items(data.Modules)) {
                if (typeof module.Slot === "string") {
                    const row = this.#modules.edit(fid, key, module.Slot);
                    Object.assign(row, { item: symbol(module.Item), enabled: flag(module.On), priority: num(module.Priority),
                        health: num(module.Health), value: num(module.Value), hot: flag(module.Hot),
                        ammo_clip: num(module.AmmoInClip), ammo_hopper: num(module.AmmoInHopper) });
                    this.#engineering(fid, row, fields(module.Engineering));
                }
            }
        }
    }

    #engineering(fid: string, row: Row, data: Fields): void {
        row.experimental = text(data.ExperimentalEffect ?? data.ApplyExperimentalEffect);
        if (data.BlueprintName == null && data.Blueprint == null) {
            return;
        }
        Object.assign(row, { engineer: text(data.Engineer), engineer_id: id(data.EngineerID), blueprint: text(data.BlueprintName ?? data.Blueprint),
            blueprint_id: id(data.BlueprintID), level: num(data.Level), quality: num(data.Quality) });
        for (const mod of items(data.Modifiers)) {
            if (typeof mod.Label === "string") {
                this.#modifiers.put(fid, { ship_id: row.ship_id, slot: row.slot, label: mod.Label, value: num(mod.Value) ?? text(mod.ValueStr ?? mod.Value),
                    original_value: num(mod.OriginalValue), less_is_good: flag(mod.LessIsGood) });
            }
        }
    }

    #moduleChange(fid: string, key: bigint, data: Event): void {
        if (data.event === "MassModuleStore") {
            for (const item of items(data.Items)) {
                this.#moduleChange(fid, key, { event: "ModuleStore", timestamp: data.timestamp, Slot: item.Slot });
            }
            return;
        }
        if (data.event === "ModuleSwap") {
            const a = text(data.FromSlot);
            const b = text(data.ToSlot);
            if (a == null || b == null) {
                return;
            }
            for (const table of [ this.#modules, this.#modifiers ]) {
                const affected = (row: Row): boolean => row.ship_id === key && (row.slot === a || row.slot === b);
                const moved = Array.from(table.rows(fid)).filter(affected);
                table.clear(fid, affected);
                for (const row of moved) {
                    table.put(fid, { ...row, slot: row.slot === a ? b : a });
                }
            }
            return;
        }
        const slot = text(data.Slot);
        if (slot == null) {
            return;
        }
        if (data.event === "EngineerCraft") {
            const row = this.#modules.edit(fid, key, slot);
            row.item = symbol(data.Module);
            if (Array.isArray(data.Modifiers)) {
                this.#modifiers.clear(fid, modifier => modifier.ship_id === key && modifier.slot === slot);
            }
            this.#engineering(fid, row, data);
            return;
        }
        this.#modules.remove(fid, key, slot);
        this.#modifiers.clear(fid, row => row.ship_id === key && row.slot === slot);
        if (data.BuyItem != null || data.RetrievedItem != null) {
            this.#modules.put(fid, { ship_id: key, slot, item: symbol(data.BuyItem ?? data.RetrievedItem), value: num(data.BuyPrice),
                hot: flag(data.Hot), blueprint: text(data.EngineerModifications), level: num(data.Level), quality: num(data.Quality) });
        }
    }

    #cargoChange(fid: string, key: bigint, ship: Row, data: Event): void {
        if (data.event === "Cargo") {
            if (data.Vessel != null && data.Vessel !== "Ship") {
                return;
            }
            ship.cargo_count = num(data.Count);
            if (Array.isArray(data.Inventory) || data.Count === 0) {
                this.#cargo.clear(fid, row => row.ship_id === key);
                for (const item of items(data.Inventory)) {
                    this.#cargo.put(fid, { ship_id: key, commodity: symbol(item.Name), mission_id: id(item.MissionID) ?? 0n,
                        quantity: num(item.Count), stolen: num(item.Stolen) });
                }
            }
            return;
        }
        const move = (item: unknown, delta: number, mission = 0n): void => {
            const commodity = symbol(item);
            if (!commodity || delta === 0) {
                return;
            }
            const cargo = this.#cargo.edit(fid, key, commodity, mission);
            cargo.quantity = (num(cargo.quantity) ?? 0) + delta;
            if (cargo.quantity <= 0) {
                this.#cargo.remove(fid, key, commodity, mission);
            }
            if (typeof ship.cargo_count === "number") {
                ship.cargo_count = Math.max(0, ship.cargo_count + delta);
            }
        };
        switch (data.event) {
            case "CargoTransfer":
                for (const item of items(data.Transfers)) {
                    move(item.Type, (num(item.Count) ?? 0) * (symbol(item.Direction) === "toship" ? 1 : -1));
                }
                break;
            case "ColonisationContribution":
                for (const item of items(data.Contributions)) {
                    move(item.Name, -(num(item.Amount) ?? 0));
                }
                break;
            case "CollectCargo": case "MiningRefined":
                move(data.Type, 1, id(data.MissionID) ?? 0n);
                break;
            default:
                move(data.Type, (num(data.Count) ?? 0) * (data.event === "MarketBuy" || data.event === "BuyDrones" ? 1 : -1));
        }
    }
}

registerJournalConsumerFactory(ShipsConsumer, [ EdnaDatabase, JournalReader, JournalContext, CommanderConsumer, FleetCarrierConsumer ]);
