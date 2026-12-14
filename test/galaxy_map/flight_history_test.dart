import 'package:edna/galaxy_map/flight_history.dart';
import 'package:edna/galaxy_map/view/history_options.dart';
import 'package:edna/l10n/dates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('relative starts follow the chosen end, including a fixed end', () {
    final now = DateTime.utc(2028, 3, 10, 15, 20, 1, 675);
    final end = DateTime.utc(2028, 3, 10, 15, 20, 1);
    expect(const FlightHistoryFilter().range(now), (
      from: end.subtract(const Duration(hours: 24)),
      to: end,
    ));
    final fixed = DateTime.utc(2028, 3, 1, 7, 42, 59);
    for (final (period, days) in [
      (FlightPeriod.day, 1),
      (FlightPeriod.week, 7),
      (FlightPeriod.month, 31),
      (FlightPeriod.year, 365),
    ]) {
      final filter = FlightHistoryFilter(period: period, to: fixed);
      final saved = FlightHistoryFilter.fromSettings(filter.toSettings());
      expect(saved.range(now), (
        from: fixed.subtract(Duration(days: days)),
        to: fixed,
      ));
    }
  });

  testWidgets('exact dates include game leap days and journal seconds', (
    tester,
  ) async {
    timeDisplay = TimeDisplay.game;
    addTearDown(() => timeDisplay = TimeDisplay.local);
    final now = DateTime.utc(2028, 3, 1, 12, 30, 45);
    var filter = const FlightHistoryFilter();
    await tester.binding.setSurfaceSize(const Size(360, 540));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, update) => SizedBox(
              width: 248,
              child: FlightHistoryOptions(
                filter: filter,
                now: () => now,
                onChanged: (value) => update(() => filter = value),
              ),
            ),
          ),
        ),
      ),
    );
    Future<void> tap(Finder item) async {
      await tester.ensureVisible(item);
      await tester.tap(item);
      await tester.pumpAndSettle();
    }

    expect(find.text('Game time'), findsOneWidget);
    await tap(find.text('Date and time').first);
    expect(find.text('February 3314'), findsOneWidget);
    await tap(find.text('28'));
    await tester.enterText(find.byType(TextFormField), '08:09:10');
    await tap(find.text('OK'));
    expect(filter.from, DateTime.utc(2028, 2, 28, 8, 9, 10));
    expect(find.text('3314-02-28 08:09:10'), findsOneWidget);

    await tap(find.text('Date and time'));
    await tap(find.byIcon(Icons.schedule));
    expect(find.byType(TimePickerDialog), findsOneWidget);
    await tap(find.text('OK').last);
    expect(find.text('12:30:00'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '24:00:00');
    await tap(find.text('OK'));
    expect(find.text('Enter a time in HH:mm:ss format.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '18:30');
    await tap(find.text('OK'));
    expect(find.text('Choose a time within the date range.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '12:00:03');
    await tap(find.text('OK'));
    expect(filter.to, DateTime.utc(2028, 3, 1, 12, 0, 3));
    final saved = FlightHistoryFilter.fromSettings(filter.toSettings());
    expect(saved.range(now.add(const Duration(days: 1))), (
      from: filter.from,
      to: filter.to,
    ));
    await tap(find.text('Now'));
    expect(filter.to, isNull);
    expect(filter.from, isNotNull);
    await tap(find.text('Year (365 d)'));
    expect(filter.from, isNull);
    expect(filter.period, FlightPeriod.year);
  });
}
