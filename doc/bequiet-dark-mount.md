# be quiet! Dark Mount (LampArray and display keys)

E.D.N.A. can light the Dark Mount keyboard of [be quiet!](https://www.bequiet.com)
in the colour of the HUD and let it breathe in the colours of the
hyperspace tunnel during a jump, as it does Razer devices and QMK keyboards.
In danger, the keys keep their colour and a red light runs around the edge
of the keyboard and the numpad instead of flashing everything. The eight
display keys above the numpad can show the state of the ship and trigger it
in the game.

Both are off by default, only run on a server instance and only on Linux.
Turn them on in **Preferences → Hardware → be quiet!**. Nothing leaves the
computer: E.D.N.A. talks to the keyboard over USB.

> **Not yet tried on the keyboard itself.** All of this is written from
> what the community found out (see below) and tested against fakes of the
> protocols. Reports from owners are welcome.

The tab can be used without a keyboard. It shows the display keys as
E.D.N.A. paints them, from the game's status file, and a preview of the
light running round in danger.

## Lights: HID LampArray

According to [OverMount](https://github.com/kosherplay-betatester/overmount),
the Dark Mount's lights are a standard HID **LampArray** (usage page `0x59`,
"Lighting and Illumination", which Windows calls *Dynamic Lighting*): 105
lamps for keys, 64 around the keyboard and 32 around the numpad. So
`lib/input/lamp_array.dart` lights any LampArray device, not only the
Dark Mount. It keeps no list of models. Each device is asked:

- The HID report descriptor (`/sys/class/hidraw/hidraw*/device/report_descriptor`)
  says where the fields of each report are (`lib/input/hid_descriptor.dart`).
  The device must have the attributes, attributes request and response,
  multi-update and control reports. The range update report is used where
  the device has one.
- Each lamp is asked for its position, purposes, levels and whether it can
  be set. Lamps whose purposes do not include *control* (keys and buttons)
  are the **edge**. Their place on the way round is their angle around
  the middle of the edge lamps.
- `AutonomousMode` is turned off before the first update and on again when
  a device is turned off in the preferences, the lighting is turned off,
  or E.D.N.A. ends. The device then lights itself as before. Nothing is
  saved on it.
- Calm: every lamp in the HUD colour, sent as one range update. A jump:
  E.D.N.A. lets the lamps breathe, ten frames a second at most. Danger:
  20 frames a second, a bright head and a fading red tail run clockwise
  around the edge once every 1.2 s. The rest of the edge glows dim red and
  the keys keep the HUD colour. Only lamps whose colour changed are sent,
  eight to a multi-update report as the descriptor allows, with the
  device's minimum update interval between updates.
- A LampArray device without edge lamps flashes red and dark in danger,
  as the other devices do.

## Display keys: QLink

The display keys are not part of the LampArray. They are reached through
the keyboard's vendor interface (USB `373f:0001`, interface 2, usage page
`0xFF00`). E.D.N.A. speaks the protocol of be quiet!'s IO Center, "QLink",
as the community found it out. The facts come from
[OnyxIO](https://github.com/Moepchi/OnyxIO)'s `PROTOCOL.md` and from
[darkmount-linux-oss](https://github.com/RJCogburn/darkmount-linux-oss)
(both MIT). No code of either is used (`lib/input/dark_mount.dart`).

- Reports of 64 bytes, no report number: `[length][sequence][session]`,
  up to 59 bytes of the message, CRC-16/MODBUS over bytes 0 to 61
  (little-endian). The length is 2 + the bytes of the message in that
  report. Bit 7 of the sequence says another report follows.
- Messages are `[status][request][feature][command][data…]`. Answers have
  the request's number, notices have 0.
- `Root.OpenSession` (`01/01`, data `34 12 00 00 01`, a desktop client)
  gives the session, whether it is active and its timeout. Only one session
  is active: while IO Center has the keyboard, E.D.N.A. says so and waits.
  `Root.KeepAlive` (`01/03`) is sent every second.
- `NumpadModule.GetState` (`20/01`) says whether the numpad is attached.
- The display keys are `0x6d` to `0x74`, left to right, top row first.
  `Bindings.GetBinding` (`11/06`) reads what each did; E.D.N.A. keeps that
  in its preferences **before** setting `Bindings.SetBinding` (`11/02`) to
  *Disable* (`00 00`). The keyboard then sends nothing to the computer, but
  still reports the press. The kept bindings are set again when the display
  keys are turned off in the preferences. If E.D.N.A. ended without that,
  they stay kept until it is.
- `Macros.StartRecording` (`12/09`, `08 09 0b`) makes the keyboard report
  presses (`Bindings.ActionFired`, `11/02`). It reports *every* key while
  recording. E.D.N.A. reads the display keys only, drops everything else
  at once and logs nothing. `Macros.StopRecording` (`12/0a`) ends it.
- A key's picture is `NumpadModule.SetImage` (`20/02`): `[key u16][offset
  u32][up to 248 bytes]` of a stream of `[size u32][width u16][height u16]
  [03]` and a JPEG of 120 by 120 pixels, turned a quarter clockwise. The
  displays are mounted turned a quarter the other way. Each piece is
  answered before the next is sent.

### What the keys show

Each key shows one state of the ship from the game's status file. Most can
also be pressed to trigger the matching action through the player's own key
bindings (`EdnaActions`, as the ship controls page does):

| Key | State (Status.json) | Pressing triggers |
|---|---|---|
| Landing gear | `LandingGearDown` | `LandingGearToggle` |
| Cargo scoop | `CargoScoopDeployed` | `ToggleCargoScoop` |
| Hardpoints | `HardpointsDeployed` | `DeployHardpointToggle` |
| Flight assist | not `FlightAssistOff` | `ToggleFlightAssist` |
| Ship lights | `LightsOn` | `ShipSpotLightToggle` |
| Night vision | `NightVision` | `NightVisionToggle` |
| Supercruise | `Supercruise` | `Supercruise` |
| Mass lock | `FsdMassLocked` | — |
| Silent running | `SilentRunning` | — |
| Shields | `ShieldsUp` | — |

The first eight are the default, in that order. Tap a key in the
preferences to choose another. While the game writes no status, the keys
show a dash rather than a guess.

### Flash memory

The keyboard keeps the pictures in its flash memory, and each one written
wears it a little. E.D.N.A. sends a key's picture only when what it shows
changes, after the state has stayed for 0.3 s, and once for each key when it
takes the keyboard. Their pictures are not set back when E.D.N.A. lets go:
IO Center sets its own again.

## Access

The device files belong to root. Where the desktop does not give the user
access, the preferences show a udev rule for the keyboard's USB vendor and
product ID, as for QMK:

```
KERNEL=="hidraw*", SUBSYSTEM=="hidraw", ATTRS{idVendor}=="373f", ATTRS{idProduct}=="0001", TAG+="uaccess"
```

## Gaps

- Not tried on a Dark Mount. Untested assumptions: that the edge lamps have
  no *control* purpose, that `Root.KeepAlive` keeps the session, and that
  `ActionFired` comes as OnyxIO describes on Linux.
- Firmware before 1.29 had displays of 140 by 140 pixels (per
  [ChrisJefferson/darkmount](https://github.com/ChrisJefferson/darkmount)).
  E.D.N.A. sends 120 by 120.
- The media dock's display (320 by 240) and the Light Mount's lack of
  display keys are not handled beyond the lights.
- Linux only. Windows lights LampArray devices itself (Dynamic Lighting);
  the display keys would need HID through `hid.dll`.
