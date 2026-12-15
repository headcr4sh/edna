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
| Fetches the logo once and keeps it with its ETag. It checks again after 24 h, or after 15 min when the fetch failed (kept for the run only: after a restart, a failed logo is asked for again at once). Only an instance with external access asks the website, with E.D.N.A.'s `User-Agent`; a client instance asks its E.D.N.A. server the same way | `lib/network/remote_images.dart` |
| Serves the logo to its paired clients only: apps by their certificate, browsers by their token | `lib/network/remote_image_server.dart`, `lib/network/websocket_server.dart` |
| Keeps the player's nickname, never a password | `lib/emergency/rescue_accounts.dart` |

E.D.N.A. has no IRC client: the request itself is made on the website.

## The rules E.D.N.A. keeps

- Nicknames are checked against the rules above before they are stored: at
  most 29 characters. The suggested nickname follows the name in the game
  and is cut to 29 characters too, so it always passes the check.
- Passwords are never asked for or stored.
- The logo is fetched rarely, and only when it changed (ETag), by the
  server alone (`ExternalAccess`), and with E.D.N.A.'s `User-Agent`.
- The logo is handed on only to clients paired with the server.

## Known gaps

None known as of 2026-12-10. The gaps found on 2026-12-09 (logo fetched
without `ExternalAccess` and `User-Agent`, logo served without
authentication, nickname derived with 30 characters) are fixed.

## Changing anything here

Before changing how E.D.N.A. works with the Fuel Rats, read the documents
above again and keep this file up to date.
