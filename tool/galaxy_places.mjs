// Rebuild the community map snapshots offline. Sources and licences are
// documented under doc/external-services.md. Keep the datasets separate.
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';

const [catalogue, source, output = 'assets/galaxy/places'] = process.argv.slice(2);
if (!source) throw new Error('Usage: node tool/galaxy_places.mjs <galaxy.db> <source directory> [output directory]');

const db = new DatabaseSync(catalogue, { readOnly: true });
const byAddress = db.prepare('SELECT name, x, y, z FROM system WHERE address = ?');
const byName = db.prepare('SELECT CAST(address AS TEXT) AS address FROM system WHERE name = ?');
const categories = new Map([
    ['Nebulae', 'nebulae'],
    ['Green Gas Giants', 'giants'],
    ['Notable Stellar Phenomena', 'phenomena'],
    ['Deep Space Outpost', 'outposts'],
    ['Sights and Scenery', 'sights'],
    ['Stellar Features', 'stellar'],
    ['Planetary Features', 'planetary'],
]);

function read(file) {
    // Capture the original digits before a wide system address loses precision.
    return JSON.parse(readFileSync(source + '/' + file, 'utf8'), (key, value, context) =>
        (key === 'id64' || key === 'systemAddress') && typeof value === 'number' ? context.source : value);
}

function check(address, name, coords, tolerance) {
    const row = byAddress.get(address);
    if (!row || row.name.toLowerCase() !== name.toLowerCase()) throw new Error('Cannot match ' + name);
    if (row.x == null || row.y == null || row.z == null) return null;
    const distance = Math.hypot(row.x - coords[0], row.y - coords[1], row.z - coords[2]);
    if (!(distance < tolerance)) throw new Error('Check coordinates of ' + name);
    return [address, row.name, row.x, row.y, row.z];
}

const layers = { gec: [], ruins: [], structures: [], beacons: [], thargoids: [] };
for (const poi of read('gec.json')) {
    const primary = categories.get(poi.type);
    const secondary = categories.get(poi.type2);
    const category = secondary === 'nebulae' && primary !== 'giants' && primary !== 'phenomena'
        ? secondary : primary ?? secondary;
    if (!category) continue;
    const system = check(poi.id64, poi.galMapSearch, poi.coordinates, 0.15);
    if (system) layers.gec.push([...system, poi.name, poi.id, category]);
    else console.warn('Skipping unpositioned GEC system ' + poi.galMapSearch);
}

const numeric = new Intl.Collator('en', { numeric: true });
for (const [layer, file] of Object.entries({
    ruins: 'allRuins.json', structures: 'allStructures.json', beacons: 'allBeacons.json', thargoids: 'surface_sites.json',
})) {
    const systems = new Map();
    for (const site of read(file)) {
        let address = site.systemAddress;
        let name = site.systemName;
        let position = site.starPos;
        let body = site.bodyName;
        if (layer === 'thargoids') {
            name = site.System;
            const rows = byName.all(name);
            if (rows.length !== 1) throw new Error('No unique system for ' + name);
            address = rows[0].address;
            position = [site.x, site.y, site.z];
            // Canonn capitalises moons too. Preserve the star prefix.
            body = site.Planet.replace(/ [A-Z](?= |$)/g, part => part.toLowerCase());
        }
        // SrvSurvey has a 0.00025 ly typo in Graea Hypue GH-M b11-1.
        const system = check(address, name, position, 0.001) ?? [address, name, ...position];
        if (!systems.has(address)) systems.set(address, { system, bodies: new Map() });
        const { bodies } = systems.get(address);
        bodies.set(body, (bodies.get(body) ?? 0) + 1);
    }
    for (const { system, bodies } of systems.values()) {
        const labels = [...bodies.keys()].sort(numeric.compare).map(body =>
            bodies.get(body) === 1 ? body : body + ' ×' + bodies.get(body));
        layers[layer].push([...system, labels.join(', ')]);
    }
    layers[layer].sort((a, b) => a[1] < b[1] ? -1 : a[1] > b[1] ? 1 : 0);
}
db.close();

mkdirSync(output, { recursive: true });
for (const [key, rows] of Object.entries(layers)) {
    const lines = rows.map(row => JSON.stringify(row));
    writeFileSync(output + '/' + key + '.json', '[\n' + lines.join(',\n') + '\n]\n');
    console.log(key, lines.length);
}
