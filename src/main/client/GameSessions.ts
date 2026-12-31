// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import { injector } from "@kayahr/di";

import type { SessionPage } from "../common/protocol.ts";

/** Reads historical sessions independently of the live commander subscription. */
export class GameSessions {
    /**
     * Requests one page, starting with the most recent session.
     *
     * @param offset - Number of sessions to skip.
     * @param signal - Cancels the request when the component unmounts.
     * @returns The selected commander's session page.
     */
    public async getPage(offset: number, signal: AbortSignal): Promise<SessionPage> {
        const response = await fetch(`/api/commander/sessions?offset=${offset}`, { signal });
        if (!response.ok) {
            throw new Error("Cannot read sessions");
        }
        return await response.json() as SessionPage;
    }
}

injector.setClass(GameSessions);
