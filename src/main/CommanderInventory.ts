// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import { id } from "./ids.ts";
import { type Event, type Fields, type TableFactory, fields, items, num, symbol, text } from "./state.ts";

const categories = [ "Raw", "Manufactured", "Encoded" ];
const containers = [ "Items", "Components", "Consumables", "Data" ];

export const inventoryEvents = [
    "Materials", "MaterialCollected", "MaterialDiscarded", "MaterialTrade", "EngineerCraft", "Synthesis", "TechnologyBroker",
    "EngineerContribution", "ScientificResearch", "MissionCompleted", "ShipLocker", "Backpack", "BackpackChange", "TransferMicroResources",
    "SuitLoadout", "SwitchSuitLoadout", "CreateSuitLoadout", "RenameSuitLoadout", "DeleteSuitLoadout", "LoadoutEquipModule",
    "BuyWeapon", "BuySuit", "UpgradeWeapon", "UpgradeSuit", "SellWeapon", "SellSuit"
];

/** Keeps materials, personal inventory, suits and weapons in separate relational collections. */
export class CommanderInventory {
    public readonly materials;
    public readonly inventory;
    public readonly equipment;
    public readonly mods;
    public readonly loadouts;
    public readonly weapons;

    public constructor(table: TableFactory) {
        this.materials = table("commander_material", "category", "name");
        this.inventory = table("commander_inventory", "container", "category", "name", "owner_id", "mission_id");
        this.equipment = table("commander_equipment", "id");
        this.mods = table("equipment_mod", "id", "name");
        this.loadouts = table("suit_loadout", "id");
        this.weapons = table("suit_weapon", "loadout_id", "slot");
    }

    #material(fid: string, item: Fields, sign: number): void {
        const name = symbol(item.Name ?? item.Material);
        const category = categories.find(key => key.toLowerCase() === symbol(item.Category))
            ?? categories.find(key => this.materials.get(fid, key, name) != null);
        if (!name || category == null) {
            return;
        }
        const row = this.materials.edit(fid, category, name);
        row.quantity = Math.max(0, (num(row.quantity) ?? 0) + sign * (num(item.Count ?? item.Quantity) ?? 0));
    }

    public update(fid: string, data: Event): void {
        switch (data.event) {
            case "Materials":
                this.materials.clear(fid);
                for (const category of categories) {
                    for (const item of items(data[category])) {
                        this.materials.put(fid, { category, name: symbol(item.Name), quantity: num(item.Count) });
                    }
                }
                break;
            case "MaterialTrade":
                this.#material(fid, fields(data.Paid), -1);
                this.#material(fid, fields(data.Received), 1);
                break;
            case "MaterialCollected": case "MaterialDiscarded": case "ScientificResearch": case "EngineerContribution":
                this.#material(fid, data, data.event === "MaterialCollected" ? 1 : -1);
                break;
            case "MissionCompleted": case "EngineerCraft": case "Synthesis": case "TechnologyBroker":
                for (const item of items(data.MaterialsReward ?? data.Ingredients ?? data.Materials)) {
                    this.#material(fid, item, data.event === "MissionCompleted" ? 1 : -1);
                }
                break;
            case "ShipLocker": case "Backpack":
                // A notification with no inventory fields references an external companion file.
                for (const category of containers) {
                    if (!Array.isArray(data[category])) {
                        continue;
                    }
                    this.inventory.clear(fid, row => row.container === data.event && row.category === category);
                    for (const item of items(data[category])) {
                        this.inventory.put(fid, { container: data.event, category, name: symbol(item.Name), owner_id: id(item.OwnerID) ?? 0n,
                            mission_id: id(item.MissionID) ?? 0n, quantity: num(item.Count) });
                    }
                }
                break;
            case "BackpackChange": case "TransferMicroResources":
                for (const field of [ "Added", "Removed", "Transfers" ]) {
                    for (const item of items(data[field])) {
                        const category = containers.find(key => key.toLowerCase().replace(/s$/u, "") === symbol(item.Type ?? item.Category));
                        if (category == null) {
                            continue;
                        }
                        const container = field === "Transfers" ? "ShipLocker" : "Backpack";
                        const name = symbol(item.Name);
                        const owner = id(item.OwnerID) ?? 0n;
                        const mission = id(item.MissionID) ?? 0n;
                        const row = this.inventory.edit(fid, container, category, name, owner, mission);
                        row.quantity = num(item.LockerNewCount) ?? (num(row.quantity) ?? 0) + (field === "Removed" ? -1 : 1) * (num(item.Count) ?? 0);
                        if (row.quantity <= 0) {
                            this.inventory.remove(fid, container, category, name, owner, mission);
                        }
                    }
                }
                break;
            default:
                this.#outfit(fid, data);
        }
    }

    #outfit(fid: string, data: Event): void {
        const loadout = id(data.LoadoutID);
        if (loadout != null) {
            if (data.event === "DeleteSuitLoadout") {
                this.loadouts.remove(fid, loadout);
                this.weapons.clear(fid, row => row.loadout_id === loadout);
                return;
            }
            this.loadouts.put(fid, { id: loadout, name: text(data.LoadoutName), suit_id: id(data.SuitID) });
            if (Array.isArray(data.Modules)) {
                this.weapons.clear(fid, row => row.loadout_id === loadout);
                for (const weapon of items(data.Modules)) {
                    this.#weapon(fid, loadout, weapon);
                }
            } else if (data.event === "LoadoutEquipModule") {
                this.#weapon(fid, loadout, data);
            }
        }
        const key = id(data.SuitID ?? data.SuitModuleID);
        if (key == null) {
            return;
        }
        if (data.event === "SellWeapon" || data.event === "SellSuit") {
            this.equipment.remove(fid, key);
            this.mods.clear(fid, row => row.id === key);
            this.weapons.clear(fid, row => row.weapon_id === key);
            return;
        }
        this.#item(fid, key, data, data.SuitID != null);
    }

    #weapon(fid: string, loadout: bigint, weapon: Fields): void {
        const key = id(weapon.SuitModuleID);
        if (key != null && typeof weapon.SlotName === "string") {
            this.weapons.put(fid, { loadout_id: loadout, slot: weapon.SlotName, weapon_id: key });
            this.#item(fid, key, weapon, false);
        }
    }

    #item(fid: string, key: bigint, data: Fields, suit: boolean): void {
        const row = this.equipment.edit(fid, key);
        row.name = text((suit ? data.SuitName : data.ModuleName) ?? data.Name);
        row.type = suit ? "suit" : "weapon";
        const grade = text(row.name)?.match(/class(\d+)$/iu)?.[1];
        row.grade = num(data.Class) ?? (grade == null ? row.grade ?? null : Number(grade));
        const mods = suit ? data.SuitMods : data.WeaponMods;
        if (Array.isArray(mods)) {
            this.mods.clear(fid, mod => mod.id === key);
            for (const name of mods) {
                if (typeof name === "string") {
                    this.mods.put(fid, { id: key, name });
                }
            }
        }
    }
}
