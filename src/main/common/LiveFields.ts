// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import { type Getter, createSignal } from "@kayahr/signal";

/** Builds independent read-only signals for a service from its initial data. */
export class LiveFields<T extends object> {
    readonly #initial: T;
    readonly #updates = new Map<keyof T, (update: Partial<T>) => void>();

    public constructor(initial: T) {
        this.#initial = initial;
    }

    public field<K extends keyof T>(key: K): Getter<T[K]> {
        const [ read, write ] = createSignal(this.#initial[key]);
        this.#updates.set(key, update => {
            const value = update[key];
            if (value !== undefined) {
                write(value);
            }
        });
        return read;
    }

    public update(values: Partial<T>): void {
        for (const key of Object.keys(values)) {
            this.#updates.get(key as keyof T)?.(values);
        }
    }
}
