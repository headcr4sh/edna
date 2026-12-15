# Local exploration data in galaxy.db

Schema version 5 stores six scan and progress tables alongside the system catalogue and flight history. The instance following the local player journal owns the database. Network clients receive the current system through the game state and can request the Galaxy Map selection with `systemScans`. The server chooses the active commander from the journal.

| Table | Contents |
| --- | --- |
| `body` | Physical measurements, direct parent, orbit and measurement epoch keyed by `(system_address, body_id)`. Stars, planets, moons, barycentres, rings and belt clusters share this key. |
| `body_signal` | Signal type, localised name and count for a body or ring. |
| `body_organism` | Reported genera, identified species and variants, and confirmed geological Codex entries. Several species can share a genus. |
| `commander_system` | Honk, body counts, FSS progress and completion. |
| `commander_body` | Personal scan and mapping times, first discovery flags, probes and efficiency target. |
| `commander_organism` | Personal Codex, sampling and analysis progress. |

Measurements retain journal units. Composition, materials and ring measurements are keyed by component within each body. A partial observation fills or updates known fields while preserving values omitted or reported as null. A body's orbital phase stays paired with its observation time. An inferred parent can acquire its own measurements later.

The three personal tables refer to `commander.id`, resolved from the Frontier ID. Observations without a known commander can supply physical measurements. Beacon data gives no personal scan credit. A detailed FSS scan and a completed DSS mapping are separate milestones. Restoring a survey cannot credit unsold data or resume an old partial sample.

## Import and recovery

`VisitedSystems.importJournals` processes complete lines in chronological file and part order. Each file's changes and byte offset commit in one transaction. Notifications carry the affected system addresses after the commit. During normal play, the importer can read just the tail of the file the journal reader is following.

Upgrading from versions earlier than 5 drops the local catalogue and its EDSM import status, visits, journal cursors, commander and fleet snapshots, scans and survey progress. Keep the original journal files. The server rebuilds these records from the available journals on startup. History from missing files cannot be recovered this way. Subsequent starts resume at the saved offset.

To restore the full catalogue, select **Download** under **Preferences → EDSM → Star catalogue → All systems of EDSM**. The initial download is manual. [Procedural names](edts.md) that match their system addresses exactly are reconstructed on the server.

Explicit system addresses take precedence. Older events may inherit a confirmed arrival in the same journal session. The importer skips body observations without a reliable system address or body ID. The original journal files remain the source for future imports.

## Display

Live measurements take precedence over stored observations. The [EDSM preview](edsm.md) fills gaps on screen. Only journal observations enter the scan tables. Biological predictions and credit estimates are recalculated for display. Transient system contacts belong to the current visit.
