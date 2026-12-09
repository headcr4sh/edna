# The Fuel Rats (fuelrats.com)

E.D.N.A. points a player who ran out of fuel to the
[Fuel Rats](https://fuelrats.com). It opens their request page in the
browser, shows their logo and keeps the nickname the player registered with
them. This file records the rules E.D.N.A. must keep and where they are
written down.

## Registration

None for E.D.N.A. Players register their nicknames on the Fuel Rats website.

## Where the rules are written down

- IRC FAQ: <https://confluence.fuelrats.com/display/FRKB/IRC+FAQ>.
  Nicknames are registered on the website, not with NickServ, and you log in
  with SASL.
- Account and Login FAQ (same knowledge base): nicknames are unique, shorter
  than 30 characters, and use only `A-Z a-z 0-9 | {} [] () _`.
- Terms of service: <https://fuelrats.com/terms-of-service>

When the documents and this file disagree, the documents win: update this
file.

## What E.D.N.A. does

| What | Code |
|---|---|
| Opens `https://fuelrats.com/i-need-fuel` in the browser | `lib/emergency/emergency_services.dart`, `lib/emergency/open_link.dart` |
| Fetches the logo once and keeps it with its ETag. It checks again after 24 h, or after 15 min when the fetch failed | `lib/emergency/logo_cache.dart` |
| Serves the logo to its clients | `lib/emergency/logo_server.dart` |
| Keeps the player's nickname, never a password | `lib/emergency/rescue_accounts.dart` |

E.D.N.A. has no IRC client: the request itself is made on the website.

## The rules E.D.N.A. keeps

- Nicknames are checked against the rules above before they are stored. The
  suggested nickname follows the name in the game.
- Passwords are never asked for or stored.
- The logo is fetched rarely, and only when it changed (ETag).

## Known gaps

Found on 2026-12-09, not fixed yet:

1. **The logo bypasses `ExternalAccess`**: `LogoCache` fetches it even when
   external access is off, and without a `User-Agent`.
2. **The logo is served again without authentication** by `logo_server.dart`.
3. **The nickname check allows 29 characters**, but the nickname derived from
   the commander name can have 30.

## Changing anything here

Before changing how E.D.N.A. works with the Fuel Rats, read the documents
above again and keep this file up to date.
