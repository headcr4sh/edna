import 'package:edna/l10n/dates.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => timeDisplay = TimeDisplay.local);

  test('game time is UTC, 1286 years ahead', () {
    timeDisplay = TimeDisplay.game;
    final t = DateTime.utc(2026, 5, 1, 23, 4, 5, 6);
    expect(formatClock(t), '23:04');
    expect(formatClock(t, seconds: true), '23:04:05');
    expect(formatDateTime(t, millis: true), '3312-05-01 23:04:05.006');
    // The game's 29 February: no such day in 3314, still shown as is.
    expect(formatDate(DateTime.utc(2028, 2, 29)), '3314-02-29');
  });

  test('local time is the zone of the device', () {
    final t = DateTime.utc(2026, 5, 1, 23, 4);
    final local = t.toLocal();
    expect(formatClock(t), formatClock(local));
    expect(formatDate(t).substring(0, 4), '${local.year}');
  });

  test('days are counted in the chosen zone', () {
    timeDisplay = TimeDisplay.game;
    expect(
      sameDay(DateTime.utc(2026, 5, 1, 23), DateTime.utc(2026, 5, 2, 1)),
      isFalse,
    );
  });
}
