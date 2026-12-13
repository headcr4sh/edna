import { writeFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';

const [catalogue, output = 'assets/galaxy/overview/occupied.bin'] = process.argv.slice(2);
if (!catalogue) throw new Error('Usage: node tool/galaxy_overview.mjs <galaxy.db> [output file]');

const cloudCount = 28000;
const starCount = 155000;
const origin = [-49985, -40985, -24105];
const center = [15, -35, 25895];
const volumeWidth = 640;

// Count distinct 80 ly cells per volume using the covering cell index.
const db = new DatabaseSync(catalogue, { readOnly: true });
db.exec('PRAGMA busy_timeout = 5000; BEGIN');
const rows = db.prepare(`
    WITH RECURSIVE ranges(first) AS (
        SELECT MIN(cell) FROM system WHERE cell IS NOT NULL
        UNION ALL
        SELECT (SELECT cell FROM system WHERE cell >= (((first >> 9) + 1) << 9) ORDER BY cell LIMIT 1)
        FROM ranges WHERE first IS NOT NULL
    )
    SELECT first >> 9 AS volume, (
        SELECT COUNT(DISTINCT cell) FROM system WHERE cell BETWEEN first AND (((first >> 9) + 1) << 9) - 1
    ) AS occupied
    FROM ranges WHERE first IS NOT NULL
`).all();
db.close();
if (!rows.length) throw new Error('No positioned systems in the catalogue');

function position(volume, axis, fraction) {
    // Morton octants are stored in X, Z, Y bit order.
    const shift = [0, 2, 1][axis];
    let index = 0;
    for (let bit = 0; bit < 8; bit++) {
        index |= ((volume >> (3 * bit + shift)) & 1) << bit;
    }
    return origin[axis] + (index + fraction) * volumeWidth;
}

let total = 0;
// Use the reference renderer's contrast curve for catalogue coverage.
const weights = rows.map(row => total += row.occupied ** 0.48);
let seed = 0x4ab8d127;
function random() {
    seed ^= seed << 13;
    seed ^= seed >>> 17;
    seed ^= seed << 5;
    return (seed >>> 0) / 2 ** 32;
}

function vertices(count, cloud) {
    const values = new Float32Array(count * 7);
    for (let offset = 0; offset < values.length; offset += 7) {
        const target = random() * total;
        let low = 0;
        let high = weights.length - 1;
        while (low < high) {
            const middle = (low + high) >>> 1;
            if (weights[middle] <= target) low = middle + 1;
            else high = middle;
        }
        const { volume } = rows[low];
        const x = position(volume, 0, random());
        const y = position(volume, 1, random());
        const z = position(volume, 2, random());
        const warmth = Math.exp(-((Math.hypot(x - center[0], z - center[2]) / 17000) ** 2));
        const light = 0.74 + 0.26 * random();
        const [r, g, b, diameter] = cloud
            ? [0.26 + 0.54 * warmth, 0.31 + 0.36 * warmth, 0.45 + 0.13 * warmth, 720 + 2750 * random() ** 2]
            : [0.69 + 0.31 * warmth, 0.78 + 0.14 * warmth, 0.99 - 0.23 * warmth, 0.95 + 1.65 * random() ** 4];
        values.set([x, y, z, r * light, g * light, b * light, diameter], offset);
    }
    return values;
}

const clouds = vertices(cloudCount, true);
const stars = vertices(starCount, false);
writeFileSync(output, Buffer.concat([Buffer.from(clouds.buffer), Buffer.from(stars.buffer)]));
