/*
 * Copyright (C) 2022 Klaus Reimer <k@ailis.de>
 * See LICENSE.md for licensing information.
 */

// Register handlers for legacy event formats.
import "./events/carrier/CarrierNameChange.ts";
import "./events/carrier/CarrierStats.ts";
import "./events/travel/Docked.ts";
import "./events/station/EngineerCraft.ts";
import "./events/station/EngineerProgress.ts";
import "./events/station/Market.ts";
import "./events/travel/FSDJump.ts";
import "./events/travel/Location.ts";
import "./events/exploration/Scan.ts";
import "./events/startup/Statistics.ts";
import "./events/other/Synthesis.ts";

import { readFile, stat } from "node:fs/promises";
import { join } from "node:path";
import { setTimeout as sleep } from "node:timers/promises";

import type { AnyJournalEvent, JournalEventName } from "./AnyJournalEvent.ts";
import type { Backpack } from "./events/odyssey/Backpack.ts";
import type { ExtendedFCMaterials } from "./events/odyssey/FCMaterials.ts";
import type { ShipLocker } from "./events/odyssey/ShipLocker.ts";
import type { ExtendedModuleInfo } from "./events/other/ModuleInfo.ts";
import type { Status } from "./events/other/Status.ts";
import type { ExtendedMarket } from "./events/station/Market.ts";
import type { ExtendedOutfitting } from "./events/station/Outfitting.ts";
import type { ExtendedShipyard } from "./events/station/Shipyard.ts";
import type { Cargo } from "./events/startup/Cargo.ts";
import type { ExtendedNavRoute } from "./events/travel/NavRoute.ts";
import { JournalError } from "./JournalError.ts";
import { companionNames, findJournalDirectory, listJournalFiles, watchChanges } from "./journalFiles.ts";
import { normalizeEventName, updateJournalEvent } from "./JournalEvent.ts";
import type { JournalPosition, NamedJournalPosition } from "./JournalPosition.ts";
import { type LineFilter, LineReader } from "./util/LineReader.ts";

/**
 * Maps each companion filename without its .json extension to the data written by the game.
 */
export interface CompanionFiles {
    /** Backpack inventory. */
    Backpack: Backpack;

    /** Ship or SRV cargo. */
    Cargo: Cargo;

    /** Fleet carrier material orders. */
    FCMaterials: ExtendedFCMaterials;

    /** Commodity market listings. */
    Market: ExtendedMarket;

    /** Installed modules. The file is ModulesInfo.json and its event is ModuleInfo. */
    ModulesInfo: ExtendedModuleInfo;

    /** Plotted navigation route. */
    NavRoute: ExtendedNavRoute;

    /** Modules for sale. */
    Outfitting: ExtendedOutfitting;

    /** Ship locker inventory. */
    ShipLocker: ShipLocker;

    /** Ships for sale. */
    Shipyard: ExtendedShipyard;

    /** Current game status. */
    Status: Status;
}

function companionFilename(name: keyof CompanionFiles): string {
    if (!companionNames.includes(name)) {
        throw new JournalError(`Unknown companion file: ${name}`);
    }
    return `${name}.json`;
}

/**
 * Options for a journal reader. Construction performs no file I/O.
 */
export interface JournalReaderOptions {
    /** Directory containing the journal files. By default the reader searches the standard locations. */
    directory?: string;

    /** Report and skip a malformed record at its starting position. By default a parse error stops the reader. */
    onParseError?: (error: JournalError, position: JournalPosition) => void;

    /** Reports a fatal error from watch(). Watching stops. Defaults to a Node.js warning. */
    onError?: (error: Error) => void;
}

/**
 * Options for a single journal replay.
 */
export interface JournalReadOptions {
    /** Saved position, "start" (default) or "end" to skip replay entirely. */
    position?: JournalPosition | NamedJournalPosition;

    /** Called after each file during replay. The reader waits for the callback before continuing. */
    onProgress?: JournalHandler<JournalProgress>;
}

/**
 * Options for following journal events.
 */
export interface JournalWatchOptions {
    /** Resume at this position. Defaults to the reader's last position, initially the beginning. */
    position?: JournalPosition | NamedJournalPosition;

    /**
     * Wraps each subscribed event, including records appended before watching started.
     * Await `dispatch()` to run the matching handlers. The cursor advances only after both succeed.
     */
    processEvent?: (record: JournalRecord, dispatch: () => Promise<void>) => void | Promise<void>;
}

/**
 * Progress of the current read, measured from the requested starting position.
 */
export interface JournalProgress {
    /** Next unread position, including records skipped by the filter. */
    readonly position: JournalPosition;

    /** Number of files processed so far. */
    readonly processedFiles: number;

    /** Number of files in the current read. */
    readonly totalFiles: number;

    /** Number of events delivered so far, counting each event once regardless of the number of subscribers. */
    readonly processedEvents: number;
}

/** Call to unsubscribe or use with a `using` declaration. Both operations are idempotent. */
export type JournalSubscription = (() => void) & Disposable;

/**
 * A journal event and its resume position.
 */
export interface JournalRecord<T extends JournalEventName = JournalEventName> {
    /** Parsed event with legacy fields and event names updated. */
    readonly data: { [E in AnyJournalEvent as E["event"]]: E }[T];

    /** First byte after this record. Safe to persist once all handlers have completed. */
    readonly position: JournalPosition;
}

/** An ordered handler. Returning a promise delays all subsequent handlers until it resolves. */
export type JournalHandler<T> = (value: T) => void | Promise<void>;

/** Copy only the three cursor fields so a saved position never shares the reader's mutable cursor. */
function copyPosition(position: JournalPosition): JournalPosition {
    return { file: position.file, offset: position.offset, line: position.line };
}

// Keep synchronous processing free of per-event promises.
function emit<T>(handlers: ReadonlyArray<JournalHandler<T>>, value: T): void | Promise<void> {
    let pending: void | Promise<void> = undefined;
    for (const handler of handlers) {
        pending = pending == null ? handler(value) : pending.then(() => handler(value));
    }
    return pending;
}

/** Keep the extra promise and dispatch closure out of the replay and direct delivery paths. */
async function processWatchedRecord(process: NonNullable<JournalWatchOptions["processEvent"]>,
        handlers: ReadonlyArray<JournalHandler<JournalRecord>>, record: JournalRecord): Promise<void> {
    let delivery: Promise<void> | undefined;
    // Repeated calls share a single delivery, even if the first one is still pending.
    await process(record, () => delivery ??= Promise.resolve().then(() => emit(handlers, record)));
    if (delivery == null) {
        throw new JournalError("processEvent returned without calling dispatch");
    }
    await delivery;
}

/**
 * Converts large journal identifiers to bigint from the original decimal token.
 *
 * @param key     - The JSON property key.
 * @param value   - The parsed JSON property value.
 * @param context - The reviver context containing the raw JSON source string.
 * @returns The already parsed JSON property value if suitable or the raw source converted into a bigint.
 */
function jsonReviver(key: string, value: unknown, context?: { source: string }): unknown {
    if (context != null && typeof value === "number" && (value > Number.MAX_SAFE_INTEGER || value < Number.MIN_SAFE_INTEGER)) {
        const source = context.source;
        if (key.endsWith("ID") || key.endsWith("Id") || key.endsWith("Address") || key === "BoughtAtMarket" || key === "Body") {
            return BigInt(source);
        } else if (/^[-+]?\d+$/.test(source)) {
            throw new JournalError(`Value of property '${key}' looks like a bigint (${source}) but was parsed as an imprecise number (${value})`);
        }
    }
    return value;
}

/**
 * Every unsafe decimal integer has at least sixteen digits. Avoid visiting every property of ordinary records.
 * The expanded pattern lets V8 skip ahead instead of trying a repetition at every digit.
 */
const longInteger = new RegExp("\\d".repeat(16));

function parseJson<T>(text: string): T {
    return (longInteger.test(text) ? JSON.parse(text, jsonReviver) : JSON.parse(text)) as T;
}

// The game normally writes a 20-byte UTC timestamp followed immediately by the event name.
const timestampPrefix = Buffer.from('{ "timestamp":"');
const eventPrefix = Buffer.from('", "event":"');
const timestampEnd = timestampPrefix.length + 20;
const eventStart = timestampEnd + eventPrefix.length;
const quote = 0x22;
const backslash = 0x5c;
const alternateHeader = /^\s*\{\s*(?:"timestamp"\s*:\s*"[^"\\]*"\s*,\s*)?"event"\s*:\s*"(\w+)"/;

function matchesPrefix(buffer: Buffer, start: number, prefix: Buffer): boolean {
    for (let i = 0; i < prefix.length; i++) {
        if (buffer[start + i] !== prefix[i]) {
            return false;
        }
    }
    return true;
}

/** Only reject unambiguous top-level names. Always parse an unterminated tail to check its completeness. */
function eventFilter(events: ReadonlyMap<string, unknown>, acceptsAll: () => boolean): LineFilter {
    return (buffer, start, end) => {
        if (acceptsAll() || buffer[end - 1] !== 10) {
            return true;
        }
        const limit = Math.min(end, start + 96);
        if (end - start <= eventStart || !matchesPrefix(buffer, start, timestampPrefix) || !matchesPrefix(buffer, start + timestampEnd, eventPrefix)) {
            const match = alternateHeader.exec(buffer.toString("latin1", start, limit));
            return match == null || events.has(normalizeEventName(match[1]));
        }
        // A quote or escape could put the apparent event field inside another object.
        for (let i = start + timestampPrefix.length; i < start + timestampEnd; i++) {
            if (buffer[i] === quote || buffer[i] === backslash) {
                return true;
            }
        }
        const nameStart = start + eventStart;
        for (let i = nameStart; i < limit; i++) {
            const byte = buffer[i];
            if (byte === quote) {
                return i === nameStart || events.has(normalizeEventName(buffer.toString("latin1", nameStart, i)));
            }
            if (byte === backslash || byte > 127) {
                return true;
            }
        }
        return true;
    };
}

/** A final, incomplete record stays at the cursor. Only terminated lines can be discarded as malformed JSON. */
function parseEvent(text: string, position: JournalPosition, onParseError?: JournalReaderOptions["onParseError"]): AnyJournalEvent | null | undefined {
    const record = text.trimStart();
    if (record === "") {
        return text.endsWith("\n") ? null : undefined;
    }
    try {
        const event = parseJson<AnyJournalEvent>(record);
        if (typeof event?.event !== "string" || event.event.length === 0) {
            throw new JournalError("Missing or invalid event name");
        }
        updateJournalEvent(event);
        return event;
    } catch (error) {
        if (error instanceof SyntaxError && !text.endsWith("\n")) {
            return undefined;
        }
        const message = error instanceof Error ? error.message : String(error);
        const location = position.line === 0 ? `byte ${position.offset}` : position.line;
        const problem = new JournalError(`Parse error in ${position.file}:${location}: ${message}: ${text.trim()}`);
        if (onParseError == null) {
            throw problem;
        }
        onParseError(problem, copyPosition(position));
        return null;
    }
}

/** Checks a file system error without assuming the type of the thrown value. */
function hasCode(error: unknown, code: string): boolean {
    return error instanceof Error && "code" in error && error.code === code;
}

/**
 * Reads journal events in chronological order and follows changes on request.
 * Subscriptions survive successive reads and watches. Only one journal operation can run at a time.
 */
export class JournalReader implements AsyncDisposable {
    /** Size of the shared read buffer in bytes. */
    static readonly #bufferSize = 512 * 1024;

    /** Reader options, including the journal directory resolved on first use. */
    readonly #options: JournalReaderOptions;

    /** Controller used to stop replay and file watchers when the reader is closed. */
    readonly #controller = new AbortController();

    /** Handlers registered for every journal event. */
    #all: Array<JournalHandler<JournalRecord>> = [];

    /** Handlers for each subscribed event, including general handlers in registration order. */
    readonly #handlers = new Map<string, Array<JournalHandler<JournalRecord>>>();

    /** The current journal position pointing to the next event to read. */
    #position = { file: "", offset: 0, line: 1 };

    /** Starting byte when "end" may have landed inside a record still being written. */
    #endOffset?: number;

    /** The active journal operation, if any. Companion files are independent. */
    #running?: Promise<JournalPosition>;

    /** Check the current subscriptions on each line so changes take effect on the next record. */
    readonly #filter: LineFilter = eventFilter(this.#handlers, () => this.#all.length > 0);

    /**
     * Creates a reader without starting it.
     *
     * @param options - Journal directory, watch mode and error handling.
     */
    public constructor(options: JournalReaderOptions = {}) {
        this.#options = { ...options };
    }

    /** @inheritdoc */
    public async [Symbol.asyncDispose](): Promise<void> {
        await this.close();
    }

    /**
     * Subscribes to every journal event, starting with the next record.
     *
     * @param handler - Handler called in registration order.
     * @returns A callable, disposable subscription.
     *
     * @throws JournalError - If the reader is closed.
     */
    public subscribe(handler: JournalHandler<JournalRecord>): JournalSubscription;

    /**
     * Subscribes to one or more event types. Subscription changes take effect on the next record.
     *
     * @param types   - Current event names to receive, including their legacy equivalents.
     * @param handler - Handler called in registration order.
     * @returns A callable, disposable subscription.
     *
     * @throws JournalError - If the reader is closed.
     */
    public subscribe<T extends JournalEventName>(types: T | readonly T[], handler: JournalHandler<JournalRecord<T>>): JournalSubscription;
    public subscribe(...args: [JournalHandler<JournalRecord>] | [JournalEventName | readonly JournalEventName[], JournalHandler<JournalRecord>]):
            JournalSubscription {
        if (this.#controller.signal.aborted) {
            throw new JournalError("Journal reader is closed");
        }
        const types = args.length === 1 ? null : new Set(typeof args[0] === "string" ? [ args[0] ] : args[0]);
        const handler = args.length === 1 ? args[0] : args[1];
        // Each registration has its own identity, even when the same handler is subscribed twice.
        const listener: JournalHandler<JournalRecord> = record => handler(record);

        // Replace arrays on changes so an event in progress keeps its original handlers.
        if (types == null) {
            this.#all = [ ...this.#all, listener ];
        }
        for (const type of types ?? this.#handlers.keys()) {
            const handlers = this.#handlers.get(type) ?? this.#all;
            this.#handlers.set(type, [ ...handlers, listener ]);
        }

        const unsubscribe = (): void => {
            if (types == null) {
                this.#all = this.#all.filter(item => item !== listener);
            }
            for (const type of types ?? this.#handlers.keys()) {
                const remaining = this.#handlers.get(type)?.filter(item => item !== listener);
                if (remaining == null || remaining.length === this.#all.length) {
                    this.#handlers.delete(type);
                } else {
                    this.#handlers.set(type, remaining);
                }
            }
        };
        return Object.assign(unsubscribe, { [Symbol.dispose]: unsubscribe });
    }

    /**
     * Reads existing journal records once and waits for all handlers and progress callbacks.
     *
     * @param options - Starting position and optional progress callback.
     * @returns The next unread position. No further events are delivered until another read or watch.
     *
     * @throws JournalError - If busy, closed or given an invalid starting position.
     * @throws If reading fails, a handler fails, or the reader is closed during replay.
     */
    public async read({ position = "start", onProgress }: JournalReadOptions = {}): Promise<JournalPosition> {
        this.#start(position);
        this.#running = this.#replay(position, onProgress);
        try {
            return await this.#running;
        } finally {
            this.#running = undefined;
        }
    }

    /**
     * Follows the journal starting at the requested position, including any records already waiting there.
     * Watch errors stop delivery and are reported through {@link JournalReaderOptions.onError}.
     *
     * @param options - Starting position and optional event wrapper.
     * @returns A stop function that waits for the current event and returns the next unread position.
     *
     * @throws JournalError - If busy, closed or given an invalid starting position.
     */
    public watch({ position = this.#position, processEvent }: JournalWatchOptions = {}): () => Promise<JournalPosition> {
        this.#start(position);
        const controller = new AbortController();
        const signal = AbortSignal.any([ this.#controller.signal, controller.signal ]);
        const task = this.#follow(position, processEvent, signal).catch((error: unknown) => {
            const report = this.#options.onError ?? process.emitWarning;
            report(error instanceof Error ? error : new Error(String(error)));
            return copyPosition(this.#position);
        }).finally(() => {
            this.#running = undefined;
        });
        this.#running = task;
        return () => {
            controller.abort();
            return task;
        };
    }

    /**
     * Permanently closes the reader and all companion watchers, waiting for any pending handlers.
     *
     * @returns The next unread position. Failed event handlers leave the cursor before the failed event.
     */
    public async close(): Promise<JournalPosition> {
        this.#controller.abort();
        // A failing read reports its error to the caller of read().
        await this.#running?.catch(() => undefined);
        return copyPosition(this.#position);
    }

    #start(position: JournalPosition | NamedJournalPosition): void {
        if (this.#controller.signal.aborted) {
            throw new JournalError("Journal reader is closed");
        }
        if (this.#running != null) {
            throw new JournalError("Journal reader is busy");
        }
        if (typeof position === "string" && position !== "start" && position !== "end") {
            throw new JournalError(`Invalid journal position: ${position}`);
        }
        this.#position = typeof position === "string" ? { file: "", offset: 0, line: 1 } : copyPosition(position);
        this.#endOffset = this.#position.line === 0 ? this.#position.offset : undefined;
    }

    /**
     * Resolves the journal directory on first use.
     *
     * @returns The configured or automatically located directory.
     */
    async #getDirectory(): Promise<string> {
        return this.#options.directory ??= await findJournalDirectory();
    }

    /** Locate the last byte without reading any journal contents or counting lines. */
    async #seekEnd(directory: string, files: string[]): Promise<void> {
        const file = files.at(-1);
        if (file != null) {
            const { size } = await stat(join(directory, file));
            this.#position = { file, offset: size, line: size === 0 ? 1 : 0 };
            this.#endOffset = size;
        }
    }

    async #replay(position: JournalPosition | NamedJournalPosition, onProgress: JournalReadOptions["onProgress"]): Promise<JournalPosition> {
        const directory = await this.#getDirectory();
        const signal = this.#controller.signal;
        const files = await listJournalFiles(directory, this.#position.file);
        signal.throwIfAborted();
        if (position === "end") {
            await this.#seekEnd(directory, files);
        } else {
            const buffer = Buffer.allocUnsafe(JournalReader.#bufferSize);
            let processedEvents = 0;
            for (const [ index, file ] of files.entries()) {
                processedEvents += await this.#readRange(directory, file, buffer);
                signal.throwIfAborted();
                await onProgress?.({
                    position: copyPosition(this.#position),
                    processedFiles: index + 1,
                    totalFiles: files.length,
                    processedEvents
                });
                signal.throwIfAborted();
            }
        }
        return copyPosition(this.#position);
    }

    async #follow(position: JournalPosition | NamedJournalPosition, processEvent: JournalWatchOptions["processEvent"],
            signal: AbortSignal): Promise<JournalPosition> {
        const directory = await this.#getDirectory();
        const buffer = Buffer.allocUnsafe(JournalReader.#bufferSize);
        const watch = { signal, processEvent };
        // watchChanges subscribes before the first directory scan, which also catches records written between read and watch.
        for await (const changed of watchChanges(directory, signal)) {
            const files = changed === this.#position.file ? [ changed ] : await listJournalFiles(directory, this.#position.file);
            if (position === "end") {
                await this.#seekEnd(directory, files);
                position = this.#position;
                continue;
            }
            for (const file of files) {
                if (signal.aborted) {
                    break;
                }
                await this.#readRange(directory, file, buffer, watch);
            }
        }
        return copyPosition(this.#position);
    }

    async #readRange(directory: string, file: string, buffer: Buffer,
            watch?: { signal: AbortSignal; processEvent?: JournalWatchOptions["processEvent"] }): Promise<number> {
        const signal = watch?.signal ?? this.#controller.signal;
        const processEvent = watch?.processEvent;
        const cursor = this.#position.file === file ? this.#position : { file, offset: 0, line: 1 };
        let delivered = 0;
        let handle: LineReader;
        try {
            handle = await LineReader.create(join(directory, file), buffer, cursor);
        } catch (error) {
            if (watch != null && hasCode(error, "ENOENT")) {
                return 0;
            }
            throw error;
        }
        await using reader = handle;
        this.#position = cursor;
        await reader.readLines((text, offset, line) => {
            // If we joined mid-record, discard only its suffix once the line is complete.
            if (cursor.line === 0 && cursor.offset === this.#endOffset && !text.trimStart().startsWith("{")) {
                return text.endsWith("\n") ? undefined : false;
            }
            const data = parseEvent(text, cursor, this.#options.onParseError);
            if (data === undefined) {
                return false;
            }
            if (data == null) {
                return;
            }
            const handlers = this.#handlers.get(data.event) ?? this.#all;
            if (handlers.length === 0) {
                return;
            }
            delivered++;
            const record = { data, position: { file, offset, line } };
            return processEvent == null ? emit(handlers, record) : processWatchedRecord(processEvent, handlers, record);
        }, this.#filter, signal);
        return delivered;
    }

    /**
     * Reads the current contents of a companion file independently of journal replay.
     *
     * @param name - File name without the .json extension, e.g. "Status".
     * @returns The corresponding {@link CompanionFiles} entry, or null if the file is missing or inaccessible.
     *
     * @throws JournalError - If the file name is unknown or the journal directory cannot be found.
     */
    public async readFile<K extends keyof CompanionFiles>(name: K): Promise<CompanionFiles[K] | null> {
        const filename = companionFilename(name);
        const path = join(await this.#getDirectory(), filename);
        for (let attempt = 0; !this.#controller.signal.aborted; attempt++) {
            try {
                return parseJson<CompanionFiles[K]>((await readFile(path, "utf8")).trim());
            } catch (error) {
                if (hasCode(error, "ENOENT") || hasCode(error, "EACCES")) {
                    return null;
                }
                if (!(error instanceof SyntaxError) || attempt >= 40) {
                    throw error;
                }
                // Companion files are overwritten in place. Allow a short time for the writer to finish.
                await sleep(25);
            }
        }
        return null;
    }

    /**
     * Watches a companion file independently of journal replay. Calling {@link close} stops the watcher.
     *
     * @param name - File name without the .json extension, e.g. "Cargo".
     * @yields The current contents if available, followed by updates.
     *
     * @throws JournalError - If the file name is unknown or the journal directory cannot be found.
     */
    public async *watchFile<K extends keyof CompanionFiles>(name: K): AsyncGenerator<CompanionFiles[K]> {
        const filename = companionFilename(name);
        for await (const _ of watchChanges(await this.#getDirectory(), this.#controller.signal, filename)) {
            const content = await this.readFile(name);
            if (content != null) {
                yield content;
            }
        }
    }
}
