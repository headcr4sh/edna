// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import { injector } from "@kayahr/di";

import { JournalReader, type JournalSubscription } from "./ed-journal/index.ts";
import { EdnaDatabase } from "./EdnaDatabase.ts";
import { id } from "./ids.ts";
import "./journal.ts";

/** Context required to resume in the middle of a journal session. */
interface SavedContext {
    /** Active commander, if known. */
    commander_fid: string | null;

    /** Address from the last confirmed arrival. */
    system_address: bigint | null;

    /** System name corresponding to the arrival. */
    system_name: string | null;

    /** Whether the commander is remotely crewing another ship. */
    telepresence: number;
}

/**
 * Tracks the active commander and confirmed location before dependent consumers see an event.
 */
export class JournalContext implements Disposable {
    /** Session events shared by all consumers. */
    readonly #subscription: JournalSubscription;

    /** Current commander and most recent confirmed arrival. */
    #fid: string | null = null;
    #address: bigint | null = null;
    #name: string | null = null;

    /** Remote crew travel belongs to the host. */
    #telepresence = false;

    /** Whether the current travel events belong to a remote ship. */
    public get telepresence(): boolean {
        return this.#telepresence;
    }

    /** Current commander's Frontier ID, when known. */
    public get fid(): string | null {
        return this.#fid;
    }

    /** Current system address, when known. */
    public get address(): bigint | null {
        return this.#address;
    }

    /** Current system name, when known. */
    public get name(): string | null {
        return this.#name;
    }

    /**
     * Loads the session at the saved cursor before subscribing to arrivals.
     *
     * @param database - Shared application database.
     * @param reader   - Shared journal reader.
     * @returns The initialized journal context.
     */
    public static async create(database: EdnaDatabase, reader: JournalReader): Promise<JournalContext> {
        const saved = await database.sql.get<SavedContext>("SELECT * FROM journal_read WHERE id=1");
        return new JournalContext(reader, saved);
    }

    private constructor(reader: JournalReader, saved?: SavedContext) {
        this.#set(saved);
        this.#subscription = reader.subscribe([
            "Fileheader", "Shutdown", "Commander", "NewCommander", "LoadGame", "JoinACrew", "ChangeCrewRole", "QuitACrew",
            "Location", "FSDJump", "CarrierJump"
        ], ({ data }) => {
            switch (data.event) {
                case "Fileheader":
                case "Shutdown":
                    if (data.event === "Shutdown" || !(data.part > 1)) {
                        this.#set();
                    }
                    return;
                case "JoinACrew":
                case "ChangeCrewRole":
                    if ("Telepresence" in data && typeof data.Telepresence === "boolean") {
                        this.#telepresence = data.Telepresence;
                    }
                    return;
                case "QuitACrew":
                    this.#telepresence = false;
                    return;
                case "NewCommander":
                case "Commander":
                case "LoadGame":
                    this.#telepresence = false;
                    this.#address = this.#name = null;
                    this.#fid = data.FID ?? (data.event === "LoadGame" ? this.#fid : null);
                    return;
                default:
                    if (this.#telepresence) {
                        return;
                    }
                    this.#address = id(data.SystemAddress);
                    this.#name = data.StarSystem ?? null;
            }
        });
    }

    /** Clears the active commander and arrival for a replay from the beginning. */
    public resetForReplay(): void {
        this.#set();
    }

    #set(saved?: SavedContext): void {
        this.#telepresence = saved?.telepresence === 1;
        this.#fid = saved?.commander_fid ?? null;
        this.#address = saved?.system_address ?? null;
        this.#name = saved?.system_name ?? null;
    }

    /** @inheritdoc */
    public [Symbol.dispose](): void {
        this.#subscription();
    }
}

injector.setFactory(JournalContext, JournalContext.create, { inject: [ EdnaDatabase, JournalReader ] });
