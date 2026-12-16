import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:edna/nav_structure.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;

/// What a paired client shows: the whole app, the pages of one [section]
/// (without the side navigation) or a single [page] (without any
/// navigation). The client decides, see [clientDisplay]; its server may
/// suggest, see [followServerDisplay].
///
/// The preferences and the information of the client stay reachable whatever
/// is chosen: they are not pages of the navigation and cannot be pinned.
final class ClientDisplay {
  const ClientDisplay({this.section, this.page})
    : assert(section == null || page == null);

  /// The whole app.
  static const ClientDisplay standard = ClientDisplay();

  /// The section the client is pinned to, `null` if none.
  final NavSection? section;

  /// The page the client is pinned to, `null` if none; one of [navItems].
  final String? page;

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

  Map<String, Object?> toJson() => {
    if (section != null) 'section': section!.name,
    if (page != null) 'page': page,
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
    return ClientDisplay(section: section, page: pinnedPage);
  }

  @override
  bool operator ==(final Object other) =>
      other is ClientDisplay && other.section == section && other.page == page;

  @override
  int get hashCode => Object.hash(section, page);

  @override
  String toString() => 'ClientDisplay(${jsonEncode(toJson())})';
}

/// What this client shows: chosen in its preferences, or suggested by its
/// server, see [followServerDisplay]; [ClientDisplay.standard] on a server.
final ValueNotifier<ClientDisplay> clientDisplay = ValueNotifier(
  ClientDisplay.standard,
);

/// What the server of this client suggested last, see [followServerDisplay].
final ValueNotifier<ClientDisplay> serverDisplay = ValueNotifier(
  ClientDisplay.standard,
);

/// Shows what the server suggests, if it suggests something new: a server
/// tells its suggestion on every connect, and the player's own choice in
/// the preferences stays until the server changes its mind.
void followServerDisplay(final ClientDisplay suggested) {
  if (suggested == serverDisplay.value) return;
  serverDisplay.value = suggested;
  clientDisplay.value = suggested;
}

/// The server a browser remembers its [ClientDisplay] of: the one it was
/// loaded from, see [rememberDisplay].
const String webServer = 'web';

/// Restores [clientDisplay] and [serverDisplay] as [rememberDisplay] wrote
/// them for [server]: a pinned client stays pinned from its start on, not
/// only once its server answered. Without a text for [server], both are
/// [ClientDisplay.standard].
void restoreDisplay(final String? text, final String server) {
  var shown = ClientDisplay.standard;
  var suggested = ClientDisplay.standard;
  try {
    final json = text == null ? null : jsonDecode(text);
    if (json is Map && json['server'] == server) {
      shown = ClientDisplay.fromJson(json);
      // Written before the client chose for itself: as suggested.
      suggested = json.containsKey('suggested')
          ? ClientDisplay.fromJson(json['suggested'])
          : shown;
    }
  } on FormatException {
    // Shows the whole app.
  }
  serverDisplay.value = suggested;
  clientDisplay.value = shown;
}

/// The text [restoreDisplay] reads the displays of [server] from.
String rememberDisplay(final String server) => jsonEncode({
  'server': server,
  ...clientDisplay.value.toJson(),
  'suggested': serverDisplay.value.toJson(),
});
