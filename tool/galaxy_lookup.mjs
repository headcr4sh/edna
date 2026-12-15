// The snapshot builders run with Node alone. Use the same public EDTS boxel
// layout as procedural_names.dart and the catalogue's own sector spellings.
export function systemLookup(db) {
    const fields = 'CAST(address AS TEXT) AS address, name, x, y, z';
    const literal = db.prepare(`SELECT ${fields} FROM system WHERE name = ?`);
    const compressed = db.prepare(`SELECT ${fields} FROM system WHERE address = ? AND name IS NULL`);
    // Older catalogues store every name literally.
    const sector = db.prepare("SELECT 1 FROM sqlite_schema WHERE name = 'sector'").get()
        && db.prepare('SELECT id, name FROM sector WHERE name = ?');
    return name => {
        const rows = literal.all(name);
        const match = /^([a-z]+(?: [a-z]+)?) ([a-z])([a-z])-([a-z]) ([a-h])(?:([1-9]\d{0,2})-)?(0|[1-9]\d{0,9})$/i.exec(name);
        const region = match && sector?.get(match[1]);
        if (!region) return rows;
        const letter = i => match[i].toLowerCase().charCodeAt(0) - 97;
        const code = letter(5);
        const index = letter(2) + 26 * letter(3) + 676 * letter(4) + 17576 * (match[6] ?? 0);
        if (index >= 1 << 21) return rows;
        const size = 128 >> code;
        // Pack the serial followed by X, Y, Z and the mass code. Keep all 55 bits.
        let address = BigInt(match[7]);
        for (const [shift, width] of [[0, 14], [7, 13], [14, 14]]) {
            const local = (index >> shift) & 127;
            if (local >= size) return rows;
            const axis = ((region.id >> shift) & 127) * size + local;
            address = (address << BigInt(width - code)) | BigInt(axis);
        }
        address = (address << 3n) | BigInt(code);
        if (address >= 1n << 55n) return rows;
        const row = compressed.get(address);
        if (row) {
            const letters = (match[2] + match[3] + '-' + match[4]).toUpperCase();
            row.name = region.name + ' ' + letters + ' ' + name.split(' ').at(-1).toLowerCase();
            rows.push(row);
        }
        return rows;
    };
}
