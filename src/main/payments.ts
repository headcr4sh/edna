// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import { type Event, items, num, symbol, text } from "./state.ts";

const expenses: Record<string, string> = {
    MarketBuy: "TotalCost", BuyDrones: "TotalCost", BuyAmmo: "Cost", RefuelAll: "Cost", RefuelPartial: "Cost", Repair: "Cost",
    RepairAll: "Cost", RestockVehicle: "Cost", BuyExplorationData: "Cost", BuyTradeData: "Cost", Resurrect: "Cost",
    PowerplayFastTrack: "Cost", CrewHire: "Cost", ModuleRetrieve: "Cost", ModuleStore: "Cost", UpgradeSuit: "Cost",
    UpgradeWeapon: "Cost", BookTaxi: "Cost", BookDropship: "Cost", FetchRemoteModule: "TransferCost", ShipyardTransfer: "TransferPrice",
    PayFines: "Amount", PayBounties: "Amount", PayLegacyFines: "Amount", NpcCrewPaidWage: "Amount", CarrierBuy: "Price",
    BuySuit: "Price", BuyWeapon: "Price", ModuleBuy: "BuyPrice", ModuleBuyAndStore: "BuyPrice", ShipyardBuy: "ShipPrice",
    MissionCompleted: "Donated", CarrierBankTransfer: "Deposit"
};

const income: Record<string, string> = {
    MarketSell: "TotalSale", SellDrones: "TotalSale", SellSuit: "Price", SellWeapon: "Price", SellMicroResources: "Price",
    ModuleSell: "SellPrice", ModuleSellRemote: "SellPrice", ModuleBuy: "SellPrice", ShipyardBuy: "SellPrice",
    ShipyardSell: "ShipPrice", ShipyardSwap: "SellPrice", SellShipOnRebuy: "ShipPrice", RedeemVoucher: "Amount",
    PowerplaySalary: "Amount", MissionCompleted: "Reward", CommunityGoalReward: "Reward", SearchAndRescue: "Reward",
    SellExplorationData: "TotalEarnings", MultiSellExplorationData: "TotalEarnings", CancelTaxi: "Refund", CancelDropship: "Refund",
    CarrierBankTransfer: "Withdraw"
};

export const paymentEvents = [ ...new Set([ ...Object.keys(expenses), ...Object.keys(income),
    "SellOrganicData", "BuyMicroResources", "ColonisationContribution" ]) ];

interface Payment {
    amount: number;
    activity: string;
    description: string | null;
    quantity: number | null;
}

function category(event: string, type: unknown): string {
    if (event === "RedeemVoucher") {
        return type === "bounty" || type === "CombatBond" ? "combat" : "voucher";
    }
    if (event.startsWith("Market") || event === "BuyTradeData") {
        return "trade";
    }
    if (event.includes("Exploration")) {
        return "exploration";
    }
    if (event.includes("Shipyard") || event === "SellShipOnRebuy") {
        return "shipyard";
    }
    if (event.includes("Module")) {
        return "outfitting";
    }
    if (event.includes("Crew")) {
        return "crew";
    }
    if (event.startsWith("Pay")) {
        return "fines";
    }
    if (event.startsWith("Powerplay")) {
        return "powerplay";
    }
    if (event.startsWith("Carrier")) {
        return "carrier";
    }
    if (/Suit|Weapon|MicroResources/u.test(event)) {
        return "equipment";
    }
    if (/Taxi|Dropship/u.test(event)) {
        return "transport";
    }
    if (event === "MissionCompleted" || event === "CommunityGoalReward" || event === "SearchAndRescue") {
        return "missions";
    }
    return "maintenance";
}

/** Split exchanges into their individual debits and credits. Unredeemed vouchers are not cash. */
export function payments(data: Event, price: (commodity: string) => number | null): Payment[] {
    const event = data.event;
    const entries: Payment[] = [];
    function add(amount: number, activity: string, description: unknown, quantity?: unknown): void {
        if (amount !== 0) {
            entries.push({ amount, activity, description: text(description), quantity: num(quantity) });
        }
    }
    if (event === "ColonisationContribution") {
        for (const item of items(data.Contributions)) {
            const commodity = symbol(item.Name);
            add((price(commodity) ?? 0) * (num(item.Amount) ?? 0), "colonisation", commodity, item.Amount);
        }
    } else if (event === "SellOrganicData") {
        for (const item of items(data.BioData)) {
            add((num(item.Value) ?? 0) + (num(item.Bonus) ?? 0), "exobiology", item.Species ?? item.Genus);
        }
    } else {
        const activity = category(event, data.Type);
        const description = data.LocalisedName ?? data.Name ?? data.Type ?? data.NpcCrewName ?? data.Faction ?? data.DestinationSystem ?? data.ShipType;
        const cost = num(data[expenses[event]]) ?? (event === "BuyMicroResources" ? num(data.TotalCost ?? data.Price) : null);
        const sale = num(data[income[event]]);
        add(-(cost ?? 0), activity, data.BuyItem ?? description, data.Count);
        add(sale ?? 0, activity, data.SellItem ?? data.SellOldShip ?? description, data.Count);
    }
    return entries;
}
