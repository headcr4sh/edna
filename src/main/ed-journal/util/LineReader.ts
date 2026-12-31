/*
 * Copyright (C) 2022 Klaus Reimer <k@ailis.de>
 * See LICENSE.md for licensing information.
 */

import { type FileHandle, open } from "node:fs/promises";

/** Selects lines before decoding. The buffer is borrowed for the duration of the call. */
export type LineFilter = (buffer: Buffer, start: number, end: number) => boolean;

/**
 * Mutable position of the next unread line.
 */
interface LinePosition {
    /** Byte offset in the file. */
    offset: number;

    /** One-based line number, or zero if the preceding lines were skipped. */
    line: number;
}

/**
 * Reads lines from a UTF-8 encoded file.
 */
export class LineReader implements AsyncDisposable {
    /** The file to read from. */
    readonly #file: FileHandle;

    /** The reusable read buffer, enlarged locally for exceptionally long lines. */
    readonly #buffer: Buffer;

    /** The caller's cursor, advanced only after each line has been processed. */
    readonly #position: LinePosition;

    /**
     * Constructs a line reader for the given file and position.
     *
     * @param file     - The file to read from.
     * @param buffer   - The read buffer.
     * @param position - The position to read from and update.
     */
    private constructor(file: FileHandle, buffer: Buffer, position: LinePosition) {
        this.#file = file;
        this.#buffer = buffer;
        this.#position = position;
    }

    /**
     * Opens a file at a byte offset.
     *
     * @param filename - Path of the file to read.
     * @param buffer   - Reusable read buffer.
     * @param position - The position to read from and update.
     * @returns The open reader.
     */
    public static async create(filename: string, buffer: Buffer, position: LinePosition): Promise<LineReader> {
        return new LineReader(await open(filename, "r"), buffer, position);
    }

    /** @inheritdoc */
    public [Symbol.asyncDispose](): Promise<void> {
        return this.#file.close();
    }

    /**
     * Delivers each selected line including its line ending. The cursor advances after the callback completes.
     *
     * @param callback - Receives the text and the next byte offset and line number. Return false to leave the line unread.
     * @param filter   - Optional byte filter applied before decoding.
     * @param signal   - Stops reading after the current line.
     */
    public async readLines(callback: (text: string, offset: number, line: number) => void | false | Promise<void>,
            filter?: LineFilter, signal?: AbortSignal): Promise<void> {
        const position = this.#position;
        let buffer = this.#buffer;
        let remaining = 0;
        let skipDelimiter = position.offset > 0;
        while (!signal?.aborted) {
            if (remaining === buffer.length) {
                const larger = Buffer.allocUnsafe(buffer.length * 2);
                buffer.copy(larger);
                buffer = larger;
            }
            const { bytesRead } = await this.#file.read(buffer, remaining, buffer.length - remaining, position.offset + remaining);
            const length = remaining + bytesRead;
            let start = 0;
            let search = remaining;
            while (start < length && !signal?.aborted) {
                const lf = buffer.indexOf(10, search);
                const terminated = lf !== -1 && lf < length;
                if (!terminated && bytesRead !== 0) {
                    break;
                }
                const end = terminated ? lf + 1 : length;
                const offset = position.offset + end - start;
                // The first line break after resuming may belong to a record already delivered at EOF.
                const delimiterOnly = terminated && (lf === start || (lf === start + 1 && buffer[start] === 13));
                const line = position.line === 0 || (skipDelimiter && delimiterOnly) ? position.line : position.line + 1;
                if (filter == null || filter(buffer, start, end)) {
                    const result = callback(buffer.toString("utf8", start, end), offset, line);
                    if (result === false) {
                        return;
                    }
                    if (result != null) {
                        await result;
                    }
                }
                position.offset = offset;
                position.line = line;
                skipDelimiter = false;
                start = search = end;
            }
            if (bytesRead === 0) {
                return;
            }
            // Keep the unfinished line, including any partial UTF-8 character, for the next block.
            remaining = length - start;
            if (remaining > 0 && start > 0) {
                buffer.copyWithin(0, start, length);
            }
        }
    }
}
