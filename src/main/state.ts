// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import type { JournalEventName, JournalPosition, JournalReader, JournalSubscription } from "./ed-journal/index.ts";
import type { EdnaDatabase } from "./EdnaDatabase.ts";
import type { JournalConsumer } from "./journal.ts";
import type { Row } from "./sqlite/Database.ts";
import type { SqlValue, Write } from "./sqlite/protocol.ts";

/** Journal fields can differ across game versions. */
export type Fields = Record<string, unknown>;

/** Common fields on all journal records. */
export type Event = Fields & { event: string; timestamp: string };

export function text(value: unknown): string | null {
    return typeof value === "string" && value !== "" ? value : null;
}

export function num(value: unknown): number | null {
    return typeof value === "number" && Number.isFinite(value) ? value : null;
}

export function flag(value: unknown): number | null {
    return value == null ? null : Number(Boolean(value));
}

export function fields(value: unknown): Fields {
    return typeof value === "object" && value != null && !Array.isArray(value) ? value as Fields : {};
}

export function items(value: unknown): Fields[] {
    return Array.isArray(value) ? value as Fields[] : [];
}

export function symbol(value: unknown): string {
    return (text(value) ?? "").toLowerCase().replace(/^\$|_name;$/gu, "");
}

/** Registers tables with their owning journal consumer. */
export type TableFactory = (name: string, ...keys: string[]) => StateTable;

type Projection = (rows: ReadonlyMap<string, Row>, changes: ReadonlySet<string> | null) => void;

/** A small relational working set. Replace only changed commanders' rows at each checkpoint. */
export class StateTable {
    readonly #table: string;
    readonly #keys: string[];
    readonly #groups = new Map<string, Map<string, Row>>();
    /** Last flushed rows for each group. Never mutate them with the working set. */
    readonly #previous = new Map<string, Map<string, Row>>();
    readonly #dirty = new Set<string>();
    readonly #delete: string;

    /** Keys changed for the displayed commander since the last publication. */
    readonly #changes = new Set<string>();
    readonly #projections: Projection[] = [];
    #visible: string | null | undefined;

    public constructor(table: string, keys: string[]) {
        this.#table = table;
        this.#keys = keys;
        this.#delete = `DELETE FROM ${table} WHERE ${[ "fid", ...keys ].map(key => `${key}=?`).join(" AND ")}`;
    }

    public async load(database: EdnaDatabase): Promise<void> {
        this.#visible = undefined;
        this.#groups.clear();
        this.#previous.clear();
        this.#dirty.clear();
        for (const row of await database.sql.all(`SELECT * FROM ${this.#table}`)) {
            const fid = String(row.fid);
            delete row.fid;
            this.put(fid, row);
        }
        for (const [ fid, rows ] of this.#groups) {
            this.#previous.set(fid, new Map(Array.from(rows, ([ key, row ]) => [ key, Object.freeze({ ...row }) ])));
        }
        this.#dirty.clear();
    }

    /** Keep the persisted keys for pruning when replay replaces a collection. */
    public resetForReplay(): void {
        for (const fid of this.#groups.keys()) {
            this.#dirty.add(fid);
        }
        this.#groups.clear();
    }

    /**
     * Iterates over the committed singleton rows at the start of a replay.
     *
     * @yields Each commander ID and its previously committed row.
     */
    public *identities(): Iterable<[string, Readonly<Row>]> {
        for (const [ fid, rows ] of this.#previous) {
            const row = rows.get("");
            if (row != null) {
                yield [ fid, row ];
            }
        }
    }

    /** Reads the last flushed row without exposing mutable working values. */
    public committed(fid: string | null, ...keys: SqlValue[]): Readonly<Row> | undefined {
        return fid == null ? undefined : this.#previous.get(fid)?.get(keys.join("\0"));
    }

    /** Registers an optional in-process client for committed collection changes. */
    public project(project: Projection): void {
        this.#projections.push(project);
    }

    /** Switch collections on commander changes, otherwise apply only the committed changes. */
    public publish(fid: string | null): void {
        const changedOwner = this.#visible !== fid;
        if (this.#projections.length > 0 && (changedOwner || this.#changes.size > 0)) {
            this.#visible = fid;
            const rows = fid == null ? undefined : this.#previous.get(fid);
            for (const project of this.#projections) {
                project(rows ?? new Map(), changedOwner ? null : this.#changes);
            }
            this.#changes.clear();
        }
    }

    public rows(fid: string): Iterable<Row> {
        return this.#groups.get(fid)?.values() ?? [];
    }

    public get(fid: string, ...keys: SqlValue[]): Row | undefined {
        return this.#groups.get(fid)?.get(keys.join("\0"));
    }

    public put(fid: string, row: Row): void {
        let group = this.#groups.get(fid);
        if (group == null) {
            this.#groups.set(fid, group = new Map());
        }
        group.set(this.#keys.map(key => row[key]).join("\0"), row);
        this.#dirty.add(fid);
    }

    public edit(fid: string, ...keys: SqlValue[]): Row {
        let row = this.get(fid, ...keys);
        if (row == null) {
            row = Object.fromEntries(this.#keys.map((key, index) => [ key, keys[index] ]));
            this.put(fid, row);
        }
        this.#dirty.add(fid);
        return row;
    }

    public remove(fid: string, ...keys: SqlValue[]): void {
        if (this.#groups.get(fid)?.delete(keys.join("\0"))) {
            this.#dirty.add(fid);
        }
    }

    public clear(fid: string, matches?: (row: Row) => boolean): void {
        const group = this.#groups.get(fid);
        if (matches == null) {
            this.#groups.delete(fid);
            this.#dirty.add(fid);
        } else if (group != null) {
            for (const [ key, row ] of group) {
                if (matches(row)) {
                    group.delete(key);
                    this.#dirty.add(fid);
                }
            }
        }
    }

    public flush(writes: Write[]): void {
        for (const fid of this.#dirty) {
            const current = this.#groups.get(fid);
            const previous = this.#previous.get(fid) ?? new Map<string, Row>();
            for (const [ key, row ] of previous) {
                if (!current?.has(key)) {
                    writes.push([ this.#delete, [ fid, ...this.#keys.map(column => row[column]) ] ]);
                    previous.delete(key);
                    if (this.#visible === fid) {
                        this.#changes.add(key);
                    }
                }
            }
            for (const [ key, row ] of current ?? []) {
                const before = previous.get(key);
                const columns = Object.keys(row);
                // A fresh snapshot can omit a previously reported optional value.
                if (before != null) {
                    const removed = Object.keys(before).filter(name => !(name in row) && before[name] != null);
                    if (removed.length === 0 && columns.every(name => row[name] === before[name])) {
                        continue;
                    }
                    columns.push(...removed);
                }
                const values = [ fid, ...columns.map(column => row[column] ?? null) ];
                const updates = columns.filter(name => !this.#keys.includes(name)).map(name => `${name}=excluded.${name}`);
                const conflict = updates.length === 0 ? "NOTHING" : `UPDATE SET ${updates.join(",")}`;
                const sql = `INSERT INTO ${this.#table} (fid,${columns.join(",")}) VALUES (${values.map(() => "?").join(",")})
                    ON CONFLICT DO ${conflict}`;
                writes.push([ sql, values ]);
                previous.set(key, Object.freeze({ ...row }));
                if (this.#visible === fid) {
                    this.#changes.add(key);
                }
            }
            this.#previous.set(fid, previous);
        }
        this.#dirty.clear();
    }
}

/** Shared lifecycle of per-commander state tables. */
export abstract class JournalState implements JournalConsumer {
    /** Application database used for the current transaction.
     * @internal
     */
    protected readonly database: EdnaDatabase;
    readonly #tables: StateTable[] = [];
    readonly #subscriptions: JournalSubscription[] = [];

    protected constructor(database: EdnaDatabase) {
        this.database = database;
    }

    /** Creates a table grouped by commander, with additional keys for its rows.
     * @internal
     */
    protected table(name: string, ...keys: string[]): StateTable {
        const table = new StateTable(name, keys);
        this.#tables.push(table);
        return table;
    }

    /** Subscribes to journal events until this consumer is disposed.
     * @internal
     */
    protected listen(reader: JournalReader, events: string[], callback: (data: Event, position: JournalPosition) => void | Promise<void>): void {
        // The game also emits newer events not yet listed by the installed journal package.
        this.#subscriptions.push(reader.subscribe(events as JournalEventName[], record => callback(record.data as unknown as Event, record.position)));
    }

    /** Loads persisted working data before subscribing to journal events.
     * @internal
     */
    protected async load(): Promise<void> {
        for (const table of this.#tables) {
            await table.load(this.database);
        }
    }

    /** @inheritdoc */
    public resetForReplay(): void {
        for (const table of this.#tables) {
            table.resetForReplay();
        }
    }

    /** Clears all working tables for one commander.
     * @internal
     */
    protected clear(fid: string): void {
        for (const table of this.#tables) {
            table.clear(fid);
        }
    }

    /** @inheritdoc */
    public save(): void | Promise<void> {
        const writes: Write[] = [];
        for (const table of this.#tables) {
            table.flush(writes);
        }
        if (writes.length > 0) {
            return this.database.sql.batch(writes);
        }
    }

    /** @inheritdoc */
    public [Symbol.dispose](): void {
        for (const subscription of this.#subscriptions) {
            subscription();
        }
    }
}
