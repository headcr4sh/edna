import 'package:edna/player_journal/status.dart';
import 'package:flutter_test/flutter_test.dart';

Status writtenAgo(final Duration ago) => Status.fromJson({
  'timestamp': DateTime.now().toUtc().subtract(ago).toIso8601String(),
  'event': 'Status',
  'Flags': 0,
});

void main() {
  test('a game which freezes for minutes is still online', () {
    // Frozen (or idle) for two and four minutes: the status file is old,
    // but the game has not gone.
    expect(writtenAgo(const Duration(minutes: 2)).online, isTrue);
    expect(writtenAgo(const Duration(minutes: 4)).online, isTrue);
    expect(
      writtenAgo(Status.staleAfter + const Duration(seconds: 1)).online,
      isFalse,
    );
    expect(Status.staleAfter, greaterThanOrEqualTo(const Duration(minutes: 5)));
  });

  test('the age of the status', () {
    final age = writtenAgo(const Duration(minutes: 3)).age;
    expect(age, greaterThanOrEqualTo(const Duration(minutes: 3)));
    expect(age, lessThan(const Duration(minutes: 3, seconds: 5)));
  });
}
