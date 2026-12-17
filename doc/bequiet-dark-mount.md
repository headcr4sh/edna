# be quiet! Dark Mount (LampArray and display keys)

The edge LEDs on the [be quiet!](https://www.bequiet.com) Dark Mount
keyboard and its numpad pulse blue during hyperspace jumps and red in
danger. The keys keep their individual colours throughout. The eight
display keys above the numpad show fixed icons and can trigger game actions.

On a Linux server instance, open **Preferences → Hardware → be quiet!**
and enable **Connect to Elite Dangerous** for lighting. **Key assignments**
controls the eight display keys independently. Close IO Center
before connecting. E.D.N.A. talks to the keyboard locally over USB.

## Set up the keyboard

E.D.N.A. draws the Dark Mount (USB `373f:0001`) using the lamp IDs mapped
by **Dark Mount Setup**. The keyboard reports its physical and visual layout
separately from the LED coordinates. The diagram shows US ANSI, DE ISO,
UK ISO or FR ISO independently of the active OS input language. If detection
fails, choose the variant next to the LED count. E.D.N.A. remembers this
fallback. Changing the diagram keeps colours assigned to the same lamp IDs.
Choose a colour from the palette
below the keyboard and click a key or a circular edge LED.
Hover for the lamp ID and current RGB value.

- The palette starts with the 16 EGA colours and the additional shades in
  the default layout. Use **Add colour** to enter a hex value or mix a
  colour with the RGB sliders. Removing a colour leaves its LEDs unchanged.
- **Reset LED colours** restores the layout and keeps your palette. E.D.N.A.
  remembers changes in its preferences. The default assigns white to WASD,
  red to the function row, yellow to modifiers and navigation, blue to
  characters and a separate pattern to the frame. The layout is built in.
- **Preview danger** and **Preview jump** show the same effect on
  the keyboard and in the diagram. Colour editing and reset are disabled
  until the preview fades out. Starting either preview ends the other.
  Stop the preview or leave the tab to resume the current game lighting.
  A real danger alert always takes priority.
- **Key assignments** is optional. While off, the eight display keys
  above the numpad appear grey in the diagram. Layout detection
  still works without reading or writing any display key, icon or binding.
  The keyboard stores the icons and key assignments. They remain active
  after you turn the option off or close E.D.N.A., even outside the game.

## Lights: HID LampArray

According to [OverMount](https://github.com/kosherplay-betatester/overmount),
the Dark Mount's lights are a standard HID **LampArray** (usage page `0x59`,
"Lighting and Illumination", which Windows calls *Dynamic Lighting*).
Of the 201 addresses, 64 belong to the keyboard frame and 32 to the
numpad frame. The remaining 105 include an ISO-only position (lamp 151).
ANSI has 104 physical keys with the numpad attached.
E.D.N.A. filters by USB model before probing any lamps.

- The HID report descriptor (`/sys/class/hidraw/hidraw*/device/report_descriptor`)
  says where the fields of each report are (`lib/input/hid_descriptor.dart`).
  The device must have the attributes, attributes request and response,
  multi-update and control reports. The range update report is used where
  the device has one.
- A background isolate owns the LampArray device handles. It asks each
  lamp for its position, purposes, levels and whether it can be set.
  The Dark Mount can report all lamps as accents and place keys on a
  sparse grid. E.D.N.A. uses the lamp IDs for the two LED
  frames and draws staggered key rows using the detected layout. The
  152-lamp layout uses the main module only. Reported X positions determine
  the side of the numpad. Other lamp counts use the HID positions and
  purpose flags directly.
- [HID Usage Tables 1.7, sections 26.8–26.11](https://www.usb.org/sites/default/files/hut1_7.pdf#page=342)
  provide no way to read each lamp's current RGB value. E.D.N.A. applies
  its saved layout on connection, after effects and on shutdown. Closing
  the HID handle in host mode leaves that frame active until another
  program changes the lighting or the keyboard loses power.
- Each edge LED fades from its saved colour to black before pulsing
  between black and the effect colour. Each pulse takes one second.
  When the effect ends, the LEDs fade through black back to their own
  colours. Switching effects also passes through black. Each full fade
  takes 200 ms at up to 50 frames per second. Only changed LEDs are sent,
  eight to a multi-update report as the descriptor allows, with the
  device's minimum update interval between updates.

## Layout detection and display keys

On each new LampArray connection E.D.N.A. matches the USB identity to the
vendor interface and requests `Keyboard.GetLayout` (`07/01`, no payload).
It opens a short session for that read and closes it immediately.
It never requests control from an active client. The layout reply contains one byte for the shape
and one for the key legends. See [OverMount's keyboard protocol](https://github.com/kosherplay-betatester/overmount/blob/main/docs/QLINK_KEYBOARD.md#1-keyboard-feature-7)
and [darkmount-linux-oss](https://github.com/RJCogburn/darkmount-linux-oss/blob/main/crates/core/src/darkmount/device.rs).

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
  A separate isolate handles QLink, including `Root.KeepAlive` (`01/03`)
  during image preparation and transfer. E.D.N.A. sends
  `Root.CloseSession` (`01/02`) as soon as the update finishes.
- The display keys are `0x6d` to `0x74`, left to right, top row first.
  For each key E.D.N.A. follows **Dark Mount Setup**. It checks the picture,
  uploads it if needed and compares the full `Bindings.GetBinding` (`11/06`)
  result with the desired [binding](https://github.com/kosherplay-betatester/overmount/blob/main/docs/QLINK_KEYBOARD.md#L261-L270).
  Only an exact match skips `Bindings.SetBinding` (`11/02`). A missing
  binding (status 5 on read) also needs a write.
- Keyboard shortcuts use `[key][00][01][modifiers][USB keyboard usage]`.
  The [modifier mask](https://github.com/kosherplay-betatester/overmount/blob/main/docs/QLINK_KEYBOARD.md#L304-L305)
  uses bits 0–3 for left Ctrl, Shift, Alt and Win, and bits 4–7 for
  their right counterparts. For example, B3 sending Left Shift + J is
  `6f 00 01 02 0d` in hexadecimal.
  **Nothing** uses `[key][00][00]`. After programming the keys, E.D.N.A.
  checks `Bindings.GetConfig` (`11/04`) and enables custom mappings with
  `Bindings.SetConfig` (`11/05`, data `01`) if necessary.
- A rejected write leaves the other keys available. Failed transfers retry
  with increasing delays from 5 to 80 seconds.
- A key's picture is `NumpadModule.SetImage` (`20/02`): `[key u16][offset
  u32][data]`. The first request carries the nine-byte device header
  `[size u32][width u16][height u16][03]`. The remaining requests carry
  up to 1024 bytes each of a 120 by 120 JPEG, turned a quarter clockwise
  to match the display orientation. Each piece is acknowledged before the
  next is sent.

### What the keys show

Each assigned key shows an orange icon in a square. Click a display key
above the numpad in the keyboard diagram to change its assignment.
The menu shows the first supported game binding, checking primary before
secondary. In **Options → Controls** in Elite Dangerous, assign a key
on its own or with any combination of Shift, Ctrl, Alt and Win. Left
and right modifiers are distinct. Actions with no supported shortcut are
greyed out, including combinations that require a mouse or joystick.

The keyboard sends the assigned keystroke directly. E.D.N.A. watches the
game's bindings file and updates affected keys without uploading their
pictures again. If a previously assigned action loses its keyboard
binding, the key stops sending input until a usable binding is available.
E.D.N.A. waits for the game preset to load before programming any keys.

| Key | Pressing triggers |
|---|---|
| Landing gear | `LandingGearToggle` |
| Cargo scoop | `ToggleCargoScoop` |
| Hardpoints | `DeployHardpointToggle` |
| Flight assist | `ToggleFlightAssist` |
| Ship lights | `ShipSpotLightToggle` |
| Night vision | `NightVisionToggle` |
| Supercruise | `Supercruise` |
| Frame Shift Drive | `HyperSuperCombination` |
| Hyperspace jump | `Hyperspace` |
| Target next system in route | `TargetNextRouteSystem` |
| Galaxy Map | `GalaxyMapOpen` |
| System Map | `SystemMapOpen` |
| Full Spectrum System Scanner | `ExplorationFSSEnter` |
| Toggle orbit lines | `OrbitLinesToggle` |
| Switch cockpit mode | `PlayerHUDModeToggle` |
| Target highest threat | `SelectHighestThreat` |
| Heat Sink Launcher | `DeployHeatSink` |
| Chaff Launcher | `FireChaffLauncher` |
| Shield Cell Bank | `UseShieldCell` |

The defaults are the first seven actions followed by an unassigned key.
**Nothing** clears the assignment. An empty display is marked with a plus
in the diagram and stays blank on the device.

### Flash memory

The keyboard keeps pictures in flash. E.D.N.A. uses the image identifier
format of **Dark Mount Setup**. Immediately after JPEG SOI comes a JPEG
comment (`FF FE 00 10`) containing ASCII `darkmount`, version byte `01`
and the big-endian CRC32 of the entire original JPEG, including SOI.

On connection and when an assignment changes, E.D.N.A. checks the affected
keys with `NumpadModule.GetImage` (`20/03`, little-endian key u16, offset u32,
length u32). Offset zero returns only the nine-byte device header. If it
matches, E.D.N.A. reads the first 20 JPEG bytes at offset nine. Matching
identifiers skip the upload. A short read aborts the comparison. The check
identifies the image without verifying the rest of the stored bytes.
After a failed upload, E.D.N.A. retries that image in full while the app
is running because the first chunk may already contain the new identifier.

Icons without the identifier need one initial update. If another program
replaces an icon, E.D.N.A. detects it on the next connection. The comparison
runs independently of key bindings. Changes to ship status, HUD colour or
language never trigger an upload.

## Access

The device files belong to root. Where the desktop does not give the user
access, the preferences show a udev rule for the keyboard's USB vendor and
product ID, as for QMK:

```
KERNEL=="hidraw*", SUBSYSTEM=="hidraw", ATTRS{idVendor}=="373f", ATTRS{idProduct}=="0001", TAG+="uaccess"
```

## Gaps

- Automated tests simulate the LampArray and QLink reports. Firmware may
  vary in how it handles `Root.KeepAlive` during transfers.
- Firmware before 1.29 had displays of 140 by 140 pixels (per
  [ChrisJefferson/darkmount](https://github.com/ChrisJefferson/darkmount)).
  E.D.N.A. sends 120 by 120.
- The media dock's display (320 by 240) and the Light Mount's lack of
  display keys are not handled beyond the lights.
- Linux only. Windows lights LampArray devices itself (Dynamic Lighting);
  the display keys would need HID through `hid.dll`.
