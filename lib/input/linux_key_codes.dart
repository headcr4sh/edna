/// Key codes and key names of the Linux input subsystem (`EV_KEY` codes as
/// found in the kernel's `input-event-codes.h`).
///
/// Names are resolved case-insensitively and understand, besides the native
/// Linux names (`KEY_A`, `BTN_LEFT`), the symbolic names used by Elite
/// Dangerous bindings files (`Key_A`, `Key_Numpad_3`, `Mouse_1`) and the
/// common Windows/USB-style spellings (`LControl`, `PgUp`, ...).
abstract final class LinuxKeyCodes {
  /// Highest possible key code (`KEY_MAX` of the Linux input subsystem).
  static const int keyCodeMax = 0x2ff;

  /// Codes of the relative axes a mouse needs (`REL_X`, `REL_Y`, `REL_HWHEEL`
  /// and `REL_WHEEL`).
  static const List<int> mouseAxes = <int>[0, 1, 6, 8];

  /// All known key names mapped to their `EV_KEY` code.
  static const Map<String, int> byName = <String, int>{
    'KEY_RESERVED': 0,
    'KEY_ESC': 1,
    'KEY_1': 2,
    'KEY_2': 3,
    'KEY_3': 4,
    'KEY_4': 5,
    'KEY_5': 6,
    'KEY_6': 7,
    'KEY_7': 8,
    'KEY_8': 9,
    'KEY_9': 10,
    'KEY_0': 11,
    'KEY_MINUS': 12,
    'KEY_EQUAL': 13,
    'KEY_BACKSPACE': 14,
    'KEY_TAB': 15,
    'KEY_Q': 16,
    'KEY_W': 17,
    'KEY_E': 18,
    'KEY_R': 19,
    'KEY_T': 20,
    'KEY_Y': 21,
    'KEY_U': 22,
    'KEY_I': 23,
    'KEY_O': 24,
    'KEY_P': 25,
    'KEY_LEFTBRACE': 26,
    'KEY_RIGHTBRACE': 27,
    'KEY_ENTER': 28,
    'KEY_LEFTCTRL': 29,
    'KEY_A': 30,
    'KEY_S': 31,
    'KEY_D': 32,
    'KEY_F': 33,
    'KEY_G': 34,
    'KEY_H': 35,
    'KEY_J': 36,
    'KEY_K': 37,
    'KEY_L': 38,
    'KEY_SEMICOLON': 39,
    'KEY_APOSTROPHE': 40,
    'KEY_GRAVE': 41,
    'KEY_LEFTSHIFT': 42,
    'KEY_BACKSLASH': 43,
    'KEY_Z': 44,
    'KEY_X': 45,
    'KEY_C': 46,
    'KEY_V': 47,
    'KEY_B': 48,
    'KEY_N': 49,
    'KEY_M': 50,
    'KEY_COMMA': 51,
    'KEY_DOT': 52,
    'KEY_SLASH': 53,
    'KEY_RIGHTSHIFT': 54,
    'KEY_KPASTERISK': 55,
    'KEY_LEFTALT': 56,
    'KEY_SPACE': 57,
    'KEY_CAPSLOCK': 58,
    'KEY_F1': 59,
    'KEY_F2': 60,
    'KEY_F3': 61,
    'KEY_F4': 62,
    'KEY_F5': 63,
    'KEY_F6': 64,
    'KEY_F7': 65,
    'KEY_F8': 66,
    'KEY_F9': 67,
    'KEY_F10': 68,
    'KEY_NUMLOCK': 69,
    'KEY_SCROLLLOCK': 70,
    'KEY_KP7': 71,
    'KEY_KP8': 72,
    'KEY_KP9': 73,
    'KEY_KPMINUS': 74,
    'KEY_KP4': 75,
    'KEY_KP5': 76,
    'KEY_KP6': 77,
    'KEY_KPPLUS': 78,
    'KEY_KP1': 79,
    'KEY_KP2': 80,
    'KEY_KP3': 81,
    'KEY_KP0': 82,
    'KEY_KPDOT': 83,
    'KEY_F11': 87,
    'KEY_F12': 88,
    'KEY_KPENTER': 96,
    'KEY_RIGHTCTRL': 97,
    'KEY_KPSLASH': 98,
    'KEY_SYSRQ': 99,
    'KEY_RIGHTALT': 100,
    'KEY_HOME': 102,
    'KEY_UP': 103,
    'KEY_PAGEUP': 104,
    'KEY_LEFT': 105,
    'KEY_RIGHT': 106,
    'KEY_END': 107,
    'KEY_DOWN': 108,
    'KEY_PAGEDOWN': 109,
    'KEY_INSERT': 110,
    'KEY_DELETE': 111,
    'KEY_MUTE': 113,
    'KEY_VOLUMEDOWN': 114,
    'KEY_VOLUMEUP': 115,
    'KEY_POWER': 116,
    'KEY_KPEQUAL': 117,
    'KEY_KPPLUSMINUS': 118,
    'KEY_PAUSE': 119,
    'KEY_KPCOMMA': 121,
    'KEY_LEFTMETA': 125,
    'KEY_RIGHTMETA': 126,
    'KEY_COMPOSE': 127,
    'KEY_MENU': 139,
    'KEY_SLEEP': 142,
    'KEY_WAKEUP': 143,
    'KEY_EJECTCD': 161,
    'KEY_NEXTSONG': 163,
    'KEY_PLAYPAUSE': 164,
    'KEY_PREVIOUSSONG': 165,
    'KEY_STOPCD': 166,
    'KEY_KPLEFTPAREN': 179,
    'KEY_KPRIGHTPAREN': 180,
    'KEY_F13': 183,
    'KEY_F14': 184,
    'KEY_F15': 185,
    'KEY_F16': 186,
    'KEY_F17': 187,
    'KEY_F18': 188,
    'KEY_F19': 189,
    'KEY_F20': 190,
    'KEY_F21': 191,
    'KEY_F22': 192,
    'KEY_F23': 193,
    'KEY_F24': 194,
    'KEY_PRINT': 210,
    'KEY_BRIGHTNESSDOWN': 224,
    'KEY_BRIGHTNESSUP': 225,
    'KEY_MICMUTE': 248,
    'BTN_LEFT': 272,
    'BTN_RIGHT': 273,
    'BTN_MIDDLE': 274,
    'BTN_SIDE': 275,
    'BTN_EXTRA': 276,
    'BTN_FORWARD': 277,
    'BTN_BACK': 278,
    'BTN_TASK': 279,
    'KEY_BREAK': 411,
  };

  /// Alternative spellings, mapped to their `EV_KEY` code.
  ///
  /// Includes the names used by Elite Dangerous bindings files (`Key_*`,
  /// `Mouse_*`), Windows style names and common abbreviations. Keys are the
  /// canonical (upper-case, underscored) spelling of the alternative name.
  static final Map<String, int> aliases = <String, int>{
    // Enter / escape
    'KEY_RETURN': byName['KEY_ENTER']!,
    'KEY_ESCAPE': byName['KEY_ESC']!,
    // Modifiers
    'KEY_LSHIFT': byName['KEY_LEFTSHIFT']!,
    'KEY_LEFT_SHIFT': byName['KEY_LEFTSHIFT']!,
    'KEY_RSHIFT': byName['KEY_RIGHTSHIFT']!,
    'KEY_RIGHT_SHIFT': byName['KEY_RIGHTSHIFT']!,
    'KEY_LCTRL': byName['KEY_LEFTCTRL']!,
    'KEY_LCONTROL': byName['KEY_LEFTCTRL']!,
    'KEY_LEFT_CONTROL': byName['KEY_LEFTCTRL']!,
    'KEY_LEFTCONTROL': byName['KEY_LEFTCTRL']!,
    'KEY_RCTRL': byName['KEY_RIGHTCTRL']!,
    'KEY_RCONTROL': byName['KEY_RIGHTCTRL']!,
    'KEY_RIGHT_CONTROL': byName['KEY_RIGHTCTRL']!,
    'KEY_RIGHTCONTROL': byName['KEY_RIGHTCTRL']!,
    'KEY_LALT': byName['KEY_LEFTALT']!,
    'KEY_LEFT_ALT': byName['KEY_LEFTALT']!,
    'KEY_OPTION': byName['KEY_LEFTALT']!,
    'KEY_RALT': byName['KEY_RIGHTALT']!,
    'KEY_RIGHT_ALT': byName['KEY_RIGHTALT']!,
    'KEY_ALT_GR': byName['KEY_RIGHTALT']!,
    'KEY_LEFTMENU': byName['KEY_LEFTALT']!,
    'KEY_RIGHTMENU': byName['KEY_RIGHTALT']!,
    'KEY_LWIN': byName['KEY_LEFTMETA']!,
    'KEY_RWIN': byName['KEY_RIGHTMETA']!,
    'KEY_LEFTWIN': byName['KEY_LEFTMETA']!,
    'KEY_RIGHTWIN': byName['KEY_RIGHTMETA']!,
    'KEY_LEFTWINDOWS': byName['KEY_LEFTMETA']!,
    'KEY_RIGHTWINDOWS': byName['KEY_RIGHTMETA']!,
    'KEY_WIN': byName['KEY_LEFTMETA']!,
    'KEY_WINDOWS': byName['KEY_LEFTMETA']!,
    'KEY_LEFT_WIN': byName['KEY_LEFTMETA']!,
    'KEY_RIGHT_WIN': byName['KEY_RIGHTMETA']!,
    'KEY_LMETA': byName['KEY_LEFTMETA']!,
    'KEY_RMETA': byName['KEY_RIGHTMETA']!,
    'KEY_LEFT_META': byName['KEY_LEFTMETA']!,
    'KEY_RIGHT_META': byName['KEY_RIGHTMETA']!,
    'KEY_CMD': byName['KEY_LEFTMETA']!,
    'KEY_SUPER': byName['KEY_LEFTMETA']!,
    'KEY_CONTEXT_MENU': byName['KEY_MENU']!,
    'KEY_APPLICATION': byName['KEY_MENU']!,
    'KEY_APPS': byName['KEY_MENU']!,
    // Locks and special keys
    'KEY_CAPS_LOCK': byName['KEY_CAPSLOCK']!,
    'KEY_NUM_LOCK': byName['KEY_NUMLOCK']!,
    'KEY_SCROLL_LOCK': byName['KEY_SCROLLLOCK']!,
    'KEY_CAPITAL': byName['KEY_CAPSLOCK']!,
    'KEY_SNAPSHOT': byName['KEY_SYSRQ']!,
    'KEY_PRINT_SCREEN': byName['KEY_SYSRQ']!,
    'KEY_PRINTSCREEN': byName['KEY_SYSRQ']!,
    'KEY_PRTSC': byName['KEY_SYSRQ']!,
    'KEY_PRTSCN': byName['KEY_SYSRQ']!,
    'KEY_PAUSE_BREAK': byName['KEY_PAUSE']!,
    // Editing and navigation
    'KEY_BACK': byName['KEY_BACKSPACE']!,
    'KEY_DEL': byName['KEY_DELETE']!,
    'KEY_INS': byName['KEY_INSERT']!,
    'KEY_PRIOR': byName['KEY_PAGEUP']!,
    'KEY_NEXT': byName['KEY_PAGEDOWN']!,
    'KEY_UPARROW': byName['KEY_UP']!,
    'KEY_ARROW_UP': byName['KEY_UP']!,
    'KEY_DOWNARROW': byName['KEY_DOWN']!,
    'KEY_ARROW_DOWN': byName['KEY_DOWN']!,
    'KEY_LEFTARROW': byName['KEY_LEFT']!,
    'KEY_ARROW_LEFT': byName['KEY_LEFT']!,
    'KEY_RIGHTARROW': byName['KEY_RIGHT']!,
    'KEY_ARROW_RIGHT': byName['KEY_RIGHT']!,
    'KEY_PGUP': byName['KEY_PAGEUP']!,
    'KEY_PAGE_UP': byName['KEY_PAGEUP']!,
    'KEY_PAGE_DOWN': byName['KEY_PAGEDOWN']!,
    'KEY_PGDN': byName['KEY_PAGEDOWN']!,
    'KEY_PGDOWN': byName['KEY_PAGEDOWN']!,
    'KEY_SPACE_BAR': byName['KEY_SPACE']!,
    // Punctuation
    'KEY_BACK_QUOTE': byName['KEY_GRAVE']!,
    'KEY_BACKQUOTE': byName['KEY_GRAVE']!,
    'KEY_BACKTICK': byName['KEY_GRAVE']!,
    'KEY_GRAVE_ACCENT': byName['KEY_GRAVE']!,
    'KEY_TILDE': byName['KEY_GRAVE']!,
    'KEY_SEMI_COLON': byName['KEY_SEMICOLON']!,
    'KEY_QUOTE': byName['KEY_APOSTROPHE']!,
    'KEY_SINGLE_QUOTE': byName['KEY_APOSTROPHE']!,
    'KEY_EQUALS': byName['KEY_EQUAL']!,
    'KEY_DASH': byName['KEY_MINUS']!,
    'KEY_UNDERSCORE': byName['KEY_MINUS']!,
    'KEY_LEFT_BRACKET': byName['KEY_LEFTBRACE']!,
    'KEY_LEFTBRACKET': byName['KEY_LEFTBRACE']!,
    'KEY_LBRACKET': byName['KEY_LEFTBRACE']!,
    'KEY_RIGHT_BRACKET': byName['KEY_RIGHTBRACE']!,
    'KEY_RIGHTBRACKET': byName['KEY_RIGHTBRACE']!,
    'KEY_RBRACKET': byName['KEY_RIGHTBRACE']!,
    'KEY_PIPE': byName['KEY_BACKSLASH']!,
    'KEY_VERTICAL_BAR': byName['KEY_BACKSLASH']!,
    'KEY_PERIOD': byName['KEY_DOT']!,
    'KEY_FULL_STOP': byName['KEY_DOT']!,
    'KEY_FORWARD_SLASH': byName['KEY_SLASH']!,
    // Numpad
    'KEY_ADD': byName['KEY_KPPLUS']!,
    'KEY_MULTIPLY': byName['KEY_KPASTERISK']!,
    'KEY_SUBTRACT': byName['KEY_KPMINUS']!,
    'KEY_DIVIDE': byName['KEY_KPSLASH']!,
    'KEY_DECIMAL': byName['KEY_KPDOT']!,
    'KEY_SEPARATOR': byName['KEY_KPCOMMA']!,
    'KEY_NUMPAD_ADD': byName['KEY_KPPLUS']!,
    'KEY_NUMPAD_PLUS': byName['KEY_KPPLUS']!,
    'KEY_NUMPAD_SUBTRACT': byName['KEY_KPMINUS']!,
    'KEY_NUMPAD_MINUS': byName['KEY_KPMINUS']!,
    'KEY_NUMPAD_MULTIPLY': byName['KEY_KPASTERISK']!,
    'KEY_NUMPAD_ASTERISK': byName['KEY_KPASTERISK']!,
    'KEY_NUMPAD_DIVIDE': byName['KEY_KPSLASH']!,
    'KEY_NUMPAD_DECIMAL': byName['KEY_KPDOT']!,
    'KEY_NUMPAD_POINT': byName['KEY_KPDOT']!,
    'KEY_NUMPAD_ENTER': byName['KEY_KPENTER']!,
    'KEY_NUMPAD_COMMA': byName['KEY_KPCOMMA']!,
    'KEY_NUMPAD_EQUAL': byName['KEY_KPEQUAL']!,
    // Consumer keys
    'KEY_VOLUME_MUTE': byName['KEY_MUTE']!,
    'KEY_VOLUME_UP': byName['KEY_VOLUMEUP']!,
    'KEY_VOLUME_DOWN': byName['KEY_VOLUMEDOWN']!,
    'KEY_MIC_MUTE': byName['KEY_MICMUTE']!,
    'KEY_MEDIA_PLAY_PAUSE': byName['KEY_PLAYPAUSE']!,
    'KEY_MEDIA_STOP': byName['KEY_STOPCD']!,
    'KEY_MEDIA_PREVIOUS_TRACK': byName['KEY_PREVIOUSSONG']!,
    'KEY_MEDIA_NEXT_TRACK': byName['KEY_NEXTSONG']!,
    'KEY_MEDIA_EJECT': byName['KEY_EJECTCD']!,
    // Mouse buttons as used by Elite Dangerous bindings files
    'MOUSE_1': byName['BTN_LEFT']!,
    'MOUSE_2': byName['BTN_RIGHT']!,
    'MOUSE_3': byName['BTN_MIDDLE']!,
    'MOUSE_4': byName['BTN_SIDE']!,
    'MOUSE_5': byName['BTN_EXTRA']!,
    'MOUSE_BUTTON_1': byName['BTN_LEFT']!,
    'MOUSE_BUTTON_2': byName['BTN_RIGHT']!,
    'MOUSE_BUTTON_3': byName['BTN_MIDDLE']!,
    'MOUSE_BUTTON_4': byName['BTN_SIDE']!,
    'MOUSE_BUTTON_5': byName['BTN_EXTRA']!,
    'MOUSE_LEFT': byName['BTN_LEFT']!,
    'MOUSE_RIGHT': byName['BTN_RIGHT']!,
    'MOUSE_MIDDLE': byName['BTN_MIDDLE']!,
  };

  /// All keyboard key codes (all [byName] values which are not mouse buttons).
  static final List<int> keyboardCodes = byName.entries
      .where((entry) => !entry.key.startsWith('BTN_') && entry.value > 0)
      .map((entry) => entry.value)
      .toList(growable: false);

  /// All mouse button key codes (all [byName] values which are `BTN_*`).
  static final List<int> mouseButtonCodes = byName.entries
      .where((entry) => entry.key.startsWith('BTN_'))
      .map((entry) => entry.value)
      .toList(growable: false);

  static final Map<int, String> _namesByCode = {
    for (final entry in byName.entries) entry.value: entry.key,
  };

  static final RegExp _separatorPattern = RegExp(r'[\s\-]+');
  static final RegExp _numpadDigitPattern = RegExp(r'^NUMPAD[_]?(\d)$');

  /// Resolves a key [name] to its Linux `EV_KEY` code.
  ///
  /// Accepts native Linux names (`KEY_A`, `BTN_LEFT`), Elite Dangerous binding
  /// names (`Key_A`, `Key_Numpad_3`, `Mouse_1`), the aliases in [aliases] and
  /// plain numbers (`2`, `0x1c`).
  ///
  /// Returns `null` if the [name] cannot be resolved.
  static int? resolve(final String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return null;
    }

    // Numbers are key codes, but single digits are key names: `5` is `KEY_5`,
    // `30` and `0x1e` are the key code 30.
    final numeric = trimmed.startsWith('0x')
        ? int.tryParse(trimmed.substring(2), radix: 16)
        : int.tryParse(trimmed);
    if (numeric != null && trimmed.length > 1) {
      return numeric > 0 && numeric <= keyCodeMax ? numeric : null;
    }

    // Names without a prefix (`escape`, `left shift`) are looked up with the
    // prefixes of keyboard keys and buttons, too.
    final canonical = canonicalName(trimmed);
    for (final candidate in [canonical, 'KEY_$canonical', 'BTN_$canonical']) {
      final code = byName[candidate] ?? aliases[candidate];
      if (code != null) {
        return code;
      }
    }

    // Names of the form `Key_A`, `Key_1`, `Key_Numpad_3` or a bare `A` which
    // do not appear in the tables above.
    if (canonical.length == 1) {
      return byName['KEY_$canonical'];
    }
    if (canonical.startsWith('KEY_')) {
      final suffix = canonical.substring('KEY_'.length);
      final numpadDigit = _numpadDigitPattern.firstMatch(suffix);
      if (numpadDigit != null) {
        return byName['KEY_KP${numpadDigit.group(1)}'];
      }
      if (suffix.length == 1) {
        return byName['KEY_$suffix'];
      }
    }
    return null;
  }

  /// Resolves a key [name] to its Linux `EV_KEY` code.
  ///
  /// Throws an [ArgumentError] if the [name] cannot be resolved, see [resolve].
  static int require(final String name) =>
      resolve(name) ??
      (throw ArgumentError.value(
        name,
        'name',
        'Unknown key name or key code for this platform',
      ));

  /// The canonical name of the key with the given `EV_KEY` [code], if known.
  static String? nameOf(final int code) => _namesByCode[code];

  /// `true` if [code] denotes a (mouse) button instead of a keyboard key.
  static bool isMouseButton(final int code) => code >= 0x100;

  /// Uppercases [name] and replaces spaces and dashes with underscores.
  static String canonicalName(final String name) =>
      name.toUpperCase().replaceAll(_separatorPattern, '_');
}
