# Rescue groups (Fuel Rats, Hull Seals)

E.D.N.A. points a player in trouble to the [Fuel Rats](https://fuelrats.com)
(out of fuel) and the [Hull Seals](https://hullseals.space) (hull damage). It
opens their request pages in the browser, shows their logos and keeps the
nicknames the player registered with them. This file records the rules
E.D.N.A. must keep and where they are written down.

## Registration

None for E.D.N.A. Players register their nicknames on the websites of the
groups themselves.

## Where the rules are written down

- **Fuel Rats**
  - IRC FAQ: <https://confluence.fuelrats.com/display/FRKB/IRC+FAQ> -
    nicknames are registered on the website, not with NickServ; log in with
    SASL.
  - Account and Login FAQ (same knowledge base): nicknames unique, shorter
    than 30 characters, only `A-Z a-z 0-9 | {} [] () _`.
  - Terms of service: <https://fuelrats.com/terms-of-service>
- **Hull Seals**
  - IRC connection guide:
    <https://hullseals.space/knowledge/books/irc/page/irc-connection-guide> -
    `irc.hullseals.space:6697` with TLS; register at <https://hullse.al/register>,
    never with NickServ; SASL preferred; the nickname should match the name
    in the game.
  - Basic SOP, in the same knowledge base.

When the documents and this file disagree, the documents win: update this
file.

## What E.D.N.A. does

| What | Code |
|---|---|
| Opens `https://fuelrats.com/i-need-fuel` and `https://hullseals.space/repair-requests/` in the browser | `lib/emergency/emergency_services.dart`, `lib/emergency/open_link.dart` |
| Fetches the logos once, keeps them with their ETag, checks again after 24 h (after 15 min when it failed) | `lib/emergency/logo_cache.dart` |
| Serves the logos to its clients | `lib/emergency/logo_server.dart` |
| Keeps the nicknames of the player, never passwords | `lib/emergency/rescue_accounts.dart` |

E.D.N.A. has no IRC client: the request itself is made on the websites of the
groups.

## The rules E.D.N.A. keeps

- Nicknames are checked against the rules of the groups before they are
  stored; the suggested nickname follows the name in the game.
- Passwords are never asked for or stored.
- Logos are fetched rarely and only when changed (ETag).

## Known gaps

Found on 2026-12-09, not fixed yet:

1. **Logos bypass `ExternalAccess`**: `LogoCache` fetches them even when
   external access is off, and without a `User-Agent`.
2. **Logos are re-served without authentication** by `logo_server.dart`.
3. **The nickname check allows 29 characters**, but the nickname derived from
   the commander name can have 30.

## Changing anything here

Before changing how E.D.N.A. works with the rescue groups, read the documents
above again and keep this file up to date.
