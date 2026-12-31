import 'package:edna/feed/feed_model.dart';
import 'package:edna/feed/feed_text.dart';
import 'package:edna/feed/feed_tracker.dart';
import 'package:edna/powerplay/faction_watch.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _jump(
  final String at,
  final Map<String, List<String>> factions, {
  final String system = 'Ross 23',
  final String event = 'FSDJump',
}) => {
  'timestamp': at,
  'event': event,
  'StarSystem': system,
  'SystemAddress': system.hashCode,
  'Factions': [
    for (final e in factions.entries)
      {
        'Name': e.key,
        'Influence': 0.3,
        'FactionState': e.value.isEmpty ? 'None' : e.value.first,
        if (e.value.isNotEmpty)
          'ActiveStates': [
            for (final s in e.value) {'State': s},
          ],
      },
  ],
};

/// What [w] tells about [json].
List<FactionChange> _tell(FactionWatch w, Map<String, dynamic> json) {
  final any = w.apply(json);
  final changes = w.takeChanges();
  expect(any, changes.isNotEmpty);
  return changes;
}

void main() {
  test(
    'a revisit tells what began and what ended; the first visit nothing',
    () {
      final w = FactionWatch();
      expect(
        _tell(
          w,
          _jump('2026-02-01T10:00:00Z', {
            'Ross 23 Free': ['Boom'],
            'Ross 23 Incorporated': [],
          }),
        ),
        isEmpty,
      );
      final changes = _tell(
        w,
        _jump('2026-02-05T10:00:00Z', {
          'Ross 23 Free': ['War'],
          'Ross 23 Incorporated': [],
          'Newcomers': ['Expansion'],
        }),
      );
      final c = changes.single;
      expect(c.faction, 'Ross 23 Free');
      expect(c.started, ['War']);
      expect(c.ended, ['Boom']);
      expect(c.system, 'Ross 23');
      // Nothing changed since.
      expect(
        _tell(
          w,
          _jump('2026-02-05T11:00:00Z', {
            'Ross 23 Free': ['War'],
            'Ross 23 Incorporated': [],
          }, event: 'Location'),
        ),
        isEmpty,
      );
    },
  );

  test('unpopulated systems and odd events are ignored', () {
    final w = FactionWatch();
    expect(_tell(w, _jump('2026-02-01T10:00:00Z', {})), isEmpty);
    expect(
      _tell(w, {'event': 'Docked', 'timestamp': '2026-02-01T10:00:00Z'}),
      isEmpty,
    );
    expect(_tell(w, {'event': 'FSDJump'}), isEmpty);
  });

  test('the journal read again says nothing; older visits are added', () {
    final journal = [
      _jump('2026-02-01T10:00:00Z', {
        'Ross 23 Free': ['Boom'],
      }),
      _jump('2026-02-05T10:00:00Z', {
        'Ross 23 Free': ['War'],
      }),
    ];
    final first = FactionWatch();
    expect(journal.expand((e) => _tell(first, e)), hasLength(1));

    final next = FactionWatch()
      ..apply(journal.first)
      ..apply(_jump('2026-02-06T10:00:00Z', {'Other': []}, system: 'Sol'))
      ..merge(first.toJson());
    expect(journal.expand((e) => _tell(next, e)), isEmpty);
    // A new visit compares with the one which was added.
    final later = _tell(
      next,
      _jump('2026-02-09T10:00:00Z', {'Ross 23 Free': []}),
    );
    expect(later.single.ended, ['War']);
    expect(next.toJson()['visits'], hasLength(2));
  });

  test('the feed tells it, a war as a warning', () {
    final feed = FeedTracker();
    feed.factionStateChanged(
      FactionChange(
        at: DateTime.utc(2026, 2, 5),
        system: 'Ross 23',
        faction: 'Ross 23 Free',
        started: const ['CivilWar'],
        ended: const ['Boom'],
      ),
    );
    feed.factionStateChanged(
      FactionChange(
        at: DateTime.utc(2026, 2, 6),
        system: 'Ross 23',
        faction: 'Ross 23 Free',
        ended: const ['CivilWar'],
      ),
    );
    final [war, peace] = feed.entries;
    expect(war.category, FeedCategory.factions);
    expect(war.severity, FeedSeverity.warning);
    expect(
      feedText(FeedEntry.tryFromJson(war.toJson())!),
      'Ross 23 Free (Ross 23): Civil war began, Boom ended',
    );
    expect(peace.severity, FeedSeverity.info);
    expect(feedText(peace), 'Ross 23 Free (Ross 23): Civil war ended');
  });
}
