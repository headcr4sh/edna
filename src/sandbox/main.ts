// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import { once } from "node:events";
import { injector } from "@kayahr/di";
import { resetRootScopeAsync } from "@kayahr/scope";

import { Edna } from "../main/Edna.ts";
import { journalOptions } from "../main/journal.ts";
import { WebServer } from "../main/server/WebServer.ts";

const shutdown = new AbortController();
const stop = (): void => shutdown.abort();
const fail = (error: unknown): void => {
    console.error(error instanceof Error ? error.message : error);
    process.exitCode = 1;
    stop();
};

async function main(): Promise<void> {
    injector.setValue({ onError: fail }, journalOptions);
    const edna = await injector.getAsync(Edna);
    const db = edna.database.sql;
    console.log(`EDNA database: ${db.path}`);
    const stopped = once(shutdown.signal, "abort");
    process.once("SIGINT", stop);
    process.once("SIGTERM", stop);
    const interrupt = (): void => { void edna.journal.close(); };
    shutdown.signal.addEventListener("abort", interrupt, { once: true });
    const start = performance.now();
    let files = 0;
    let events = 0;
    await edna.readJournal({
        fromStart: process.argv.includes("--replay"),
        onProgress: progress => {
            files = progress.processedFiles;
            events = progress.processedEvents;
            if (process.stdout.isTTY) {
                process.stdout.write(`\rReading journals: ${files}/${progress.totalFiles} files`);
            }
        }
    });
    shutdown.signal.removeEventListener("abort", interrupt);
    if (process.stdout.isTTY) {
        process.stdout.clearLine(0);
        process.stdout.cursorTo(0);
    }
    const seconds = (performance.now() - start) / 1000;
    const fileCount = files === 1 ? "1 file" : `${files} files`;
    const eventCount = events === 1 ? "1 event" : `${events} events`;
    console.log(`Processed ${eventCount} from ${fileCount} in ${seconds.toFixed(3)} s`);
    const [ systems, bodies ] = await Promise.all([
        db.get("SELECT count(*) AS total FROM system"),
        db.get("SELECT count(*) AS total FROM body")
    ]);
    console.log(`Known galaxy: ${systems?.total} ${systems?.total === 1 ? "system" : "systems"}, ${bodies?.total} ${bodies?.total === 1 ? "body" : "bodies"}`);
    if (shutdown.signal.aborted || process.argv.includes("--once")) {
        return;
    }
    const server = await injector.getAsync(WebServer);
    const url = await server.start(Number(process.env.EDNA_PORT ?? 8787));
    console.log(`EDNA web client: ${url}`);
    const stopWatching = edna.watchJournal();
    console.log("Watching journals");
    try {
        await stopped;
    } finally {
        await stopWatching();
    }
}

try {
    await main();
} catch (error) {
    if (!shutdown.signal.aborted || !(error instanceof DOMException && error.name === "AbortError")) {
        fail(error);
    }
} finally {
    await resetRootScopeAsync();
}
