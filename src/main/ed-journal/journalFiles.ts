// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import { constants, watch } from "node:fs";
import { access, readdir, stat } from "node:fs/promises";
import { homedir } from "node:os";
import { join } from "node:path";

import { JournalError } from "./JournalError.ts";

/** Companion file names as written by the game, without the .json extension. */
export const companionNames = [
    "Backpack", "Cargo", "FCMaterials", "Market", "ModulesInfo", "NavRoute", "Outfitting", "ShipLocker", "Shipyard", "Status"
] as const;

/**
 * Looks for the journal directory in ED_JOURNAL_DIR, the Windows Saved Games folder and the Steam Proton prefix.
 *
 * @returns The first readable journal directory.
 *
 * @throws JournalError - If no journal directory was found.
 */
export async function findJournalDirectory(): Promise<string> {
    const home = homedir();
    const savedGames = "Saved Games/Frontier Developments/Elite Dangerous";
    const candidates = [
        process.env.ED_JOURNAL_DIR,
        join(home, savedGames),
        join(home, ".local/share/Steam/steamapps/compatdata/359320/pfx/drive_c/users/steamuser", savedGames)
    ];
    for (const path of candidates) {
        if (path == null) {
            continue;
        }
        try {
            await access(path, constants.R_OK);
            if ((await stat(path)).isDirectory()) {
                return path;
            }
        } catch {
            // Try the next location.
        }
    }
    throw new JournalError("Unable to find Elite Dangerous Journal directory");
}

/**
 * A filename with its chronological sort keys.
 */
interface JournalFile {
    /** Original filename including the extension. */
    name: string;

    /** Calendar digits in year-to-second order. */
    timestamp: number;

    /** File number within a session. */
    part: number;
}

const journalName = /^Journal\.(?:(\d{12})|(\d{4}-\d{2}-\d{2}T\d{6}))\.(\d+)\.log$/;

/** Both filename formats occur in 2022. Compare calendar digits without local time zone conversions. */
function journalFile(name: string): JournalFile | null {
    const match = journalName.exec(name);
    if (match == null) {
        return null;
    }
    const timestamp = match[1] == null ? match[2].replace(/[-T]/g, "") : `20${match[1]}`;
    return { name, timestamp: Number(timestamp), part: Number(match[3]) };
}

function compare(a: JournalFile, b: JournalFile): number {
    return a.timestamp - b.timestamp || a.part - b.part || a.name.localeCompare(b.name);
}

/**
 * Lists game journal files, starting at an optional resume point.
 *
 * @param directory - The journal directory.
 * @param start     - The first filename to include.
 * @returns Regular journal filenames in chronological order.
 */
export async function listJournalFiles(directory: string, start = ""): Promise<string[]> {
    const first = journalFile(start);
    const files = [];
    for (const entry of await readdir(directory, { withFileTypes: true })) {
        const file = entry.isFile() ? journalFile(entry.name) : null;
        if (file != null && (first == null || compare(file, first) >= 0)) {
            files.push(file);
        }
    }
    return files.sort(compare).map(file => file.name);
}

/**
 * Subscribes before the first read. Coalesces notifications while the consumer is busy. A periodic directory scan also
 * catches missed notifications. The consumer drains the current file before moving to a newer one.
 *
 * @param directory - Directory to monitor.
 * @param signal    - Stops the watcher and wakes a pending read.
 * @param filename  - Watch a single companion file instead of the journal.
 * @yields The changed filename or null for a directory scan.
 */
export async function* watchChanges(directory: string, signal: AbortSignal, filename?: string): AsyncGenerator<string | null> {
    if (signal.aborted) {
        return;
    }
    // Keep at most one pending change. Different filenames require a directory scan.
    let resume: (() => void) | undefined;
    let failure: Error | undefined;
    let pending: string | null | undefined = null;
    function wake(name: string | null = null): void {
        pending = pending === undefined || pending === name ? name : null;
        resume?.();
    }
    const watcher = watch(directory, { signal }, (event, name) => {
        if (name == null || (filename == null ? journalName.test(name) : filename === name)) {
            wake(event === "rename" ? null : name);
        }
    });
    watcher.on("error", (error: Error) => {
        failure = error;
        wake();
    });
    const timer = filename == null ? setInterval(wake, 2000) : undefined;
    watcher.once("close", () => {
        clearInterval(timer);
        resume?.();
    });
    try {
        while (!signal.aborted) {
            if (pending === undefined) {
                await new Promise<void>(resolve => { resume = resolve; });
                resume = undefined;
            }
            if (failure != null) {
                throw failure;
            }
            if (!signal.aborted) {
                const changed = pending;
                pending = undefined;
                yield changed ?? null;
            }
        }
    } finally {
        watcher.close();
    }
}
