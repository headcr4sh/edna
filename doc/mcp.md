# MCP server

E.D.N.A. can serve what it knows about the game to AI assistants through the
[Model Context Protocol](https://modelcontextprotocol.io). It is off by
default and only runs on a server instance (the one that reads the journal).
Turn it on in **Preferences → AI**.

## Connecting

- Address: `http://127.0.0.1:7501/mcp` (Streamable HTTP; plain JSON answers,
  no event stream).
- Every request needs `Authorization: Bearer <token>`. The token is shown in
  the preferences; making a new one shuts out clients with the old one.
- Claude Code: the preferences copy the whole command, e.g.

  ```sh
  claude mcp add --transport http edna http://127.0.0.1:7501/mcp \
    --header "Authorization: Bearer <token>"
  ```

## Tools

All tools are read-only: nothing presses keys, uploads or changes anything.

| Tool                | Returns                                                                 |
|---------------------|-------------------------------------------------------------------------|
| `get_game_state`    | Running or not, commander, ship status (named flags, fuel, pips, ...), Frontier server status, and which data and journal events are available |
| `get_data`          | One block: `system`, `galaxy`, `cargo`, `wing`, `chat` or a state section (`missions`, `ship`, `fleet`, `hostiles`, ...) |
| `get_journal_event` | The latest journal entry of one event type, as the game wrote it         |

The data is the same that paired E.D.N.A. clients receive.

## Security

- It listens on the loopback address only, so other computers can't reach it.
- Requests that carry a browser `Origin` other than `localhost` are refused.
  This stops web pages from reading the game through the browser (DNS
  rebinding).
- Whatever an assistant reads goes to the AI service it uses. The
  preferences say so.
