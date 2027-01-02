# Local exploration data in galaxy.db

Schema version 14 stores Fleet Carrier data, the system catalogue, flight history, six scan and progress tables, Resource Extraction Sites and stations. The instance following the local player journal owns the database. Network clients receive the current system through the game state and can request the Galaxy Map selection with `systemScans`. The server chooses the active commander from the journal.

| Table | Contents |
| --- | --- |
| `station` | Permanent facilities keyed by the journal's positive `MarketID`. |
| `station_economy`, `station_service` | The economies and services of a station, in the order of the journal. |
| `body` | Physical measurements, direct parent, orbit and measurement epoch keyed by `(system_address, body_id)`. Stars, planets, moons, barycentres, rings and belt clusters share this key. |
| `body_ring`, `body_material`, `body_gas` | The rings, surface materials and atmosphere of a body, by name. How much of it is ice, rock and metal is in `body`. |
| `body_signal` | Signal type, localised name and count for a body or ring. |
| `body_organism` | Reported genera, identified species and variants, and confirmed geological Codex entries. Several species can share a genus. |
| `commander_system` | Honk, body counts, FSS progress and completion. The non-body signal count belongs to the current visit only. |
| `commander_body` | Personal scan and mapping times, first discovery flags, probes and efficiency target. |
| `commander_organism` | Personal Codex, sampling and analysis progress. |
| `res` | Resource Extraction Sites keyed by `(system_address, kind, ring)`, with when they were seen last; see [edtools.md](edtools.md). Name and position come from the `system` row. |

Measurements retain journal units. Composition, materials and ring measurements are keyed by component within each body. A partial observation fills or updates known fields while preserving values omitted or reported as null. A body's orbital phase stays paired with its observation time. An inferred parent can acquire its own measurements later.

The three personal tables refer to `commander.fid`: the Frontier ID the game's servers give each commander is the key of the `commander` table. Versions before 30 used a number of their own; the upgrade puts the Frontier ID in its place in every table (`CommanderKey.migrate`). Up to version 32 the lists of a body, a station and of the orders of a Fleet Carrier were JSON in one column; the upgrade to 33 takes them over (`takeJson`). Observations without a known commander can supply physical measurements. Beacon data gives no personal scan credit. A detailed FSS scan and a completed DSS mapping are separate milestones. Restoring a survey cannot credit unsold data or resume an old partial sample.

## Import and recovery

`VisitedSystems.importJournals` processes complete lines in chronological file and part order. Each file's changes and byte offset commit in one transaction. Notifications carry the affected system addresses after the commit. During normal play, the importer reads just the tail of the file the session is following, and no further than the session has (`JournalState`): every event carries the byte offset where its line ends. What the events say about the commander is saved in the same transaction, and shown after it: neither the position nor the state is ever ahead of the other, also after a crash or a failed write. The import at the start, reading every journal again and the refresh of the fleet carrier read to the end of the newest file without a session.

Upgrading from versions earlier than 5 drops the local catalogue and its EDSM import status, visits, journal cursors, commander and fleet snapshots, scans and survey progress. Keep the original journal files. The server rebuilds these records from the available journals on startup. History from missing files cannot be recovered this way. Subsequent starts resume at the saved offset.

Upgrading from version 5 to 6 adds the two Spansh tables. Existing systems, EDSM imports, journal progress, scans, visits and any Spansh downloads started with a development build are preserved.

Version 7 adds `journal_read.telepresence` to the saved journal position. The upgrade preserves existing visits. When `JoinACrew` or `ChangeCrewRole` reports `Telepresence: true`, the captain's travel, docking and scans are excluded from the commander's live state and journal import. `QuitACrew` ends this even when it omits the flag. A new game session also resets it. Physical multicrew and hosting other players still count as travel.

Version 8 adds the `res` table, `journal_read.res_drop` - a drop into a RES whose `SupercruiseExit`, which names its ring, has not been read yet - and `journal_read.importer_version`.

The importer keeps RES observations even in remote multicrew. `FSSSignalDiscovered` and `SupercruiseExit` name their system. A pending drop is forgotten when multicrew starts or ends, so a drop on the pilot's ship is never paired with an exit of the player's own. The live session (`commanderEvents`) and the uploads to EDDN and EDSM still leave multicrew events out.

Version 11 adds the station catalogue and `journal_read.station_drop`. The upgrade clears the saved journal position in the same transaction. Importer version 3 reads all available journals from the beginning to collect stations and installations. Subsequent starts resume at the new position.

## Session checkpoint

Schema 37 adds `session_checkpoint`: what the running session and the uploads hold in memory (wing, chat, docking, the system entered, unsent events), as JSON, with the journal position it belongs to. At the next start E.D.N.A. goes on from there and reads only what was appended since. What outlasts a session has tables of its own and is not in it. The events waiting for EDSM and EDDN are in the preferences; they are on disk before the checkpoint is written. The checkpoint is dropped, and the newest log read from its start, if it is from another version of E.D.N.A. or format, if there is a newer log, if the log was replaced (by a hash of its first KiB and the last one before the position), or if a part of it is missing or cannot be used.

Each byte of the journals has one reader at a start. Where the session is going to begin is settled first. The startup worker imports what is before that, the session reads what comes after, and the running import takes those events from the session instead of reading the file (`VisitedSystems.importAtStartup`, `importJournals`). The checkpoint and the position of the import are two: after a crash one may be ahead of the other, and only the difference is read again. Closing E.D.N.A. saves both at the same place. See `lib/status/session_checkpoints.dart`.

## Other commanders

Who the player met, encounters with them and friends are in `met_commander`, `encounter` and `friend`. The journal import fills them, from old journals and the running game alike, in the same transaction as the journal position. `EncounterTracker` holds the rules. The running session applies the same rules to show who is around at once, but saves nothing. Schema 37 keeps what later events are understood with (the own name, the system, the wing) in `journal_read.encounter_context`. Importer version 9 reads all journals once, as those written while E.D.N.A. did not run had been left out. Clearing a commander is kept: what happened before does not count again.

## Stations

Version 13 adds `station_edit` for local station corrections without resetting the journal cursor. A rename overrides the displayed name and a null name hides the station. Both survive journal replay until a newer observation of the same market arrives. Clients share the server's catalogue.

Version 12 makes `market_id` the sole primary key of `station` and clears the journal cursor. The next startup replays the available journals.

## The commander's state

Everything the game tells about a commander - credits, ranks, ship, cargo, materials, missions, fleet, vouchers, earnings - has tables of its own, keyed by the Frontier ID and written with the journal position, see [Import and recovery](#import-and-recovery). `PlayerState` lists its parts and their tables (`StateTable`), `PlayerStateStore` reads and writes them. Only the rows of parts which changed are written. Versions 23 to 32 added them step by step in place of JSON; an upgrade from before 32 reads all journals again once to fill them. What the journals no longer tell stays: older fleets, carriers, construction sites, codex logs and faction visits are taken over from their JSON first. `game_session` and `credit_transaction` keep the past sessions and their payments; a session is `interrupted` if the next log of the commander begins without the `Shutdown` of the one before.

Frontier can reuse a Frontier ID after a player clears their save. Schema 34 records the journal time of `NewCommander` in `commander.created_at`. A later creation starts a fresh career under that ID. A `ClearSavedGame` with an explicit ID can end the career directly. A name alone cannot identify the account safely.

Deleting a commander cascades to all personal rows, including session history, codex finds, visits, scan progress, claims and saved plans. The shared journal cursor loses only its commander reference. Systems, bodies and stations remain available to everyone. The changes and the new cursor commit together. During replay, earlier careers can still supply shared observations. Reading the same creation event again preserves the current career and its manual changes.

During the first upgrade to schema 34, `legacy_journal_cursor` retains the previous file and byte offset while the normal cursor advances. A reset at or before that position rebuilds personal history while preserving claims, slot counts, planned buildings, demolitions and saved plans. These edits may have happened after the reset. A later reset clears them too. If the previous position is missing, the first replay preserves existing plans. The final transaction removes the migration table once the replay catches up.

`visit.transport` says how a system was reached: `ship`, `taxi`, `carrier`, or nothing where a login elsewhere is all there is; `visit.carrier` is the callsign of the Fleet Carrier. A payment says where the commander was (`system_address`, `market_id`, `station`); the payout of an Operation does not, the game tells it before the place. `codex_find` has every place a codex entry was logged at, once for each body; no page shows it yet. `commander_loadout` has every ship as the commander left it; the fleet page asks the server for one at a time (`DataKind.shipLoadout`). Holds of stored ships are always empty: the cargo moves along.

Version 30 makes the Frontier ID the key of `commander`. Version 31 drops `game_state` and `kept_state`:

- `commander_status` has the latest `Status.json` of each commander, written at most once a second and only if it says something else. The one of the main menu says nothing and is left out.
- `frontier_visit_request` has the request for the visited systems under way at Frontier.
- `kept_state` stays only while the codex log of a commander the journal has not told of yet waits in it.

If the newest journal tells of no commander - the game was started and left in its main menu - all of this shows the one who played last, until a commander is in the game: where they are (`commander_place`), the survey and the map of that system from the scan tables, what the station sold, what they mined. The header of the navigation says of when that is. The signals the FSS found are left out: they belong to one visit, and the game tells them again at the next login. Nothing is read again from older log files for it.

Outside the databases stay the bookmarks (`bookmarks.json`, read and written by `BookmarkStore` only), the preferences, and `client-versions.json`, which has to say whether this version may run before any database is opened.

## Finding stations

Docking events, docked locations and settlement approaches can identify a market directly. A `SupercruiseDestinationDrop` with a MarketID followed by a matching `SupercruiseExit` at a star or planet can also identify an orbital installation. An exit at a station body alone could be a mobile megaship. It can supply a body ID to a confirmed market. Construction depots are temporary.

A rename updates the same market even if two facilities exchange names. When a market changes systems, the latest location wins. Body IDs and coordinates belong to the previous system and cannot follow the market. Exploration shows FSS station and installation contacts for the current visit only. An FSS signal cannot create or rename a station. During a visit, a signal with the same system address and name can supply the type of a confirmed market when the journal omits it or reports `SurfaceStation`. These signals are discarded on departure. Schema 37 keeps them in `station_hint` by system address and name, without a type if two signals of that name differ, and writes them in the transaction which saves the journal position. For a position saved before (`journal_read.station_hints` is 0), the importer reads the matching session up to the saved byte offset once, without applying transactions again, and saves what it found at once. Importer version 6 replays the journals once to repair missing types.

## Reading every journal again

When the importer learns to collect something new, journals it has read before hold it too. `assets/journal-importer.json` gives the version of the journal importer, starting at 1, with the reason for each version. `journal_read` keeps, next to the saved position, the version of the importer which read the journals up to there (`importer_version`). At every start, and at every import, a position an older importer reached is forgotten and every journal is read from the first one again, over what is kept: every statement only adds to it or keeps the later value, and the first `Location` of a commander is not compared with a later visit. The version is saved with each new position, so a reading that stopped goes on from where it was, and one that reached the newest journal is done. Raise the version, and add the reason, whenever a change needs old journals read again. Schema version 8 came with importer version 1 for Resource Extraction Sites. Schema version 9 comes with importer version 2 for Fleet Carrier data.

**Read all journals again** under **Preferences → General → Behavior** on the server does the same on demand (`VisitedSystems.readJournalsAgain`): it forgets the saved position and reads every journal in a worker, as at startup, while the live imports wait. The screen the start shows while it imports the journals covers the app meanwhile. Below the button, the preferences tell when every journal was last read from the first one to the newest (`journal_read.full_read_at`; `full_read_started` while such a reading is under way).

To install the [Spansh star catalogue](spansh.md#star-catalogue), select **Download** under **Preferences → Spansh** on the server. Only a completed Spansh import enables automatic catalogue updates. The server reconstructs [procedural names](edts.md) that match their system addresses exactly.

`spansh_catalogue` tracks the last completed dump and update check. `spansh_resume` stores one compressed stream restart point for a pending import. Both are separate from the journal cursor. **Resume** continues a paused download after a restart if Spansh still serves the same file.

Explicit system addresses take precedence. Older events may inherit a confirmed arrival in the same journal session. The importer skips body observations without a reliable system address or body ID. The original journal files remain the source for future imports.

## Display

Live measurements take precedence over stored observations. The [EDSM preview](edsm.md) fills gaps on screen. Only journal observations enter the scan tables. Biological predictions and credit estimates are recalculated for display. Transient system contacts belong to the current visit.
