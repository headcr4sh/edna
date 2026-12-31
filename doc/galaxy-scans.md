# Local exploration data in galaxy.db

Schema version 14 stores Fleet Carrier data, the system catalogue, flight history, six scan and progress tables, Resource Extraction Sites and stations. The instance following the local player journal owns the database. Network clients receive the current system through the game state and can request the Galaxy Map selection with `systemScans`. The server chooses the active commander from the journal.

| Table | Contents |
| --- | --- |
| `station` | Permanent facilities keyed by the journal's positive `MarketID`. |
| `body` | Physical measurements, direct parent, orbit and measurement epoch keyed by `(system_address, body_id)`. Stars, planets, moons, barycentres, rings and belt clusters share this key. |
| `body_signal` | Signal type, localised name and count for a body or ring. |
| `body_organism` | Reported genera, identified species and variants, and confirmed geological Codex entries. Several species can share a genus. |
| `commander_system` | Honk, body counts, FSS progress and completion. The non-body signal count belongs to the current visit only. |
| `commander_body` | Personal scan and mapping times, first discovery flags, probes and efficiency target. |
| `commander_organism` | Personal Codex, sampling and analysis progress. |
| `res` | Resource Extraction Sites keyed by `(system_address, kind, ring)`, with when they were seen last; see [edtools.md](edtools.md). Name and position come from the `system` row. |

Measurements retain journal units. Composition, materials and ring measurements are keyed by component within each body. A partial observation fills or updates known fields while preserving values omitted or reported as null. A body's orbital phase stays paired with its observation time. An inferred parent can acquire its own measurements later.

The three personal tables refer to `commander.fid`: the Frontier ID the game's servers give each commander is the key of the `commander` table. Versions before 30 used a number of their own; the upgrade puts the Frontier ID in its place in every table (`CommanderKey.migrate`). Observations without a known commander can supply physical measurements. Beacon data gives no personal scan credit. A detailed FSS scan and a completed DSS mapping are separate milestones. Restoring a survey cannot credit unsold data or resume an old partial sample.

## Import and recovery

`VisitedSystems.importJournals` processes complete lines in chronological file and part order. Each file's changes and byte offset commit in one transaction. Notifications carry the affected system addresses after the commit. During normal play, the importer reads just the tail of the file the session is following, and no further than the session has (`JournalState`): every event carries the byte offset where its line ends. What the session made of the journal up to there is saved in `game_state` in the transaction which moves the position, so after a crash or a failed write neither is ahead of the other. The import at the start, reading every journal again and the refresh of the fleet carrier read to the end of the newest file without a session; its state follows with the next change.

Upgrading from versions earlier than 5 drops the local catalogue and its EDSM import status, visits, journal cursors, commander and fleet snapshots, scans and survey progress. Keep the original journal files. The server rebuilds these records from the available journals on startup. History from missing files cannot be recovered this way. Subsequent starts resume at the saved offset.

Upgrading from version 5 to 6 adds the two Spansh tables. Existing systems, EDSM imports, journal progress, scans, visits and any Spansh downloads started with a development build are preserved.

Version 7 adds `journal_read.telepresence` to the saved journal position. The upgrade preserves existing visits. When `JoinACrew` or `ChangeCrewRole` reports `Telepresence: true`, the captain's travel, docking and scans are excluded from the commander's live state and journal import. `QuitACrew` ends this even when it omits the flag. A new game session also resets it. Physical multicrew and hosting other players still count as travel.

Version 8 adds the `res` table, `journal_read.res_drop` - a drop into a RES whose `SupercruiseExit`, which names its ring, has not been read yet - and `journal_read.importer_version`.

The importer keeps RES observations even in remote multicrew. `FSSSignalDiscovered` and `SupercruiseExit` name their system. A pending drop is forgotten when multicrew starts or ends, so a drop on the pilot's ship is never paired with an exit of the player's own. The live session (`commanderEvents`) and the uploads to EDDN and EDSM still leave multicrew events out.

Version 11 adds the station catalogue and `journal_read.station_drop`. The upgrade clears the saved journal position in the same transaction. Importer version 3 reads all available journals from the beginning to collect stations and installations. Subsequent starts resume at the new position.

## Stations

Version 13 adds `station_edit` for local station corrections without resetting the journal cursor. A rename overrides the displayed name and a null name hides the station. Both survive journal replay until a newer observation of the same market arrives. Clients share the server's catalogue.

Version 12 makes `market_id` the sole primary key of `station` and clears the journal cursor. The next startup replays the available journals.

Version 21 adds `game_state`: what the game last said about each commander, a row for every block (`ship`, `cargo`, `missions`, `status`, `journal/Location`, ...) with its JSON in SQLite's binary form, the time the game wrote it and a revision which counts the changes. `GameStateRecorder` sees to it at most once a second, and every live import of the journal saves the blocks which come from it, see [Import and recovery](#import-and-recovery); `status` comes from `Status.json` and is written on its own. A block the current journal does not mention keeps what was saved, and so does the status while the game is in its main menu or has ended. After a start it is read back if the newest journal tells of no commander - the game was started and left in its main menu, or there is no journal - and shown until a commander is in the game (`SessionStorage.restore`); the header of the navigation says of when it is. Trackers, uploads and the feed never see it.

Version 22 adds `kept_state`: what the journal alone cannot rebuild, as JSON entries by owner and key - the states of the factions of a system at the last visit (`factions`), the codex log of each commander and how far the journals are read for it (`codex`), and a request for the visited systems under way at Frontier (`frontier`). The upgrade takes over `faction_states.json` and `codex_log.json` and leaves the files alone. A store gets its entries from `VisitedSystems.kept`. Outside the databases stay the bookmarks (`bookmarks.json`, read and written by `BookmarkStore` only), the preferences, and `client-versions.json`, which has to say whether this version may run before any database is opened.

Docking events, docked locations and settlement approaches can identify a market directly. A `SupercruiseDestinationDrop` with a MarketID followed by a matching `SupercruiseExit` at a star or planet can also identify an orbital installation. An exit at a station body alone could be a mobile megaship. It can supply a body ID to a confirmed market. Construction depots are temporary.

A rename updates the same market even if two facilities exchange names. When a market changes systems, the latest location wins. Body IDs and coordinates belong to the previous system and cannot follow the market. Exploration shows FSS station and installation contacts for the current visit only. An FSS signal cannot create or rename a station. During a visit, a signal with the same system address and name can supply the type of a confirmed market when the journal omits it or reports `SurfaceStation`. These signals are held only in memory and discarded on departure. When resuming with a cold cache, the importer reads the matching session up to the saved byte offset to restore type hints without applying transactions again. Importer version 6 replays the journals once to repair missing types.

## Reading every journal again

When the importer learns to collect something new, journals it has read before hold it too. `assets/journal-importer.json` gives the version of the journal importer, starting at 1, with the reason for each version. `journal_read` keeps, next to the saved position, the version of the importer which read the journals up to there (`importer_version`). At every start, and at every import, a position an older importer reached is forgotten and every journal is read from the first one again, over what is kept: every statement only adds to it or keeps the later value, and the first `Location` of a commander is not compared with a later visit. The version is saved with each new position, so a reading that stopped goes on from where it was, and one that reached the newest journal is done. Raise the version, and add the reason, whenever a change needs old journals read again. Schema version 8 came with importer version 1 for Resource Extraction Sites. Schema version 9 comes with importer version 2 for Fleet Carrier data.

**Read all journals again** under **Preferences → General → Behavior** on the server does the same on demand (`VisitedSystems.readJournalsAgain`): it forgets the saved position and reads every journal in a worker, as at startup, while the live imports wait. The screen the start shows while it imports the journals covers the app meanwhile. Below the button, the preferences tell when every journal was last read from the first one to the newest (`journal_read.full_read_at`; `full_read_started` while such a reading is under way).

To install the [Spansh star catalogue](spansh.md#star-catalogue), select **Download** under **Preferences → Spansh** on the server. Only a completed Spansh import enables automatic catalogue updates. The server reconstructs [procedural names](edts.md) that match their system addresses exactly.

`spansh_catalogue` tracks the last completed dump and update check. `spansh_resume` stores one compressed stream restart point for a pending import. Both are separate from the journal cursor. **Resume** continues a paused download after a restart if Spansh still serves the same file.

Explicit system addresses take precedence. Older events may inherit a confirmed arrival in the same journal session. The importer skips body observations without a reliable system address or body ID. The original journal files remain the source for future imports.

## Display

Live measurements take precedence over stored observations. The [EDSM preview](edsm.md) fills gaps on screen. Only journal observations enter the scan tables. Biological predictions and credit estimates are recalculated for display. Transient system contacts belong to the current visit.
