import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io' show Directory, File, FileMode;

import 'package:edna/data/remote_data.dart';
import 'package:edna/earnings/earnings_tracker.dart';
import 'package:edna/earnings/session_history_view.dart';
import 'package:edna/galaxy_map/visited_systems.dart';
import 'package:edna/status/pilot_information_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

String _line(
  final String name,
  final String time, [
  final Map<String, Object?> fields = const {},
]) =>
    '${jsonEncode({'timestamp': '2026-12-${time}Z', 'event': name, ...fields})}\n';

String _login(
  final String time,
  final int credits, [
  final String fid = 'F1',
]) =>
    '${_line('Commander', time, {'FID': fid, 'Name': fid})}'
    '${_line('LoadGame', time, {'FID': fid, 'Commander': fid, 'Credits': credits, 'GameMode': 'Group', 'Group': 'Friends'})}'
    '${_line('GameModeChange', time, {'GameMode': 'MainGame'})}';

void main() {
  late Directory dir;
  late VisitedSystems visited;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('edna_sessions');
    visited = VisitedSystems(file: () => File('${dir.path}/galaxy.db'));
  });
  tearDown(() async {
    await visited.close();
    dir.deleteSync(recursive: true);
  });
  File log(final String time) =>
      File('${dir.path}/Journal.2026-12-$time.01.log');

  Future<List<Map<String, Object?>>> sessions([
    final Map<String, Object?> params = const {},
    final String fid = 'F1',
  ]) async {
    final answer = await visited.sessionHistory(fid, params);
    return ((answer! as Map)['sessions'] as List).cast();
  }

  Future<List<EarningEntry>> payments(final String started) async =>
      EarningsState.tryFromJson(
        await visited.sessionHistory('F1', {
          'session': DateTime.parse(started).millisecondsSinceEpoch,
        }),
      ).recent;

  test('sessions and their payments are kept, also without journals', () async {
    log('01T100000').writeAsStringSync(
      _line('Fileheader', '01T10:00:00', {'part': 1}) +
          _login('01T10:01:00', 5000) +
          _line('Location', '01T10:05:00', {
            'Docked': true,
            'StarPos': [55.71875, 17.59375, 27.15625],
            'StarSystem': 'Shinrarta Dezhra',
            'SystemAddress': 3932277478106,
            'StationName': 'Jameson Memorial',
            'MarketID': 1,
          }) +
          _line('MarketBuy', '01T10:10:00', {
            'MarketID': 1,
            'Type': 'gold',
            'Count': 2,
            'TotalCost': 100,
          }) +
          _line('ShipyardSell', '01T10:20:00', {
            'ShipType': 'adder',
            'ShipType_Localised': 'Adder',
            'ShipPrice': 7000,
          }) +
          // To the main menu and back: a session of its own.
          _login('01T12:00:00', 11900) +
          _line('RedeemVoucher', '01T12:05:00', {
            'Type': 'bounty',
            'Amount': 300,
          }) +
          _line('Shutdown', '01T12:30:00'),
    );
    final last = log('02T100000')
      ..writeAsStringSync(
        _line('Fileheader', '02T10:00:00', {'part': 1}) +
            _login('02T10:01:00', 1, 'F2') +
            _login('02T11:00:00', 12200),
      );
    await visited.importJournals(dir);

    final all = await sessions();
    expect(all.map((s) => s['started']), [
      '2026-12-02T11:00:00.000Z',
      '2026-12-01T12:00:00.000Z',
      '2026-12-01T10:01:00.000Z',
    ]);
    expect(all[1], {
      'started': '2026-12-01T12:00:00.000Z',
      'last': '2026-12-01T12:30:00.000Z',
      'mode': 'Group',
      'group': 'Friends',
      'credits': 11900,
      'nextCredits': 12200,
      'totals': {'combat': 300},
    });
    // The menu is no part of it, and the ship is no income.
    expect(all[2]['last'], '2026-12-01T10:20:00.000Z');
    expect(all[2]['totals'], {'purchases': 100});
    expect(await sessions(const {}, 'F2'), hasLength(1));
    expect(
      await sessions({
        'before': DateTime.utc(2026, 12, 1, 12).millisecondsSinceEpoch,
      }),
      [all[2]],
    );
    final first = await payments('2026-12-01T10:01:00Z');
    expect(first.map((p) => (p.kind, p.amount, p.note)), [
      (EarningKind.assets, -7000, 'Adder'),
      (EarningKind.purchases, 100, null),
    ]);
    expect(first.last.commodities.single.symbol, 'gold');
    expect(first.last.station, 'Jameson Memorial');
    expect(first.last.system, 'Shinrarta Dezhra');

    // Read again from the start, nothing is there twice; and what came from a
    // journal which is gone stays.
    await visited.readJournalsAgain(dir, onBytes: (_) {});
    expect(await sessions(), all);
    expect(await payments('2026-12-01T10:01:00Z'), hasLength(2));
    log('01T100000').deleteSync();
    await visited.readJournalsAgain(dir, onBytes: (_) {});
    expect(await sessions(), all);

    // The session which is on goes on after a restart.
    await visited.close();
    visited = VisitedSystems(file: () => File('${dir.path}/galaxy.db'));
    last.writeAsStringSync(
      _line('RepairAll', '02T11:30:00', {'Cost': 50}),
      mode: FileMode.append,
    );
    await visited.importJournals(dir);
    final now = (await sessions()).first;
    expect(now['last'], '2026-12-02T11:30:00.000Z');
    expect(now['totals'], {'repairs': 50});
  });

  test('a session without an end was interrupted, one left was not', () async {
    log('01T100000').writeAsStringSync(
      _login('01T10:00:00', 1) +
          _line('Music', '01T10:10:00') +
          // Another commander in the same log.
          _login('01T10:20:00', 1, 'F2') +
          _line('RepairAll', '01T10:30:00', {'Cost': 50}),
    );
    log('02T100000').writeAsStringSync(
      _login('02T10:00:00', 1) + _line('Shutdown', '02T11:00:00'),
    );
    log('03T100000').writeAsStringSync(_login('03T10:00:00', 1));
    log('04T100000').writeAsStringSync(_login('04T10:00:00', 1, 'F2'));
    log('05T100000').writeAsStringSync(_login('05T10:00:00', 1));
    await visited.importJournals(dir);
    List<bool> interrupted(final List<Map<String, Object?>> of) => [
      for (final s in of) s['interrupted'] == true,
    ];
    // Newest first; that of the newest is not known yet.
    expect(interrupted(await sessions()), [false, true, false, false]);
    expect(interrupted(await sessions(const {}, 'F2')), [false, true]);
    final before = await sessions();
    await visited.readJournalsAgain(dir, onBytes: (_) {});
    expect(await sessions(), before);
  });

  testWidgets('the panel lists the sessions and opens their payments', (
    tester,
  ) async {
    final fetch = RemoteData.instance.remote;
    addTearDown(() => RemoteData.instance.remote = fetch);
    final asked = <Map<String, Object?>>[];
    RemoteData.instance.remote = (kind, params) async {
      asked.add(params);
      if (params.containsKey('session')) {
        return jsonDecode(
          '{"recent": [{"at": "2026-12-01T12:05:00Z", "kind": "assets", '
          '"amount": -7000, "note": "Adder"}]}',
        );
      }
      return {
        'more': params['before'] == null,
        'sessions': [
          {
            'started': params['before'] == null
                ? '2026-12-01T12:00:00.000Z'
                : '2026-12-01T10:00:00.000Z',
            'last': '2026-12-01T12:30:00.000Z',
            'mode': 'Solo',
            'credits': 11900,
            'totals': {'combat': 300},
          },
        ],
      };
    };
    Widget host(final String? fid) => MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: SessionHistoryView(
            fid: fid,
            modeOf: PilotDossierView.modeName,
          ),
        ),
      ),
    );
    await tester.pumpWidget(host(null));
    await tester.pumpAndSettle();
    expect(asked, isEmpty);
    expect(find.byKey(const ValueKey('earnings-history')), findsNothing);

    await tester.pumpWidget(host('F1'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Solo'), findsOneWidget);
    await tester.tap(find.textContaining('Solo'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Adder'), findsOneWidget);
    expect(find.textContaining('+7,000'), findsOneWidget);
    expect(find.textContaining('11,900'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('earnings-history-more')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Solo'), findsNWidgets(2));
    expect(find.byKey(const ValueKey('earnings-history-more')), findsNothing);
  });
}
