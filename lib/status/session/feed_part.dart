import 'dart:async' show Timer, unawaited;

import 'package:edna/feed/feed_model.dart' show FeedEntry;
import 'package:edna/feed/feed_tracker.dart' show FeedTracker;
import 'package:edna/missions/mission_model.dart' show Mission;
import 'package:edna/network/state_sections.dart' show StateSection;
import 'package:edna/player_journal/status.dart' show Status;
import 'package:edna/powerplay/faction_watch.dart';
import 'package:edna/status/session/session_part.dart';

/// The notable events of the session, see [FeedTracker]: from the journal,
/// and from the server on clients.
class FeedPart extends SessionPart {
  FeedPart(super.host, {required this._missions});

  final List<Mission> Function() _missions;
  final _tracker = FeedTracker();

  /// The oldest first.
  List<FeedEntry> entries = const [];
  int _lastId = 0;

  /// How many entries reach clients: the newest.
  static const int sent = 100;

  @override
  late final sections = [
    StateSection(
      name: 'feed',
      produce: () => [
        for (final e
            in entries.length > sent
                ? entries.sublist(entries.length - sent)
                : entries)
          e.toJson(),
      ],
      apply: (json) => _set(FeedEntry.listFromJson(json)),
    ),
  ];

  @override
  void clear() {
    dispose();
    _tracker.clear();
    _show();
  }

  @override
  Object? toCheckpoint() => _tracker.toJson();

  @override
  void resume(final Object? json) {
    _tracker.restore(json);
    _show();
  }

  void _show() => _set(_tracker.entries);

  void _set(final List<FeedEntry> value) {
    final last = value.isEmpty ? 0 : value.last.id;
    if (last == _lastId &&
        value.length == entries.length &&
        value.indexed.every(
          (item) =>
              item.$2.isConvertingScreenshot ==
              entries[item.$1].isConvertingScreenshot,
        )) {
      return;
    }
    _lastId = last;
    entries = value;
  }

  /// Takes an event of the journal; [conversion] is the one of the screenshot
  /// it tells of, if that is converted.
  bool apply(
    final Map<String, dynamic> json, {
    required final bool replayed,
    final Future<void>? conversion,
  }) {
    if (!_tracker.apply(
      json,
      replayed: replayed,
      convertingScreenshot: conversion != null,
    )) {
      return false;
    }
    host.publish(this, _show);
    if (conversion != null) {
      final id = _tracker.entries.last.id;
      unawaited(
        conversion.whenComplete(() {
          if (!_tracker.finishScreenshot(id)) return;
          _show();
          host.notifyListeners();
        }),
      );
    }
    return true;
  }

  bool applyStatus(final Status status) {
    if (!_tracker.applyStatus(
      inDanger: status.inDanger,
      beingInterdicted: status.beingInterdicted,
      lowFuel: status.lowFuel,
    )) {
      return false;
    }
    _show();
    return true;
  }

  /// Tells what changed about factions since the player was last in their
  /// system, see [FactionWatch]: only what did [since].
  void tellFactions(
    final Iterable<FactionChange> changes, {
    final DateTime? since,
  }) {
    for (final change in changes) {
      if (since != null && change.at.isBefore(since)) continue;
      _tracker.factionStateChanged(change);
    }
    _show();
  }

  /// Looks once a minute for missions running out, see
  /// [FeedTracker.checkMissions].
  Timer? _missionCheck;

  /// Runs [checkMissions] once a minute while there are missions - and only
  /// then, so that no timer runs for nothing.
  void watchMissions() {
    if (!host.hasActiveCommander || _missions().isEmpty) {
      dispose();
    } else {
      _missionCheck ??= Timer.periodic(
        const Duration(minutes: 1),
        (_) => checkMissions(),
      );
    }
  }

  void checkMissions() {
    if (!host.hasActiveCommander) return;
    if (_tracker.checkMissions(_missions(), DateTime.now())) {
      _show();
      host.notifyListeners();
    }
  }

  @override
  void dispose() {
    _missionCheck?.cancel();
    _missionCheck = null;
  }
}
