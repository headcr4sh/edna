import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io' show File;

/// A JSON document kept in [file] between runs, for state the journal alone
/// cannot rebuild: what a construction site needed days ago, the factions of
/// a system at the last visit.
///
/// Writes go one after the other, each to a file aside which is then moved
/// in place, so that a crash leaves the old file whole. A file which cannot
/// be read or written is no reason to stop working: it then keeps nothing.
class KeptJsonFile {
  KeptJsonFile(this.file);

  final File file;

  Future<void> _writing = Future.value();

  /// The kept document, `null` if there is none or it is damaged.
  Future<Object?> read() async {
    try {
      if (!file.existsSync()) return null;
      return jsonDecode(await file.readAsString());
    } on Object {
      return null;
    }
  }

  /// Keeps [json] (encoded now, written soon).
  void write(final Object? json) {
    final text = jsonEncode(json);
    _writing = _writing.then((_) async {
      try {
        await file.parent.create(recursive: true);
        final tmp = File('${file.path}.tmp');
        await tmp.writeAsString(text);
        await tmp.rename(file.path);
      } on Object {
        // Not kept, then: the next change tries again.
      }
    });
  }

  /// Completes when everything [write] was given is on disk.
  Future<void> get written => _writing;
}
