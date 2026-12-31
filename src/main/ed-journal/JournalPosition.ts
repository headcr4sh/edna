/*
 * Copyright (C) 2022 Klaus Reimer <k@ailis.de>
 * See LICENSE.md for licensing information.
 */

/**
 * A position within the journal indicated by file and byte offset. Also keeps track of the line number within the
 * journal file for better error messages.
 */
export interface JournalPosition {
    /** The filename of the journal file without directory. */
    readonly file: string;

    /** Byte offset in the journal file. */
    readonly offset: number;

    /** One-based line number, or zero when starting at the end of a nonempty file without counting lines. */
    readonly line: number;
}

/** Start at the first journal entry or skip all existing bytes. */
export type NamedJournalPosition = "start" | "end";
