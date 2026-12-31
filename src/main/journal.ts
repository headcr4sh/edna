// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import { type Class, type Constructor, InjectionToken, type Qualifiers, injector } from "@kayahr/di";

import { JournalReader, type JournalReaderOptions } from "./ed-journal/index.ts";

/** Optional configuration supplied by the host before resolving the shared reader. */
export const journalOptions = new InjectionToken<JournalReaderOptions>("Journal options");

injector.setFactory(JournalReader, () => new JournalReader(injector.has(journalOptions) ? injector.getSync(journalOptions) : undefined));

/** Consumer modules register their classes here. Startup resolves them before reading any events. */
const consumers: Array<Class<JournalConsumer>> = [];

/**
 * Registers a synchronous consumer as a singleton and includes it in journal startup.
 *
 * @param type   - Consumer class.
 * @param inject - Constructor dependencies.
 */
export function registerJournalConsumer<T extends JournalConsumer, P extends unknown[]>(type: Constructor<T, P>, inject: Qualifiers<P>): void {
    injector.setClass(type, { inject });
    consumers.push(type);
}

/**
 * Registers a stateful consumer through its asynchronous factory.
 *
 * @param type   - Class whose static create method loads the initial state and subscribes to the journal.
 * @param inject - Dependencies for the factory.
 */
export function registerJournalConsumerFactory<T extends JournalConsumer, P extends unknown[]>(
        type: Class<T> & { create: (...args: P) => Promise<T> }, inject: Qualifiers<P>): void {
    injector.setFactory(type, type.create, { inject });
    consumers.push(type);
}

/** Consumer state participates in the same transaction as the journal position. */
export interface JournalConsumer extends Disposable {
    /** Clears derived state before a full replay. */
    resetForReplay?(): void;

    /** Flushes changes before a replay checkpoint or live commit. */
    save?(): void | Promise<void>;

    /** Exposes committed state once after replay and after each live transaction. */
    publish?(): void;
}

/** Runs persistence hooks without exposing individual consumers to the bootstrap. */
export class JournalConsumers {
    /** Subscribers in module registration order. */
    readonly #consumers: readonly JournalConsumer[];

    /**
     * Groups initialized journal consumers.
     *
     * @param instances - Consumers sharing this journal reader.
     */
    public constructor(instances: readonly JournalConsumer[]) {
        this.#consumers = instances;
    }

    /** Resets working state when replay starts without a saved cursor. */
    public resetForReplay(): void {
        for (const consumer of this.#consumers) {
            consumer.resetForReplay?.();
        }
    }

    /** Publishes all committed changes together. */
    public publish(): void {
        for (const consumer of this.#consumers) {
            consumer.publish?.();
        }
    }

    /** Flushes pending changes in subscription order. */
    public async save(): Promise<void> {
        for (const consumer of this.#consumers) {
            if (consumer.save != null) {
                await consumer.save();
            }
        }
    }
}

injector.setFactory(JournalConsumers, async () => {
    const instances: JournalConsumer[] = [];
    for (const consumer of consumers) {
        instances.push(await injector.getAsync(consumer));
    }
    return new JournalConsumers(instances);
});
