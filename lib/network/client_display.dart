import 'dart:async' show unawaited;
import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:edna/nav_structure.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, ValueNotifier, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart' show DeviceOrientation, SystemChrome;

/// How a client holds its screen, as its server chose, see [ClientDisplay].
enum ClientOrientation {
  /// The device decides.
  auto,
  portrait,
  landscape,
}

/// What a paired client shows, as chosen on its server: the whole app, the
/// pages of one [section] (without the side navigation) or a single [page]
/// (without any navigation); and how the screen is held, [orientation].
///
/// The preferences and the information of the client stay reachable whatever
/// is chosen: they are not pages of the navigation and cannot be pinned.
final class ClientDisplay {
  const ClientDisplay({
    this.section,
    this.page,
    this.orientation = ClientOrientation.auto,
  }) : assert(section == null || page == null);

  /// The whole app, held as the device likes.
  static const ClientDisplay standard = ClientDisplay();

  /// The section the client is pinned to, `null` if none.
  final NavSection? section;

  /// The page the client is pinned to, `null` if none; one of [navItems].
  final String? page;

  final ClientOrientation orientation;

  bool get isPinned => section != null || page != null;

  /// The section whose pages the client shows: of [section], or of [page].
  NavSection? get pinnedSection =>
      section ?? (page == null ? null : navSectionOf(page!));

  /// Whether the side navigation, the sections, is shown.
  bool get showsSections => !isPinned;

  /// Whether the bottom navigation, the pages of a section, is shown.
  bool get showsPages => page == null;

  /// The page to show when the player is on [current]: [page] if pinned to
  /// one; within a pinned [section] [current] if it is of it, else the page
  /// [memory] has for it.
  String constrain(final String current, final SectionMemory memory) {
    if (page != null) return page!;
    final pinned = section;
    if (pinned == null || navSectionOf(current) == pinned) return current;
    return memory.pageFor(pinned);
  }

  /// Whether the player may go to [target] while this is shown.
  bool allows(final String target) =>
      page == null && (section == null || navSectionOf(target) == section);

  ClientDisplay withOrientation(final ClientOrientation orientation) =>
      ClientDisplay(section: section, page: page, orientation: orientation);

  Map<String, Object?> toJson() => {
    if (section != null) 'section': section!.name,
    if (page != null) 'page': page,
    if (orientation != ClientOrientation.auto) 'orientation': orientation.name,
  };

  /// Reads [json]: what is not understood - a page of another version, say -
  /// is left out, so that the client shows more rather than nothing.
  static ClientDisplay fromJson(final Object? json) {
    if (json is! Map) return standard;
    final section = NavSection.values.asNameMap()[json['section']];
    final page = json['page'];
    final pinnedPage =
        section == null && page is String && navSectionOf(page) != null
        ? page
        : null;
    return ClientDisplay(
      section: section,
      page: pinnedPage,
      orientation:
          ClientOrientation.values.asNameMap()[json['orientation']] ??
          ClientOrientation.auto,
    );
  }

  @override
  bool operator ==(final Object other) =>
      other is ClientDisplay &&
      other.section == section &&
      other.page == page &&
      other.orientation == orientation;

  @override
  int get hashCode => Object.hash(section, page, orientation);

  @override
  String toString() => 'ClientDisplay(${jsonEncode(toJson())})';
}

/// What this client shows, as its server told last; [ClientDisplay.standard]
/// on a server and on clients whose server never told.
final ValueNotifier<ClientDisplay> clientDisplay = ValueNotifier(
  ClientDisplay.standard,
);

/// The server a browser remembers its [ClientDisplay] of: the one it was
/// loaded from, see [rememberDisplay].
const String webServer = 'web';

/// Reads what [rememberDisplay] wrote for [server]: a pinned client stays
/// pinned from its start on, not only once its server answered.
ClientDisplay rememberedDisplay(final String? text, final String server) {
  if (text == null) return ClientDisplay.standard;
  try {
    final json = jsonDecode(text);
    return json is Map && json['server'] == server
        ? ClientDisplay.fromJson(json)
        : ClientDisplay.standard;
  } on FormatException {
    return ClientDisplay.standard;
  }
}

/// The text [rememberedDisplay] reads [display] of [server] from.
String rememberDisplay(final ClientDisplay display, final String server) =>
    jsonEncode({'server': server, ...display.toJson()});

/// Holds the screen as [orientation] says; phones, tablets and browsers only
/// (a browser only while in fullscreen): desktop windows have no orientation.
void applyClientOrientation(final ClientOrientation orientation) {
  if (!kIsWeb &&
      defaultTargetPlatform != TargetPlatform.android &&
      defaultTargetPlatform != TargetPlatform.iOS) {
    return;
  }
  unawaited(
    SystemChrome.setPreferredOrientations(switch (orientation) {
      ClientOrientation.auto => const [],
      ClientOrientation.portrait => const [
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ],
      ClientOrientation.landscape => const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ],
    }),
  );
}
