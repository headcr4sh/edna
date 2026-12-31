// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import type { ID } from "./ed-journal/index.ts";

/** The journal sometimes writes unsigned -1 for an unknown identifier. Zero is a valid ID. */
export function known(value: unknown): value is ID {
    return typeof value === "bigint" ? value >= 0n && value !== 0xffffffffffffffffn
        : typeof value === "number" && Number.isSafeInteger(value) && value >= 0;
}

/** Normalize a numeric journal ID at the application boundary, including the valid ID zero. */
export function id(value: unknown): bigint | null {
    return known(value) ? BigInt(value) : null;
}
