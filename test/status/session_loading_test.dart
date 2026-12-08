import 'dart:async';

import 'package:edna/player_journal/player_journal.dart';
import 'package:fake_async/fake_async.dart';
import 'package:edna/status/session_storage.dart';
import 'package:flutter_test/flutter_test.dart';

class _Source extends PlayerJournalEventRecordSource {
  final controller = StreamController<PlayerJournalEventRecord>.broadcast();

  @override
  Stream<PlayerJournalEventRecord> stream() => controller.stream;
}

PlayerJournalEventRecord _event(final String event) =>
    PlayerJournalEventRecord.fromJson({
      'timestamp': '2026-12-08T12:00:00Z',
      'event': event,
      if (event == 'Commander') ...{'FID': 'F1', 'Name': 'Jameson'},
    });

void main() {
  // The first page shown depends on these: a status page shown before the
  // replay is over showed a game which had ended long ago.
  test('loading lasts until the replay settles, not its first event', () {
    fakeAsync((async) {
      final session = SessionStorage();
      final source = _Source();
      session.listenTo(source);
      expect(session.isLoading, isTrue);
      source.controller.add(_event('Commander'));
      async.flushMicrotasks();
      expect(session.isLoading, isTrue);
      async.elapse(const Duration(seconds: 1));
      expect(session.isLoading, isFalse);
      expect(session.isGameRunning, isTrue);
      session.clear();
    });
  });

  test('a replay ending in Shutdown is not a running game', () {
    fakeAsync((async) {
      final session = SessionStorage();
      final source = _Source();
      session.listenTo(source);
      source.controller
        ..add(_event('Commander'))
        ..add(_event('Shutdown'));
      async.flushMicrotasks();
      expect(session.isLoading, isFalse);
      expect(session.isGameRunning, isFalse);
      session.clear();
    });
  });

  test('no journal at all: no game', () {
    fakeAsync((async) {
      final session = SessionStorage();
      session.listenTo(_Source());
      async.elapse(const Duration(seconds: 3));
      expect(session.isLoading, isFalse);
      expect(session.isGameRunning, isFalse);
      session.clear();
    });
  });
}
