# edna-prototype

This prototype explores an architecture for a future version of EDNA,
the Elite Dangerous Navigation Assistant. It combines a single journal
reader, persistent state in SQLite and reactive remote clients.

## Architecture

```
Elite Dangerous journal files
            |
       JournalReader
            |
     ordered event handlers
            |
   +--------+---------+----------+----------+
   |                  |          |          |
Commander          Galaxy      Ships    Fleet carrier
   |                  |          |          |
   +--------+---------+----------+----------+
            |
     SQLite transaction
     state + journal cursor
            |
          commit
            |
      published state             historical queries
            |                             |
     WebSocket updates                  HTTP GET
            |                             |
     client-side signals           paged results
            |                             |
            +------- Harmless UI ---------+
```

The Node.js process owns the journal, database and game state. Browsers
connect to the same server and share its work. Closing the last browser
leaves journal processing running.

### Startup and recovery

[The bootstrap](src/sandbox/main.ts) uses dependency injection to create
the application services. Each stateful consumer has an asynchronous
factory that loads the current values from SQLite and subscribes to the
shared reader. All consumers are ready before the first event is dispatched.

1. [EDNA](src/main/Edna.ts) reads the saved journal position and calls
   `read()`. A first run starts at the oldest available journal. An existing
   database resumes at the next unread byte.
2. After replay commits, EDNA publishes the resulting state and starts the
   HTTP and WebSocket server.
3. EDNA calls `watch()` with the position returned by `read()`. The watcher
   registers for file changes before its first directory scan. That scan
   catches records appended and files created while the server was starting.

The `journal_read` row stores the filename, byte offset and line number
together with the active commander, last confirmed system and telepresence
status. This lets a restart in the middle of a file interpret events that
omit details supplied earlier in the session.

### Journal reader

- **File order.** Both journal filename formats are normalized to the same
  calendar digits and sorted by timestamp and numeric part number.
- **Buffered input.** `LineReader`
  reads asynchronously into a reusable 512 KiB buffer. It finds line breaks
  in the bytes and carries partial lines across reads, including split UTF-8
  characters. The buffer can grow for unusually long records.
- **Early filtering.** Consumers subscribe by event name. For standard
  headers, the reader checks the event name directly in the buffer before
  decoding the full line. A short fallback handles alternate spacing.
  Ambiguous headers and unterminated tails go through the full parser.
- **Ordered dispatch.** A matching record is parsed once and shared by its
  handlers. Synchronous handlers run directly. When a handler returns a
  promise, the reader waits before continuing. This avoids an asynchronous
  iterator step per line and lets slow consumers apply backpressure.
- **Watching.** An incomplete final record stays at the cursor. The watcher
  coalesces file notifications and periodically rescans the directory to
  recover from missed notifications.

### 64-bit identifiers

The reader keeps the fast path for ordinary JSON records. A run of 16 or
more decimal digits enables a reviver. For large identifiers it reads the
original decimal token to avoid rounding through JavaScript's `number` type.

The application normalizes numeric game IDs to `bigint` as it consumes the
events. The same ID has the same type after a restart, even for small values
such as ship ID `0n`. Frontier account IDs and game session keys are strings.
The unsigned minus-one sentinel `18446744073709551615` means unknown.

SQLite stores signed 64-bit integers. The supported range for persisted game
IDs is `0` through `9223372036854775807`. Node's `readBigInts` option applies
to every integer column. [EdnaDatabase](src/main/EdnaDatabase.ts) identifies
the columns that must stay `bigint`. The SQLite worker caches the source
columns for each prepared query so that aliases retain the same type.
Other safe integers such as counts, flags and balances become numbers.

The [fleet protocol](src/main/common/protocol.ts) serializes numeric IDs as
decimal strings for REST and WebSocket messages. The client decodes them
back to `bigint` before updating signals. The [integration tests](src/test/Edna.test.ts)
check adjacent mission IDs at the top of the signed range across import,
restart and replay.

### Consumers and persistence

[JournalContext](src/main/JournalContext.ts) identifies the current
commander and location before dependent handlers run. A jump target alone
does not establish an arrival. [Galaxy](src/main/galaxy/Galaxy.ts) writes
observations directly using upserts. Systems are keyed by address and
bodies by system address and body ID.

[CommanderConsumer](src/main/CommanderConsumer.ts), [ShipsConsumer](src/main/ShipsConsumer.ts)
and [FleetCarrierConsumer](src/main/FleetCarrierConsumer.ts) maintain small working sets.
At a checkpoint they compare changed collections with the last flushed
rows, upsert changed entries and remove obsolete keys. The
[relational schema](src/main/schema.ts) keeps current properties on their
owner and uses separate tables for collections and history.

The last played commander remains available after logout. An open game
session determines the active flag. The prototype currently keys commanders
by Frontier ID. Resetting a save can reuse that ID, so different playthroughs
on the same account can share history.

[The SQLite layer](src/main/sqlite/Database.ts) runs synchronous SQLite
operations in worker threads. One writer serializes transactions. Two
read-only connections serve independent queries in parallel. WAL mode lets
readers see committed data during a write. Queries inside a transaction
use its writer and see earlier pending changes.

The writer receives packets of up to 100 statements by default. Packet
boundaries do not commit a transaction. During replay EDNA commits every
50 files and at the end. During watch mode each subscribed event gets one
transaction covering all handlers, their saves and the cursor update.
A failure rolls back the current transaction and stops the application.
Restarting resumes at the last successful commit.

### Remote clients

[WebServer](src/main/server/WebServer.ts) serves the Harmless application,
browser dependencies, REST endpoints and WebSocket connections on one
loopback listener. It embeds the browser entries from the generated import
map. The server keeps plain application data. Reactivity belongs to the
client.

[FleetData](src/main/server/FleetData.ts) reads the committed values for
the selected commander, active ship and personal carrier. It exposes plain
data to the transport. Harmless injects read-only client services into
components. Each service subscribes to one topic.

| Service | WebSocket topic | Example getters |
| --- | --- | --- |
| [Commander](src/main/client/Commander.ts) | `commander` | `name()`, `credits()`, `active()` |
| [Ships](src/main/common/Ships.ts) | `ships` | `name()`, `hullHealth()`, `cargo()` |
| [FleetCarrier](src/main/common/FleetCarrier.ts) | `carrier` | `callsign()`, `balance()`, `fuel()` |

The [connection manager](src/main/client/Connection.ts) opens one socket at
`/ws` when the first service is requested. Scopes requesting the same service
share an instance. A service resolves once its initial values arrive.

For example, the server can send an initial state followed by a single
balance change.

```json
{"topic":"commander","type":"initial","data":{"name":"Example","credits":500,"active":true}}
{"topic":"commander","type":"update","data":{"credits":400}}
```

The server compares committed values and sends only changed fields. When
one commit changes multiple topics, the server groups them into one message.
The client applies each message in one signal batch. A component reading just
`name()` stays untouched when credits change. A commander switch or a
reconnection supplies a fresh initial state. The client retries dropped
connections with exponential backoff while a subscriber remains.

The last scope using a service releases its subscription. The socket closes
when no subscriptions remain. The Game Sessions view uses only REST.

| On-demand data | Request |
| --- | --- |
| Twelve sessions starting at the requested offset | `GET /api/commander/sessions?offset=0` |
| Active and stored ships via `ships.getShips()` | `GET /api/ships` |
| Personal carrier route via `carrier.getVisits()` | `GET /api/carrier/visits` |

The [in-process client](src/main/CommanderSignals.ts) also demonstrates
reactive collections. An array signal tracks membership, while individual
entries keep their identity and expose mutable fields through signals such
as `item.quantity()`. Collection updates over the network remain future work.

Ship type labels use the EDNA mapping based on [EDCD FDevIDs](https://github.com/EDCD/FDevIDs).
