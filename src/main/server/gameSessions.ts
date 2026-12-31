// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import type { GameSession } from "../commanderTypes.ts";
import type { EdnaDatabase } from "../EdnaDatabase.ts";

/** Reads a page of recorded game sessions for a single commander. */
export async function readGameSessions(database: EdnaDatabase, fid: string, limit = -1, offset = 0): Promise<readonly GameSession[]> {
    const rows = await database.sql.all<Omit<GameSession, "interrupted"> & { interrupted: number }>(`
        SELECT id,started_at AS startedAt,ended_at AS endedAt,interrupted,mode AS gameMode,
            private_group AS privateGroup,game_version AS gameVersion,build,start_credits AS startCredits,end_credits AS endCredits
        FROM game_session WHERE fid=? ORDER BY started_at DESC, rowid DESC LIMIT ? OFFSET ?`, [ fid, limit, offset ]);
    return rows.map(row => ({ ...row, interrupted: row.interrupted === 1 }));
}
