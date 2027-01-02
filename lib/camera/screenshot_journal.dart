import 'dart:convert';
import 'dart:io';

import 'package:edna/player_journal/journal_log_file.dart';
import 'package:path/path.dart' as path;

/// The game's UTC timestamp, without the colons Windows refuses in filenames.
String _stamp(DateTime at) =>
    at.toUtc().toIso8601String().substring(0, 19).replaceAll(':', '');

/// A converted photo still carries its capture time after copying it elsewhere.
DateTime? screenshotTime(String filename) {
  if (filename.length < 19 || filename[10] != 'T' || filename[17] != '-') {
    return null;
  }
  final stamp = filename.substring(0, 17);
  final time = DateTime.tryParse('${stamp}Z');
  return time != null && _stamp(time) == stamp ? time : null;
}

final _highResFilename = RegExp(
  r'^HighResScreenShot_\d{4}-\d{2}-\d{2}_\d{2}-\d{2}-\d{2}\.bmp$',
  caseSensitive: false,
);

/// Whether the game's original filename identifies a high-resolution capture.
bool isHighResScreenshotFilename(String filename) =>
    _highResFilename.hasMatch(filename);

final _invalid = RegExp(r'[\s\x00-\x1f<>:"/\\|?*]');
String? _text(Object? value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;
int? _positiveInt(Object? value) => value is int && value > 0 ? value : null;

/// Keep addresses as decimal text all the way to the photo and web client.
String? _address(Object? value) {
  if (value is int && value > 0) return value.toString();
  if (value is! String || !RegExp(r'^\d{1,20}$').hasMatch(value)) return null;
  final number = BigInt.parse(value, radix: 10);
  return number > BigInt.zero && number.bitLength <= 64
      ? number.toString()
      : null;
}

/// Everything needed to associate a BMP with one specific capture.
final class JournalScreenshot {
  const JournalScreenshot._(
    this.file,
    this.at,
    this.stem,
    this.system,
    this.body,
    this.commander,
    this.systemAddress,
    this.width,
    this.height,
  );

  final String file;
  final DateTime at;
  final String stem;
  final String? system, body;
  final String? commander, systemAddress;
  final int? width, height;

  bool matchesSize(int w, int h) =>
      (width == null || width == w) && (height == null || height == h);
}

/// Repeated presses can produce multiple screenshots of the same body in a
/// single second. Number those captures in journal order, including ones whose
/// BMPs have already been archived, so a second batch uses the same names.
final class ScreenshotNames {
  final _names = <String, Map<String, int>>{};
  String? _commander, _system, _systemAddress;

  void _startSession([String? commander]) {
    _commander = commander;
    _system = _systemAddress = null;
  }

  Map<String, Object?> toJson() => {
    'names': _names,
    'commander': ?_commander,
    'system': ?_system,
    'address': ?_systemAddress,
  };

  void restore(final Object? json) {
    clear();
    final saved = json! as Map;
    for (final e in (saved['names'] as Map).entries) {
      _names['${e.key}'] = (e.value as Map).cast<String, int>();
    }
    _commander = saved['commander'] as String?;
    _system = saved['system'] as String?;
    _systemAddress = saved['address'] as String?;
  }

  /// Discard the previous source when switching journal directories.
  void clear() {
    _names.clear();
    _startSession();
  }

  /// Feed every journal event, including replay. An announced jump target
  /// never replaces the last confirmed arrival.
  JournalScreenshot? read(Map<String, dynamic> json) {
    switch (json['event']) {
      case 'Fileheader' || 'FileHeader':
        if ((_positiveInt(json['part']) ?? 1) == 1) _startSession();
        return null;
      case 'Shutdown' || 'ClearSavedGame':
        _startSession();
        return null;
      case 'Commander':
        _startSession(_text(json['Name']));
        return null;
      case 'LoadGame':
        _startSession(_text(json['Commander']) ?? _commander);
        return null;
      case 'Location' || 'FSDJump' || 'CarrierJump':
        _system = _text(json['StarSystem']);
        _systemAddress = _address(json['SystemAddress']);
        return null;
      case 'Screenshot':
        break;
      default:
        return null;
    }
    final at = DateTime.tryParse('${json['timestamp']}')?.toUtc();
    final file = path.windows.basename(_text(json['Filename']) ?? '');
    if (at == null ||
        file.startsWith('.') ||
        file.contains(':') ||
        file.contains('\x00') ||
        path.extension(file).toLowerCase() != '.bmp') {
      return null;
    }
    final system = _text(json['System']);
    final body = _text(json['Body']);
    final commander =
        _text(json['Commander']) ??
        (system != null || body != null ? _commander : null);
    final here =
        system != null &&
        system.toLowerCase() == _system?.toLowerCase() &&
        commander == _commander;
    final address =
        _address(json['SystemAddress']) ?? (here ? _systemAddress : null);
    // In the main menu the game sends neither a system nor a body.
    final label = body ?? system ?? path.basenameWithoutExtension(file);
    final safe = label
        .replaceAll(_invalid, '_')
        .replaceAll(RegExp(r'\.+$'), '_');
    final base = '${_stamp(at)}-$safe';
    final files = _names.putIfAbsent(base.toLowerCase(), () => {});
    final number = files.putIfAbsent(
      file.toLowerCase(),
      () => files.length + 1,
    );
    return JournalScreenshot._(
      file,
      at,
      number == 1 ? base : '$base-$number',
      system,
      body,
      commander,
      address,
      _positiveInt(json['Width']),
      _positiveInt(json['Height']),
    );
  }
}

/// Explicit batch operation only. Read both generations of journal filenames
/// in order in a worker. Do not send old events through any live listeners.
Future<Map<String, List<JournalScreenshot>>> screenshotHistory(
  Directory directory,
) async {
  final logs = await journalLogFiles(playerJournalPath: directory);
  if (logs.isEmpty) throw const FileSystemException('No journal files');
  final names = ScreenshotNames();
  final result = <String, List<JournalScreenshot>>{};
  final relevant = RegExp(
    r'"event"\s*:\s*"(Commander|LoadGame|Location|FSDJump|CarrierJump|Screenshot|Shutdown|ClearSavedGame)"',
  );
  final wideAddress = RegExp(r'"SystemAddress"\s*:\s*(\d{19,20})\s*[,}]');
  JournalLogFileName? previous;
  for (final log in logs) {
    if (previous == null ||
        previous.started != log.started ||
        previous.part + 1 != log.part) {
      names._startSession();
    }
    previous = log;
    final lines = log.file
        .openRead()
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter());
    await for (final line in lines) {
      if (!relevant.hasMatch(line)) continue;
      try {
        final json = jsonDecode(line);
        if (json is! Map<String, dynamic>) continue;
        // jsonDecode promotes unsigned values above maxInt64 to a double.
        if (json['SystemAddress'] is double) {
          json['SystemAddress'] = wideAddress.firstMatch(line)?.group(1);
        }
        final shot = names.read(json);
        if (shot != null) {
          (result[shot.file.toLowerCase()] ??= []).add(shot);
        }
      } on FormatException {
        // A torn final line or malformed record doesn't invalidate other photos.
      }
    }
  }
  return result;
}

/// Screenshot_0000.bmp, for example, can recur across many sessions. Use the
/// closest write time and allow for saving a high-resolution bitmap to disk.
JournalScreenshot? matchScreenshot(
  List<JournalScreenshot>? shots,
  DateTime modified,
) {
  JournalScreenshot? match;
  var closest = const Duration(minutes: 1);
  for (final shot in shots ?? const <JournalScreenshot>[]) {
    final delta = modified.difference(shot.at).abs();
    if (delta <= closest) {
      closest = delta;
      match = shot;
    }
  }
  return match;
}
