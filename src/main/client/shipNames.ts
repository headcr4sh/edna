// SPDX-FileCopyrightText: 2021-2026 Benjamin P. Jung and Klaus Reimer
// SPDX-License-Identifier: MIT

// EDNA ship names, based on EDCD FDevIDs shipyard.csv (https://github.com/EDCD/FDevIDs).
const names = new Map([
    [ "adder", "Adder" ],
    [ "anaconda", "Anaconda" ],
    [ "anacondamkii", "Anaconda Mk II" ],
    [ "asp", "Asp Explorer" ],
    [ "asp_scout", "Asp Scout" ],
    [ "belugaliner", "Beluga Liner" ],
    [ "cobramkiii", "Cobra Mk III" ],
    [ "cobramkiv", "Cobra Mk IV" ],
    [ "cobramkv", "Cobra Mk V" ],
    [ "corsair", "Corsair" ],
    [ "cutter", "Imperial Cutter" ],
    [ "diamondback", "Diamondback Scout" ],
    [ "diamondbackxl", "Diamondback Explorer" ],
    [ "dolphin", "Dolphin" ],
    [ "eagle", "Eagle" ],
    [ "empire_courier", "Imperial Courier" ],
    [ "empire_eagle", "Imperial Eagle" ],
    [ "empire_trader", "Imperial Clipper" ],
    [ "explorer_nx", "Caspian Explorer" ],
    [ "federation_corvette", "Federal Corvette" ],
    [ "federation_dropship", "Federal Dropship" ],
    [ "federation_dropship_mkii", "Federal Assault Ship" ],
    [ "federation_gunship", "Federal Gunship" ],
    [ "ferdelance", "Fer-de-Lance" ],
    [ "hauler", "Hauler" ],
    [ "independant_trader", "Keelback" ],
    [ "krait_light", "Krait Phantom" ],
    [ "krait_mkii", "Krait Mk II" ],
    [ "lakonminer", "Type-11 Prospector" ],
    [ "mamba", "Mamba" ],
    [ "mediumtransport01", "Lynx Highliner" ],
    [ "mandalay", "Mandalay" ],
    [ "mediumsmuggler01", "Copperhead" ],
    [ "orca", "Orca" ],
    [ "panthermkii", "Panther Clipper Mk II" ],
    [ "python", "Python" ],
    [ "python_nx", "Python Mk II" ],
    [ "sidewinder", "Sidewinder" ],
    [ "smallcombat01_nx", "Kestrel Mk II" ],
    [ "type6", "Type-6 Transporter" ],
    [ "type7", "Type-7 Transporter" ],
    [ "type8", "Type-8 Transporter" ],
    [ "type9", "Type-9 Heavy" ],
    [ "type9_military", "Type-10 Defender" ],
    [ "typex", "Alliance Chieftain" ],
    [ "typex_2", "Alliance Crusader" ],
    [ "typex_3", "Alliance Challenger" ],
    [ "viper", "Viper Mk III" ],
    [ "viper_mkiv", "Viper Mk IV" ],
    [ "vulture", "Vulture" ]
]);

/** Returns a human-readable ship type for a journal symbol. */
export function shipTypeName(type: string | null): string | null {
    return type == null ? null : names.get(type.toLowerCase()) ?? type.replaceAll("_", " ");
}
