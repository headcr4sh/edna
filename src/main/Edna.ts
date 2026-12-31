// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import { injector } from "@kayahr/di";

import { type JournalPosition, type JournalProgress, JournalReader } from "./ed-journal/index.ts";
import { EdnaDatabase } from "./EdnaDatabase.ts";
import { JournalConsumers } from "./journal.ts";
import { JournalContext } from "./JournalContext.ts";

// Importing each consumer registers it for startup. No application services run at module load.
import "./galaxy/Galaxy.ts";
import "./CarrierDirectory.ts";
import "./CommanderConsumer.ts";
import "./FleetCarrierConsumer.ts";
import "./ShipsConsumer.ts";

const save = `INSERT INTO journal_read (id,file,offset,line,commander_fid,system_address,system_name,telepresence)
    VALUES (1,?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET file=excluded.file, offset=excluded.offset, line=excluded.line,
    commander_fid=excluded.commander_fid, system_address=excluded.system_address, system_name=excluded.system_name, telepresence=excluded.telepresence`;

/**
 * Options for EDNA's initial journal replay.
 */
export interface ImportOptions {
    /** Replay the journals without clearing existing observations. */
    fromStart?: boolean;

    /** Journal progress after each file, including the last one. */
    onProgress?: (progress: JournalProgress) => void | Promise<void>;
}

/**
 * Coordinates journal processing and transactions across all EDNA services.
 */
export class Edna {
    /** Application database shared by the consumers. */
    public readonly database: EdnaDatabase;

    /** Single journal reader used for both replay and watching. */
    public readonly journal: JournalReader;

    /** Session context persisted alongside the cursor. */
    readonly #context: JournalContext;

    /** Transaction hooks shared by replay and watch mode. */
    readonly #consumers: JournalConsumers;

    /** Most recent published cursor, independent of the UI. */
    #committed: JournalPosition | null = null;

    /** Returns the cursor after replay or a successful live commit. */
    public position(): JournalPosition | null {
        return this.#committed;
    }

    /**
     * Creates the coordinator for an application with registered journal subscribers.
     *
     * @param database  - Open application database.
     * @param journal   - Shared journal reader.
     * @param context   - Active session context.
     * @param consumers - Registered journal consumers.
     */
    public constructor(database: EdnaDatabase, journal: JournalReader, context: JournalContext, consumers: JournalConsumers) {
        this.database = database;
        this.journal = journal;
        this.#context = context;
        this.#consumers = consumers;
    }

    /** A failed transaction invalidates the consumers. Only a fresh application can resume. */
    async #transaction<T>(action: () => Promise<T>): Promise<T> {
        try {
            return await this.database.sql.transaction(action);
        } catch (error) {
            // close() waits for the active watch callback, which must first propagate this error.
            void this.journal.close();
            throw error;
        }
    }

    #publish(position: JournalPosition): void {
        this.#committed = position;
        this.#consumers.publish();
    }

    async #save(position: JournalPosition): Promise<void> {
        await this.#consumers.save();
        const { fid, address, name, telepresence } = this.#context;
        await this.database.sql.run(save, [ position.file, position.offset, position.line, fid, address, name, Number(telepresence) ]);
    }

    /**
     * Reads from the saved cursor, committing all subscribers' writes together every 50 files.
     *
     * @param options - Replay and progress settings.
     * @returns Committed position at the end of replay.
     */
    public async readJournal({ fromStart = false, onProgress }: ImportOptions = {}): Promise<JournalPosition> {
        const db = this.database.sql;
        const result = await this.#transaction(async () => {
            const saved = fromStart ? undefined : await db.get<JournalPosition>("SELECT file,offset,line FROM journal_read WHERE id=1");
            if (saved == null) {
                this.#context.resetForReplay();
                this.#consumers.resetForReplay();
            }
            const end = await this.journal.read({
                position: saved,
                onProgress: async progress => {
                    const { processedFiles, totalFiles, position } = progress;
                    if (processedFiles < totalFiles && processedFiles % 50 === 0) {
                        await this.#save(position);
                        await db.commitAndContinue();
                    }
                    await onProgress?.(progress);
                }
            });
            if (end.file !== "") {
                await this.#save(end);
            }
            return end;
        });
        this.#publish(result);
        return result;
    }

    /**
     * Runs the subscribers and cursor update in one transaction per live event.
     *
     * @returns A stop function that waits for the current transaction.
     *
     * @throws If replay has not completed.
     */
    public watchJournal(): () => Promise<JournalPosition> {
        const position = this.position();
        if (position == null) {
            throw new Error("Read the journal before watching");
        }
        return this.journal.watch({
            position,
            processEvent: async (record, dispatch) => {
                await this.#transaction(async () => {
                    await dispatch();
                    await this.#save(record.position);
                });
                this.#publish(record.position);
            }
        });
    }
}

injector.setClass(Edna, { inject: [ EdnaDatabase, JournalReader, JournalContext, JournalConsumers ] });
