/*
 * Copyright (C) 2022 Klaus Reimer <k@ailis.de>
 * See LICENSE.md for licensing information.
 */

/**
 * An error locating or parsing a player journal.
 */
export class JournalError extends Error {
    /** @inheritdoc */
    public override name = "JournalError";
}
