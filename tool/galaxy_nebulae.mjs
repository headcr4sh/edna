// Rebuild the reference stars from EDAstro's GEC/GMP combined snapshot.
// Colours, models and default sizes are illustrative. No source artwork is used.
import { readFileSync, writeFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';

const [catalogue, combined, output = 'assets/galaxy'] = process.argv.slice(2);
if (!combined) throw new Error('Usage: node tool/galaxy_nebulae.mjs <galaxy.db> <combined.json> [galaxy asset directory]');
const read = file => JSON.parse(readFileSync(file, 'utf8'));
const gec = read(output + '/places/gec.json');
const seen = new Set(gec.map(row => row[0]));
const db = new DatabaseSync(catalogue, { readOnly: true });
const lookup = db.prepare('SELECT CAST(address AS TEXT) AS address, name, x, y, z FROM system WHERE name = ?');

// Named landmarks get their own artwork. Use station entries for the two
// separate Heart/Soul references, the Orion tourist centre and Maia.
const landmarks = new Map([
    [134, "Barnard's Loop"], [137, 'California Nebula'], [139, 'Coalsack Nebula'],
    [88, 'Crab Nebula'], [143, 'Eagle Nebula'], [145, 'Eta Carina Nebula'],
    [429, 'Flame Nebula'], [1044, 'Heart Nebula'], [426, 'Horsehead Nebula'],
    [151, 'Jellyfish Nebula'], [153, 'Lagoon Nebula'], [434, 'North America Nebula'],
    [174, 'Omega Nebula'], [1025, 'Orion Nebula'], [1430, 'Pleiades Nebula'],
    [179, 'Rosette Nebula'], [1043, 'Soul Nebula'],
]);
// Same object at a different reference system. Keep GEC, individual landmark
// anchors for Heart/Soul and Orion, and GMP 1925 for Black Medusa.
const aliases = new Set([20, 36, 78, 148, 234, 376, 427, 491, 604, 609, 649, 818, 875, 1261, 1600, 1615, 1618, 2290]);
// Hand-tuned render profiles, keyed within each source's ID namespace.
// Values are model, two emission colours, illustrative span in ly (null
// selects the type default) and optional roll in radians. See doc/edastro.md.
const gecStyles = new Map([
    [42, ["veil", "#8e233a", "#e75957", 24]],
    [66, ["planetary", "#2866ce", "#6fceff", null]],
    [97, ["remnant", "#9d477b", "#97bcff", null]],
    [103, ["emission", "#bd4265", "#ffae91", null]],
    [119, ["emission", "#8144a6", "#fc9097", null]],
    [120, ["emission", "#b95371", "#9bd5ff", null]],
    [121, ["dark", "#201a27", "#795444", 30]],
    [122, ["emission", "#bd4f5c", "#efbd75", 124]],
    [157, ["veil", "#655590", "#eb95b5", null]],
    [158, ["dark", "#1f1b1d", "#765347", null]],
    [159, ["dark", "#161824", "#655572", null]],
    [160, ["veil", "#574a79", "#8da8dd", null]],
    [171, ["dark", "#261621", "#9c445d", 76]],
    [172, ["planetary", "#3869dc", "#ffdb95", null]],
    [173, ["emission", "#97435d", "#f79a76", null]],
    [179, ["planetary", "#436cc3", "#9dddf8", null]],
    [185, ["bipolar", "#3950c8", "#72caff", null]],
    [188, ["dark", "#241a27", "#8d526d", null]],
    [190, ["veil", "#872e46", "#d06b69", null]],
    [205, ["veil", "#b9244a", "#ff9fbb", 10]],
    [206, ["bipolar", "#347ad8", "#ff9948", 100]],
    [208, ["bipolar", "#355ed8", "#6be3ff", null]],
    [245, ["bipolar", "#2869ed", "#61ffa2", null]],
    [252, ["emission", "#c63b67", "#86bafa", null]],
    [270, ["planetary", "#4d7193", "#80d9c4", null]],
    [271, ["emission", "#3da8af", "#ffad55", null]],
    [288, ["emission", "#c03646", "#ff9e74", null]],
    [292, ["emission", "#912535", "#f996af", 100]],
    [319, ["dark", "#31284f", "#657fea", 100]],
    [323, ["bipolar", "#c25653", "#87e5db", null]],
    [373, ["planetary", "#2075ba", "#50ffcc", null]],
    [403, ["planetary", "#7736c2", "#db90ff", null]],
    [414, ["remnant", "#b02134", "#ff7444", null]],
    [416, ["emission", "#864685", "#ffa077", null]],
    [431, ["ring", "#24cf9a", "#95e7ff", null]],
    [433, ["reflection", "#4062a9", "#a9cdff", 40]],
    [476, ["planetary", "#cc5855", "#65dbff", null]],
    [493, ["ring", "#8749b2", "#f8b667", null]],
    [497, ["remnant", "#bd3049", "#ff8b67", null]],
    [532, ["emission", "#a71e46", "#ff777a", 120]],
    [572, ["planetary", "#226b9b", "#73edad", null]],
    [627, ["planetary", "#485ead", "#abe4ff", null]],
    [641, ["planetary", "#345ab3", "#53dacf", null]],
    [643, ["planetary", "#343cc1", "#83b4ff", null]],
    [668, ["emission", "#ac3e42", "#ffc175", null]],
    [676, ["planetary", "#6548b2", "#9fdbfc", null]],
    [695, ["bipolar", "#ce4f8d", "#67d6f5", null]],
    [751, ["bipolar", "#4368b9", "#b7f4ff", null]],
    [772, ["reflection", "#844cc4", "#e58be9", null]]
]);
const gmpStyles = new Map([
    [88, ["remnant", "#256fc7", "#a6fff1", 14, 0.71]],
    [134, ["loop", "#d41c34", "#fe5d4b", 324, 0]],
    [137, ["california", "#e43960", "#ff9760", 110, 0.18]],
    [139, ["dark", "#191623", "#5d4950", 62, 0.52]],
    [143, ["pillars", "#594295", "#ff9876", 64, 0]],
    [145, ["emission", "#e94954", "#ffc080", 228, 0.52]],
    [151, ["remnant", "#df4f59", "#ffbc8f", 70, 0.23]],
    [153, ["emission", "#198978", "#ff9447", 104, -0.33]],
    [174, ["veil", "#425ed7", "#fc406e", 18, -0.24]],
    [179, ["rosette", "#db4256", "#ff9d87", 100, -1.3]],
    [426, ["horsehead", "#942147", "#fc6593", 32, 0]],
    [429, ["flame", "#f36128", "#ffbd65", 14, 0]],
    [434, ["flame", "#d84165", "#ff9063", 96, 1.3]],
    [1025, ["orion", "#d1338f", "#88e5ff", 40, 0]],
    [1043, ["veil", "#f45075", "#ffc29b", 142, 0.74]],
    [1044, ["rosette", "#e62e53", "#ff9581", 176, 0.81]],
    [1430, ["reflection", "#345ec8", "#bbddff", 32, 0.04]]
]);

const entities = { amp: '&', rsquo: '’', lsquo: '‘', eacute: 'é', Agrave: 'À', '#39': "'" };
function title(poi) {
    if (poi.id === 6) return 'Dimidium Iter Nebula';
    if (poi.id === 197) return 'Sadr Nebula (IC 1318)';
    if (poi.id === 271) return 'Blink of an Eye Remnant';
    if (poi.id === 505) return 'Cone Nebula & Star Cluster';
    if (poi.id === 1626) return 'Insa’s Kiss';
    return poi.name.replace(/ and Geysers$/, '').replace(/&([#\w]+);/g, (entity, name) => {
        if (!Object.hasOwn(entities, name)) throw new Error('Unknown entity ' + entity);
        return entities[name];
    }).trim();
}

// Longest dimension or diameter stated in the GMP description, in ly.
// Leave other extents to the renderer. Avoid distances to Sol or nearby stars.
const spans = new Map([
    [47, 110], [380, 20], [438, 35], [464, 0.8], [634, 30], [635, 115],
    [644, 5], [645, 42], [646, 150], [652, 125], [702, 200], [743, 30],
    [754, 15], [760, 1], [819, 150], [871, 6], [937, 40], [1061, 1],
    [1194, 0.1], [1220, 0.1], [1749, 100], [1782, 75],
]);
// These three are described as small, including Running Man next to Orion.
const smallClouds = new Map([[480, 12], [1208, 18], [1734, 18]]);
const colours = {
    red: '#ed445c', crimson: '#b82141', ruby: '#cd1944', rust: '#b75539',
    pink: '#fb76bd', rose: '#ef5081', magenta: '#ed4aaf', purple: '#af68f1',
    violet: '#8760e6', lavender: '#b993f0', indigo: '#6455d8', blue: '#549af6',
    azure: '#56baff', cyan: '#66e2f5', teal: '#4bc7c5', turquoise: '#51e1ca',
    aquamarine: '#63ecd1', emerald: '#38cc96', green: '#70df98', jade: '#4bd5a7',
    orange: '#f8874e', yellow: '#f2cc71', golden: '#f7be6f', brown: '#985e4d', tan: '#cd9667',
};

function profile(poi, name) {
    const notes = poi.descriptionHtml.replace(/<[^>]+>/g, ' ').replace(/\s+/g, ' ').slice(0, 750);
    const text = (name + ' ' + notes).toLowerCase();
    let model = 'emission';
    if (poi.type === 'planetaryNebula') {
        model = 'planetary';
        if (/ring[- ](?:shaped|nebula)|helix|smoke ring|torus/.test(text)) model = 'ring';
        else if (/bipolar|hourglass|butterfly|dumbbell|bow[- ]tie|two lobes/.test(text)) model = 'bipolar';
        else if (/remnant|ejecta/.test(text)) model = 'remnant';
    } else if (/reflection nebula/.test(text)) model = 'reflection';
    else if (/(dark|black) (nebula|region)|absorption nebula|black dust|absorbs light/.test(text)) model = 'dark';
    else if (/veil|filament|wisps|wisp[y ]/.test(text)) model = 'veil';
    else if (/pillars|towering|cone nebula/.test(text)) model = 'pillars';
    else if (/\b(flame|flaming|fire|bonfire|inferno|ember)\b/.test(text)) model = 'flame';
    else if (/\b(flower|rose|hollow|cavity|bubble nebula)\b/.test(text)) model = 'rosette';

    const tones = text.replace(/\b\w+ (?:dwarfs?|giants?|supergiants?|stars?|planets?|moons?|holes?)\b/g, '');
    const words = tones.replace(/(redd?|blu|yellow|pink|purpl|green)ish/g, (_, shade) =>
        ({ redd: 'red', blu: 'blue', purpl: 'purple' }[shade] ?? shade)).match(/[a-z]+/g) ?? [];
    const palette = [...new Set(words.filter(word => Object.hasOwn(colours, word)).map(word => colours[word]))];
    const defaults = model === 'dark' ? ['#543446', '#917364']
        : model === 'reflection' ? ['#5797e9', '#accfea']
        : model === 'flame' ? ['#dc3840', '#fc9a46']
        : poi.type === 'planetaryNebula' ? ['#549af6', '#62dbc7'] : ['#d53a63', '#9561cc'];
    if (!palette.length) palette.push(...defaults);
    // Where only one hue is documented, use a highlight in that hue.
    if (palette.length === 1) {
        const highlight = palette[0].replace(/[a-f0-9]{2}/g, pair => Math.round(89 + 0.65 * parseInt(pair, 16)).toString(16));
        palette.push(highlight);
    }
    return [model, palette[0], palette[1], spans.get(poi.id) ?? smallClouds.get(poi.id) ?? null];
}

const systems = [], profiles = new Map();
for (const [address, , , , , name, id, type] of gec) {
    if (type !== 'nebulae') continue;
    if (!gecStyles.has(id)) throw new Error('Review new nebula ' + name);
    profiles.set(address, gecStyles.get(id));
}
for (const poi of read(combined)) {
    if (poi.source !== 'GMP' || aliases.has(poi.id)) continue;
    const landmark = landmarks.get(poi.id);
    if (!landmark && poi.type !== 'nebula' && poi.type !== 'planetaryNebula') continue;
    const rows = lookup.all(poi.galMapSearch);
    if (rows.length !== 1) continue;
    const { address, name, x, y, z } = rows[0];
    if (seen.has(address) || x == null || y == null || z == null) continue;
    const [gx, gy, gz] = poi.coordinates;
    if (!(Math.hypot(x - gx, y - gy, z - gz) < 0.1)) continue;
    seen.add(address);
    const label = landmark ?? title(poi);
    systems.push([address, name, x, y, z, label, poi.id]);
    profiles.set(address, gmpStyles.get(poi.id) ?? profile(poi, label));
}
db.close();

const entries = [...profiles].map(([key, value]) => JSON.stringify(key) + ':' + JSON.stringify(value));
writeFileSync(output + '/places/gmp.json', '[\n' + systems.map(row => JSON.stringify(row)).join(',\n') + '\n]\n');
writeFileSync(output + '/nebulae/profiles.json', '{\n' + entries.join(',\n') + '\n}\n');
console.log(systems.length, 'GMP locations,', profiles.size, 'nebulae');
