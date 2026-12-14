# E.D.N.A.

The **Elite Dangerous Navigation Assistant**: a second screen for
[Elite Dangerous](https://www.elitedangerous.com/).

E.D.N.A. reads the game's Player Journal and status files while you play and
shows what matters right now. It runs on Linux, Windows, macOS, Android, iOS
and in the browser. One instance runs next to the game as the server. Phones,
tablets and other computers on the same network pair with it and show the
same data.

## What it does

- **Ship, SRV and on foot:** fuel, hull, cargo, modules and loadout, with ship
  controls that send key presses to the game from a second device.
- **Navigation:** the plotted route with fuel stars, a system map with body
  values, a galaxy map of where you are and have been, and bookmarks.
- **Exploration:** a survey guide (honk, scan, map, sample) that shows what is still worth doing and flags [astronomical curiosities](doc/astronomical-curiosities.md) in the current system.
- **Activities:** missions, mining, cargo selling prices, materials and the
  locker, bounty hunting grounds, Powerplay, colonisation, fleet carrier,
  crimes and earnings for the session.
- **Commander:** ranks, reputation, engineers and statistics, plus comms with
  look-ups of other commanders.
- **Hostile commanders:** commanders who attacked you on purpose, as told by
  your journal, with a short warning while one is in your system. You can
  clear the list at any time; it is never uploaded.
- **News:** Galnet, Frontier's news, dev logs and update notes, local news
  and community goals.
- **Codex:** ships, modules, engineering, engineers, materials, on-foot
  items, commodities, the entries of the in-game codex, the terms of the
  galaxy and ranks. Ship and module stats and blueprints (with the materials
  you have) come from EDCD's coriolis-data, the lists from EDCD's FDevIDs;
  on-foot engineering, technology brokers, where things are found and German
  names from [EDEngineer](https://github.com/msarilar/EDEngineer); the
  codex entries from the [Canonn](https://canonn.science) codex reference,
  marked where your journal says you logged them, with what Vista Genomics
  paid. Every entry links to the
  [Elite Dangerous Wiki](https://elite-dangerous.fandom.com) for the latest,
  as do your ship, system and Powerplay power right now.
- **Emergencies:** one tap to reach the Fuel Rats or the Hull Seals, with your
  position ready to paste.
- **Sharing (opt-in):** uploads to EDDN, EDSM and Inara. Nothing is uploaded
  unless the API key belongs to the commander in your journal.
- **AI assistants (opt-in, server only):** a read-only MCP server on this
  computer, so that an assistant such as Claude can answer questions about
  your game. See [doc/mcp.md](doc/mcp.md).

E.D.N.A. gets its data from the game, the Frontier Companion API and
community services: [EDSM](https://www.edsm.net), [Inara](https://inara.cz),
[EDDN](https://github.com/EDCD/EDDN), [Spansh](https://spansh.co.uk) and
I.N.T.R.A. It follows each service's rules (see [doc/](doc/)) and credits
everyone it builds on (see [assets/CREDITS.txt](assets/CREDITS.txt) and the
app's third-party page).

Icons from [ICARUS Terminal](https://github.com/iaincollins/icarus) by Iain
Collins (ISC licence), some of them based on the icons of the game; see
[doc/icarus.md](doc/icarus.md). E.D.N.A.'s MIT licence does not cover them.

E.D.N.A. was created using assets and imagery from Elite Dangerous, with the
permission of Frontier Developments plc, for non-commercial purposes. It is
not endorsed by nor reflects the views or opinions of Frontier Developments
and no employee of Frontier Developments was involved in the making of it.

## Building

```sh
flutter pub get
flutter run        # or: make linux, make webclient
flutter test
```

## Android

From 0.18.0 on, the APKs of the releases are signed with the release key of
E.D.N.A., whose certificate has this SHA-256 fingerprint:

```
90:3D:02:39:E9:97:89:53:AC:BE:B4:9E:A3:48:EE:C6:E5:4F:D8:C4:09:EA:1B:37:75:D6:BF:17:B1:FF:79:5C
```

Check a download with `apksigner verify --print-certs edna-android-….apk`.
Earlier APKs were signed with a key of their build only: uninstall such a
version before installing 0.18.0 or later.

## Links

- [Elite Dangerous Player Journal](https://elite-journal.readthedocs.io/en/latest/)
- [E:D API Findings](https://gist.github.com/corenting/b6ac5cf8f446f54856e08b6e287fe835)
