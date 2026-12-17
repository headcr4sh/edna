# QMK keyboards (VIA)

E.D.N.A. can light keyboards with the [QMK firmware](https://qmk.fm) in the
colour of the HUD, flash them red in danger (as the buttons of the X52 and
the Razer devices) and let them breathe in the colours of the hyperspace
tunnel during a jump. It is off by default, only runs on a server instance
and only on Linux. Turn it on in **Preferences → Hardware → QMK**; each light
group of each keyboard can be left alone there.

Nothing leaves the computer: E.D.N.A. talks to the keyboard over USB, as the
[VIA](https://caniusevia.com) configurator does.

## Which keyboards

Those whose QMK firmware was built with VIA turned on (`VIA_ENABLE = yes`),
as most keyboards sold "with VIA support" are, speaking VIA protocol 12 or
later (QMK 0.19, 2022, and newer). No list of models: E.D.N.A. asks each
keyboard what it has.

Keyboards with VIA turned off, with older firmware, or with Vial, are not
found. Flashing other firmware is up to the player; E.D.N.A. never asks for
it.

## The protocol

QMK defines it in `quantum/via.h` and `quantum/via.c` (GPL-2.0-or-later,
the QMK contributors); E.D.N.A. uses none of that code, only the protocol
(`lib/input/qmk_via.dart`).

- The keyboard has a second HID interface with usage page `0xFF60`, usage
  `0x61` (QMK's raw HID). E.D.N.A. finds it by the report descriptor in
  `/sys/class/hidraw/hidraw*/device/report_descriptor` and writes its device
  file `/dev/hidraw*`. Reports are 32 bytes each way.
- `0x01` (get protocol version) is asked first: below 12, the keyboard is
  left alone.
- `0x08` (get value) asks each channel for its brightness: the keyboard
  answers `0xFF` for what it does not have. The channels are 1 Backlight, 2
  RGB Light ("Underglow" in VIA), 3 RGB Matrix and 5 LED Matrix. The
  effect and colour are read too, to set them again later.
- `0x07` (set value) sets value 2 (effect), 4 (hue and saturation, 0 to 255)
  and 1 (brightness, 0 to 255): the effect to solid colour (no breathing for
  the Backlight) once, then colour and brightness, only what changed.
  Backlight and LED Matrix have one colour: only their brightness follows
  the colour's brightness.
- `0x09` (save) is **never** sent: what E.D.N.A. sets lives in the
  keyboard's memory only, not in its EEPROM.

## How it behaves

- Calm: the HUD colour. Danger: red and dark every half second. A jump:
  E.D.N.A. lets the lights breathe in the two colours of the tunnel, ten
  frames a second at most, only those that changed (VIA has no breathing
  in two colours).
- The colour is turned into QMK's HSV; QMK turns it back into the LEDs' RGB,
  so it may look a little off on some keyboards.
- When a group is turned off in the preferences, when the lighting is
  turned off, or when E.D.N.A. ends, each group gets the effect, colour and
  brightness it had before. Unplugged, the keyboard has its own lighting
  back anyway.
- Keyboards are looked for every 5 seconds; each one is asked once while
  plugged in. Two of a kind without serial numbers are told apart by
  `#2`, `#3`, in the order the kernel lists them.
- While the VIA app (or another tool) is open, both may set the lights: the
  last one wins.

## Access

The device files belong to root. Most desktops give the user at the
computer access (the `uaccess` tag of systemd) to keyboards they know;
where not, the preferences show a udev rule for the keyboard's USB vendor
and product ID:

```
KERNEL=="hidraw*", SUBSYSTEM=="hidraw", ATTRS{idVendor}=="5436", ATTRS{idProduct}=="6060", TAG+="uaccess"
```

The Flatpak sees `/dev` (`--device=all`); the rule is set up on the host.

## Gaps

- Linux only. Windows would need HID through `hid.dll`; macOS through
  IOKit.
- Tested against a Tokyo60 (Backlight, RGB Light) and a fake of the
  protocol; RGB Matrix and LED Matrix keyboards against the fake only.
- Older VIA (protocol 9 to 11, other value IDs) and Vial are not
  supported.
