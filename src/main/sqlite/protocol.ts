// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

/** Values accepted as positional SQLite parameters. */
export type SqlValue = string | number | bigint | Uint8Array | null;

/** A single parameterized write. */
export type Write = readonly [sql: string, parameters: readonly SqlValue[]];

/** The result of executing a write statement. */
export interface WriteResult {
    /** Number of rows directly affected. */
    readonly changes: number;

    /** SQLite's most recent inserted row ID on this connection. */
    readonly lastInsertRowid: number | bigint;
}

/** Connection settings supplied at worker startup. */
export interface ConnectionOptions {
    /** Absolute path to a shared database file. */
    path: string;

    /** Whether to open a query-only connection. */
    readOnly: boolean;

    /** Optional schema upgrades in version order. */
    migrations?: readonly string[];

    /** Optional SQLite application ID identifying this file format. */
    applicationId?: number;

    /** Integer columns to keep as bigint even for small values. Accepts column and table.column names. */
    bigIntColumns?: readonly string[];
}

/** Requests are executed and acknowledged in order on one connection. */
export type Request =
    | { op: "all" | "get" | "run"; sql: string; args: readonly SqlValue[] }
    | { op: "batch"; sql: string[]; rows: Array<[number, readonly SqlValue[]]> }
    | { op: "control"; sql: string }
    | { op: "close" };

export type Reply = { value: unknown } | { error: Error };
