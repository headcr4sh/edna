/// Schematic Dark Mount (373f:0001) positions in units of one key pitch.
/// The IDs come from Dark Mount Setup. Key shapes and legends belong to
/// the diagram, independent of the OS layout and the sparse HID grid.
typedef DarkMountLamp = ({
  double x,
  double y,
  double width,
  double height,
  String? legend,
});

/// The physical and visual layout pairs offered for the Dark Mount.
/// See Keyboard.GetLayout in OverMount's QLink documentation.
enum DarkMountLayout {
  us,
  de,
  uk,
  fr;

  static DarkMountLayout? fromReport(List<int> report) => switch (report) {
    [0, _, ...] => us,
    [1, 1, ...] => de,
    [1, 0 || 2, ...] => uk,
    [1, 3, ...] => fr,
    _ => null,
  };

  static const mainCount = 152;
  static const fullCount = 201;
  static const mainWidth = 20.0;
  static const padWidth = 5.5;
  static const height = 8.0;
  static const gap = .9;

  static bool supports(int count) => count == mainCount || count == fullCount;

  // Both variants can advertise all 201 addresses, including the ISO-only
  // key at 151. Keep the same IDs for everything else, including the pad.
  static final _layouts = {
    for (final layout in values) layout: layout._layout(),
  };
  Map<int, DarkMountLamp> get lamps => _layouts[this]!;

  Map<int, DarkMountLamp> _layout() {
    final iso = this != us;
    final german = this == de;
    final french = this == fr;
    final result = <int, DarkMountLamp>{};
    void key(
      int id,
      double x,
      double y,
      String legend, [
      double width = 1,
      double height = 1,
    ]) {
      result[id] = (
        x: x + .75,
        y: y + .75,
        width: width,
        height: height,
        legend: legend,
      );
    }

    void row(int start, double x, double y, String legends) {
      for (final legend in legends.split(' ')) {
        key(start++, x++, y, legend);
      }
    }

    // Edge LEDs have no key legend.
    void frame(
      double width,
      int top,
      int bottom,
      int columns,
      List<int> left,
      List<int> right,
    ) {
      void dot(int id, double x, double y) {
        result[id] = (
          x: x - .4,
          y: y - .4,
          width: .8,
          height: .8,
          legend: null,
        );
      }

      for (var i = 0; i < columns; i++) {
        final x = i * width / (columns - 1);
        dot(top + i, x, 0);
        dot(bottom + i, x, height);
      }
      for (var i = 0; i < left.length; i++) {
        final y = (i + 1) * height / (left.length + 1);
        dot(left[i], 0, y);
        dot(right[i], width, y);
      }
    }

    frame(
      mainWidth,
      0,
      128,
      23,
      [23, 25, 43, 45, 64, 83, 85, 100, 115],
      [24, 42, 44, 63, 82, 84, 99, 114, 127],
    );
    key(26, 0, 0, 'Esc');
    row(27, 2, 0, 'F1 F2 F3 F4');
    row(31, 6.5, 0, 'F5 F6 F7 F8');
    row(35, 11, 0, 'F9 F10 F11 F12');
    row(39, 15.5, 0, german ? 'Druck Rollen Pause' : 'PrtSc ScrLk Pause');

    row(46, 0, 1.5, switch (this) {
      de => '^ 1 2 3 4 5 6 7 8 9 0 ß ´',
      fr => '² 1 2 3 4 5 6 7 8 9 0 ) =',
      _ => '` 1 2 3 4 5 6 7 8 9 0 - =',
    });
    key(59, 13, 1.5, 'Backspace', 2);
    row(60, 15.5, 1.5, german ? 'Einfg Pos1 Bild↑' : 'Ins Home PgUp');
    key(65, 0, 2.5, 'Tab', 1.5);
    row(66, 1.5, 2.5, switch (this) {
      de => 'Q W E R T Z U I O P Ü +',
      fr => r'A Z E R T Y U I O P ^ $',
      _ => 'Q W E R T Y U I O P [ ]',
    });
    row(79, 15.5, 2.5, german ? 'Entf Ende Bild↓' : 'Del End PgDn');

    key(86, 0, 3.5, 'Caps', 1.75);
    row(87, 1.75, 3.5, switch (this) {
      de => 'A S D F G H J K L Ö Ä',
      fr => 'Q S D F G H J K L M ù',
      _ => "A S D F G H J K L ; '",
    });
    if (iso) {
      key(78, 12.75, 3.5, french ? '*' : '#');
      key(98, 13.5, 2.5, 'Enter', 1.5, 2);
      key(101, 0, 4.5, 'Shift', 1.25);
      key(151, 1.25, 4.5, this == uk ? r'\' : '<');
    } else {
      key(78, 13.5, 2.5, r'\', 1.5);
      key(98, 12.75, 3.5, 'Enter', 2.25);
      key(101, 0, 4.5, 'Shift', 2.25);
    }
    row(102, 2.25, 4.5, switch (this) {
      de => 'Y X C V B N M , . -',
      fr => 'W X C V B N , ; : !',
      _ => 'Z X C V B N M , . /',
    });
    key(112, 12.25, 4.5, 'Shift', 2.75);
    key(113, 16.5, 4.5, '↑');

    key(116, 0, 5.5, german ? 'Strg' : 'Ctrl', 1.25);
    key(117, 1.25, 5.5, 'Win', 1.25);
    key(118, 2.5, 5.5, 'Alt', 1.25);
    key(119, 3.75, 5.5, 'Space', 6.25);
    key(120, 10, 5.5, iso ? 'Alt Gr' : 'Alt', 1.25);
    key(121, 11.25, 5.5, 'Menu', 1.25);
    key(122, 12.5, 5.5, 'Fn', 1.25);
    key(123, 13.75, 5.5, german ? 'Strg' : 'Ctrl', 1.25);
    row(124, 15.5, 5.5, '← ↓ →');

    frame(
      padWidth,
      152,
      194,
      7,
      [159, 161, 163, 165, 171, 177, 182, 184, 189],
      [160, 162, 164, 170, 176, 181, 183, 188, 193],
    );
    row(166, 0, 1.5, 'Num / * -');
    row(172, 0, 2.5, '7 8 9');
    key(175, 3, 2.5, '+', 1, 2);
    row(178, 0, 3.5, '4 5 6');
    row(185, 0, 4.5, '1 2 3');
    key(190, 0, 5.5, '0', 2);
    key(191, 2, 5.5, german ? ',' : '.');
    key(192, 3, 4.5, 'Enter', 1, 2);
    return Map<int, DarkMountLamp>.unmodifiable(result);
  }
}
