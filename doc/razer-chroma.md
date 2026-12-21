# Razer Chroma

E.D.N.A. can light the player's Razer devices in the colour of the HUD,
flash them red in danger (as the buttons of the X52) and let them breathe in
the colours of the hyperspace tunnel during a jump. It is off by default and
only runs on a server instance. Turn it on in **Preferences → Hardware →
Razer Chroma**; each device (Linux) or kind of devices (Windows) can be left
alone there.

Nothing leaves the computer: both ways below are local.

## Linux: the OpenRazer driver

[OpenRazer](https://openrazer.github.io) (GPL-2.0, The OpenRazer
contributors) is a kernel driver the player installs. E.D.N.A. writes the
files it offers under `/sys/bus/hid/drivers/razer*/` (`lib/input/razer_sysfs.dart`);
it uses no code of OpenRazer and does not need its daemon.

- Each device directory with a `*matrix_effect_static` file is lit, in every
  zone it has (no prefix, `logo_`, `scroll_`, `left_`, `right_`,
  `backlight_`, …). The `charging_`, `fast_charging_` and `fully_charged_`
  zones of charging docks are left alone.
- `matrix_effect_static` takes 3 bytes, red, green, blue.
  `matrix_effect_breath` takes 6 bytes for two colours or 3 for one; where a
  device refuses both, it shows the first colour.
- The interfaces of one device share its `device_serial`: it is listed and
  lit once. Name and serial are read once per interface, not at every scan.
- The files belong to the group `plugdev`. Flatpak mounts
  `/sys` read-only, so its manifest asks for `--filesystem=/sys/devices`,
  where the links under `/sys/bus` lead.
- The lighting before cannot be read back: when turned off, the devices keep
  the colour of the HUD.

## Windows: the Chroma SDK of Razer Synapse

Razer Synapse serves the Chroma SDK's REST API on this computer, at
`http://localhost:54235/razer/chromasdk`
([documentation](https://assets.razerzone.com/dev_portal/REST/html/index.html)).
Its sample code is MIT licensed (Razer, Inc.); E.D.N.A. uses none of it, only
the API (`lib/input/razer_chroma_sdk.dart`):

| Request | What for |
|---|---|
| `POST /razer/chromasdk` | opens a session with the app's title, description, author and contact (<https://github.com/headcr4sh/edna>), all device kinds and the category `application`; the answer's `uri` is the session |
| `PUT {uri}/heartbeat` | every second, as the documentation asks; Synapse closes a session after 15 seconds without |
| `PUT {uri}/{kind}` | `{"effect":"CHROMA_STATIC","param":{"color":…}}`, the colour in blue, green, red order; kinds `keyboard`, `mouse`, `headset`, `mousepad`, `keypad`, `chromalink` |
| `DELETE {uri}` | closes the session when turned off or at exit: Synapse gives the devices their own lighting back |

- The SDK lights all devices of a kind together and tells neither which
  devices nor which kinds are connected: the preferences list all kinds.
- It has no breathing in two colours: E.D.N.A. sends the frames itself, ten a
  second at most, and only those that changed.
- A kind with no device connected answers with an error code; that is
  expected and not shown.
- Without Synapse (or its Chroma Connect module) nothing answers: E.D.N.A.
  says so in the preferences and asks again every 5 seconds.

## Gaps

- The Windows path is tested against a fake of the API only, not against
  Synapse itself.
- No macOS: neither Synapse's Chroma SDK nor OpenRazer runs there.
