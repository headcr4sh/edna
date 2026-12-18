/// USB identity shared by the LampArray and QLink interfaces.
bool isDarkMount(String uevent) =>
    uevent.toUpperCase().contains('HID_ID=0003:0000373F:00000001');

/// The colour scheme supplied with Dark Mount Setup, resolved once to HID
/// lamp IDs. These are colour assignments, not rows or physical positions.
final darkMountDefaultColours = Map<int, int>.unmodifiable({
  for (var id = 0; id <= 200; id++)
    id: switch (id) {
      >= 1 && <= 21 => 0xff0000, // Top edge
      >= 26 && <= 41 => 0xff2222, // Function row
      67 || 87 || 88 || 89 => 0xffffff, // WASD
      >= 59 && <= 62 ||
      65 ||
      >= 79 && <= 81 ||
      86 ||
      98 ||
      101 ||
      112 ||
      113 ||
      >= 116 && <= 118 ||
      >= 120 && <= 126 ||
      166 ||
      192 => 0xffff22, // Modifiers and navigation
      >= 46 && <= 58 ||
      >= 66 && <= 78 ||
      >= 90 && <= 97 ||
      >= 102 && <= 111 ||
      119 ||
      151 ||
      >= 167 && <= 169 ||
      >= 172 && <= 175 ||
      >= 178 && <= 180 ||
      >= 185 && <= 187 ||
      190 ||
      191 => 0x4444ff, // Characters and numpad
      45 ||
      64 ||
      83 ||
      85 ||
      100 ||
      115 ||
      >= 128 && <= 150 ||
      170 ||
      176 ||
      181 ||
      183 ||
      188 ||
      >= 193 => 0x442000, // Lower edge
      _ => 0,
    },
});

/// Standard 16-colour EGA palette, plus the non-EGA colours in the layout.
const darkMountDefaultPalette = [
  0x000000,
  0x0000aa,
  0x00aa00,
  0x00aaaa,
  0xaa0000,
  0xaa00aa,
  0xaa5500,
  0xaaaaaa,
  0x555555,
  0x5555ff,
  0x55ff55,
  0x55ffff,
  0xff5555,
  0xff55ff,
  0xffff55,
  0xffffff,
  0xff2222,
  0xffff22,
  0x4444ff,
  0xff0000,
  0x442000,
];
