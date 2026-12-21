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
- **Camera Suite** groups screenshots by day. Open the gallery from the screenshot notification, then right-click or long-press a photo to copy or delete it. Paired clients also offer the game's camera controls.
- **Activities:** missions, mining, cargo selling prices, materials and the
  locker, bounty hunting grounds, Powerplay, colonisation, fleet carrier and
  crimes.
- **Commander:** earnings for the session, ranks, reputation, engineers and
  statistics, plus comms with
  look-ups of other commanders.
- **Hostile commanders:** commanders who attacked you on purpose, as told by
  your journal, with a short warning while one is in your system. Comms lists
  your friends as the game reports them, online or not, and the commanders
  around you, marking the hostile ones. You can clear a
  commander at any time; nothing of it is uploaded.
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
- **Telemetry (opt-in, server only):** logs and an `edna.info` metric for an
  [OpenTelemetry](https://opentelemetry.io) collector of your own, over
  OTLP/HTTP. See [doc/opentelemetry.md](doc/opentelemetry.md).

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

## Screenshots

On the game PC, **Preferences > Camera Suite** offers PNG, JPEG and WebP. PNG and the default WebP mode are lossless. JPEG and lossy WebP have independent quality controls. Automatic conversion is off by default and only processes new journal events. **Convert now** checks the existing BMPs against the journal history, matching by filename, capture time and reported dimensions. It skips unrelated files and existing destinations.

The converted photo keeps the BMP's modification time. Names such as `2026-12-14T101639-Phroea_Phio_RM-U_b20-1.png` use the journal time in UTC and the body name, falling back to the system or original filename. Additional captures in the same second at the same location get a numeric suffix. By default, successful conversion moves the BMP into `originals`, outside the gallery.

Conversion embeds [XMP metadata](https://developer.adobe.com/xmp/docs/xmp-specifications/) in PNG, JPEG and WebP files. This includes the original filename and UTC capture time, plus the commander name, system, system address and body when available in the journal. **Sharing the file also shares these details.** The gallery reads them directly from the photo, even after a rename. If the capture time is missing, it uses the timestamp in the filename or the file's modification time.

On the game PC, drag a gallery thumbnail or an open photo into another application to share the original file, including its metadata. When zoomed in, dragging pans the photo. Right-click a photo and choose **Open containing folder** to find it in your file manager.

**Copy** puts only the pixels on the clipboard, at full resolution on the game PC or up to 1920 pixels wide on a paired device. Confirming **Delete** removes the selected file on the game PC. Archived BMPs remain untouched. Screenshot notifications can be muted under **Comms > Feed**.

## Building

```sh
flutter pub get
flutter run        # or: make linux, make webclient
flutter test
```

A build of your own has no Frontier client id: enter one under **Preferences >
Frontier > Frontier Login** (register it at
<https://auth.frontierstore.net/client/signup> with the redirect URIs
`https://localhost:7500/oauth/callback` to
`https://localhost:7510/oauth/callback` and `edna://oauth/callback`, see
[doc/frontier.md](doc/frontier.md)), or build it in with
`--dart-define=EDNA_FRONTIER_CLIENT_ID=<uuid>`. Likewise, it has no generic
Inara key for read-only questions: enter one under **Preferences > Inara >
Inara Application**, or build it in with
`--dart-define=EDNA_INARA_GENERIC_API_KEY=<key>` (see
[doc/inara-cz.md](doc/inara-cz.md)).

## Linux

The Flatpak, with updates, from the repository of the website (rebuilt from
the latest release whenever the website is published, see
`tool/flatpak_repo.sh`):

```sh
flatpak install https://headcr4sh.github.io/edna/repo/edna.flatpakref
```

`https://headcr4sh.github.io/edna/repo/edna.flatpakrepo` adds just the
repository. The runtime comes from Flathub.

E.D.N.A. runs once per desktop session: starting it again (from the
launcher or with `edna` in a terminal) brings the running window to the
front. The .deb and .rpm install the `edna` command. A Flatpak can only put
its ID on the `PATH` (`com.cathive.edna`, from
`~/.local/share/flatpak/exports/bin` or `/var/lib/flatpak/exports/bin`); to
get a short name, link it:

```sh
ln -s ~/.local/share/flatpak/exports/bin/com.cathive.edna ~/.local/bin/edna
```

A server instance can control the display and the button lights of a
Saitek/Logitech X52 or X52 Pro (Preferences > Hardware; Linux only). The .deb
and .rpm bring the udev rule it needs; with the Flatpak, add it yourself:
the preferences show how.

It can also light Razer devices in the colour of the HUD, red in danger and
in the colours of hyperspace during a jump (Preferences > Hardware > Razer
Chroma; Linux and Windows, see [doc/razer-chroma.md](doc/razer-chroma.md)).
On Linux this needs the kernel driver of
[OpenRazer](https://openrazer.github.io), not its daemon, and the user in the
group `plugdev`; the Flatpak sees the driver's files read-only and cannot. On
Windows it needs Razer Synapse with Chroma Connect.

Keyboards with QMK and VIA turned on in their firmware are lit the same way,
each light group (backlight, underglow, RGB or LED matrix) on its own
(Preferences > Hardware > QMK; Linux only, see
[doc/qmk-via.md](doc/qmk-via.md)). Nothing is saved on the keyboard: it gets
its own lighting back when E.D.N.A. lets it go.

The edges of the be quiet! Dark Mount and its numpad pulse blue in
hyperspace and red in danger. The keys keep their colours.
Assign colours to individual key and edge LEDs on the
keyboard diagram. Your layout returns after effects and remains on the
keyboard when E.D.N.A. closes.
On Linux, enable **Key assignments** in **Preferences > Hardware > be quiet!**
to assign game actions to the eight display keys above the numpad in the
diagram. Assign a key in the game's controls, optionally combined with
Shift, Ctrl, Alt or Win. The keyboard sends the shortcut directly and
keeps the assignment after E.D.N.A. closes.
See the [Dark Mount guide](doc/bequiet-dark-mount.md).
Tested with simulated devices.

Screenshot conversion needs write access to the game's pictures folder. For a Flatpak with a custom Steam library, grant access to just that directory using a [Flatpak filesystem override](https://docs.flatpak.org/en/latest/sandbox-permissions.html#filesystem-access). Replace `/path/to/SteamLibrary` with the library containing the Proton prefix and restart EDNA.

```sh
flatpak override --user --filesystem="/path/to/SteamLibrary/steamapps/compatdata/359320/pfx/drive_c/users/steamuser/Pictures/Frontier Developments/Elite Dangerous" com.cathive.edna
```

For hotkeys, macro pads and scripts:

```sh
edna --page galaxy_map      # show a page, starting E.D.N.A. if needed
edna --quit                 # end the running E.D.N.A.
gapplication action com.cathive.edna show-page "'missions'"
gapplication action com.cathive.edna toggle-fullscreen
```

The pages are those of `lib/nav_structure.dart`, plus `preferences` and
`help_about`.

The Flatpak keeps running when its window is closed, if the desktop allows
it: it asks once (the Background portal). Start it again to show the
window; quit it with `--quit` or from the desktop's list of background apps.

Shell extensions, panels and scripts can read the state of the game on the
session bus, read only, from `com.cathive.edna.GameState`
(`/com/cathive/edna/GameState`, interface `com.cathive.edna.GameState1`):
the properties `Running`, `Commander`, `StarSystem`, `Body`, `Flags` and
`State` (JSON), with change signals, and the methods `GetData` and
`GetJournalEvent`, see `lib/desktop/desktop_bus.dart`.

```sh
busctl --user get-property com.cathive.edna.GameState \
  /com/cathive/edna/GameState com.cathive.edna.GameState1 StarSystem
```

## Windows

Download `edna-windows-x64-….msi` from the latest release and open it: it
installs E.D.N.A. in `Program Files\EDNA` with an entry in the Start
menu. A newer installer replaces the installed version; uninstalling (Settings
> Apps) leaves the data of E.D.N.A. in `%LOCALAPPDATA%\edna` alone. The
installer is not signed, so Windows SmartScreen asks first: "More info", then
"Run anyway". The `.zip` of the release is the same program, to unpack
anywhere and start `edna.exe` from.

If E.D.N.A. does not start, `%LOCALAPPDATA%\edna\startup.log` tells what it did
until then. Started from a command prompt, `edna.exe` prints its log there as
well.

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
