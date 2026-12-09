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
| Fetches the logo once and keeps it with its ETag. It checks again after 24 h, or after 15 min when the fetch failed | `lib/emergency/logo_cache.dart` |
| Serves the logo to its clients | `lib/emergency/logo_server.dart` |
| Keeps the player's nickname, never a password | `lib/emergency/rescue_accounts.dart` |

E.D.N.A. has no IRC client: the request itself is made on the website.

## The rules E.D.N.A. keeps

- The suggested nickname follows the name in the game.
- Passwords are never asked for or stored.
- The logo is fetched rarely, and only when it changed (ETag).

## Known gaps

Found on 2026-12-09, not fixed yet:

1. **The logo bypasses `ExternalAccess`**: `LogoCache` fetches it even when
   external access is off, and without a `User-Agent`.
2. **The logo is served again without authentication** by `logo_server.dart`.

## Changing anything here

Before changing how E.D.N.A. works with the Hull Seals, read the documents
above again and keep this file up to date.
