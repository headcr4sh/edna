import 'package:edna/galaxy_map/bookmarks.dart';
import 'package:edna/network/protocol.dart' show BookmarkRequestMessage;
import 'package:edna/status/session_storage.dart';

/// Where requests about the bookmarks go: to the server on clients, which
/// keeps them, else to this instance.
class BookmarkCommands {
  BookmarkCommands._();

  static final BookmarkCommands instance = BookmarkCommands._();

  Future<void> Function(BookmarkRequestMessage request)? remote;

  Future<void> run(
    final BookmarkOp op, [
    final Map<String, Object?> params = const {},
  ]) {
    final request = BookmarkRequestMessage(op, params);
    final send = remote;
    return send != null
        ? send(request)
        : SessionStorage().bookmarksPart.handle(request);
  }
}
