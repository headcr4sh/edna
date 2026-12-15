# The Hull Seals (hullseals.space)

E.D.N.A. points a player with a damaged hull to the
[Hull Seals](https://hullseals.space). It opens their repair request page in
the browser, shows their logo and keeps the nickname the player registered
with them. This file records the rules E.D.N.A. must keep and where they are
written down.

## Registration

None for E.D.N.A. Players register their nicknames at
<https://hullse.al/register>.

## Where the rules are written down

- IRC connection guide:
  <https://hullseals.space/knowledge/books/irc/page/irc-connection-guide>.
  Connect to `irc.hullseals.space:6697` with TLS. Register at
  <https://hullse.al/register>, never with NickServ. SASL is preferred, and
  the nickname should match the name in the game.
- Basic SOP, in the same knowledge base.

When the documents and this file disagree, the documents win: update this
file.

## What E.D.N.A. does

| What | Code |
|---|---|
| Opens `https://hullseals.space/repair-requests/` in the browser | `lib/emergency/emergency_services.dart`, `lib/emergency/open_link.dart` |
| Fetches the logo once and keeps it with its ETag. It checks again after 24 h, or after 15 min when the fetch failed (kept for the run only: after a restart, a failed logo is asked for again at once). Only an instance with external access asks the website, with E.D.N.A.'s `User-Agent`; a client instance asks its E.D.N.A. server the same way | `lib/network/remote_images.dart` |
| Serves the logo to its paired clients only: apps by their certificate, browsers by their token | `lib/network/remote_image_server.dart`, `lib/network/websocket_server.dart` |
| Keeps the player's nickname, never a password | `lib/emergency/rescue_accounts.dart` |

E.D.N.A. has no IRC client: the request itself is made on the website.

## The rules E.D.N.A. keeps

- The suggested nickname follows the name in the game.
- Passwords are never asked for or stored.
- The logo is fetched rarely, and only when it changed (ETag), by the
  server alone (`ExternalAccess`), and with E.D.N.A.'s `User-Agent`.
- The logo is handed on only to clients paired with the server.

## Known gaps

None known as of 2026-12-10. The gaps found on 2026-12-09 (logo fetched
without `ExternalAccess` and `User-Agent`, logo served without
authentication) are fixed.

## Changing anything here

Before changing how E.D.N.A. works with the Hull Seals, read the documents
above again and keep this file up to date.
