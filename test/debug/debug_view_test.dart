import 'package:edna/debug/debug_view.dart';
import 'package:edna/debug/error_log.dart';
import 'package:edna/debug/log_store.dart';
import 'package:edna/network/mdns_manager.dart';
import 'package:edna/network/protocol.dart' show DataKind;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() async {
    await LogStore.instance.reset();
    ErrorLog.instance.clear();
  });

  Future<void> show(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: DebugView())),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('logs: one stream at a time, searchable', (tester) async {
    LogStore.instance
      ..add(LogStream.app, 'App started')
      ..add(LogStream.app, 'Journal found')
      ..add(LogStream.inara, '→ POST https://inara.cz/inapi/v1/');
    await show(tester);
    expect(find.text('App started'), findsOneWidget);
    expect(find.text('Journal found'), findsOneWidget);
    expect(find.textContaining('inara.cz'), findsNothing);

    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('log-search')),
        matching: find.byType(TextField),
      ),
      'journal',
    );
    await tester.pumpAndSettle();
    expect(find.text('App started'), findsNothing);
    expect(find.text('Journal found'), findsOneWidget);

    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('log-search')),
        matching: find.byType(TextField),
      ),
      '',
    );
    await tester.tap(find.byKey(const ValueKey('log-stream')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Inara API').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('inara.cz'), findsOneWidget);
    expect(find.text('App started'), findsNothing);

    // New entries show up by themselves.
    LogStore.instance.add(LogStream.inara, '← 200 POST https://inara.cz/');
    await tester.pumpAndSettle();
    expect(find.textContaining('← 200'), findsOneWidget);
  });

  testWidgets('errors: each once, with a counter', (tester) async {
    final stack = StackTrace.current;
    for (var i = 0; i < 3; i++) {
      ErrorLog.instance.record(StateError('broken'), stack, source: 'Test');
    }
    ErrorLog.instance.record(StateError('other'), stack, source: 'Test');
    await show(tester);
    await tester.tap(find.byKey(const ValueKey('debug-errors')));
    await tester.pumpAndSettle();
    expect(find.textContaining('broken'), findsOneWidget);
    expect(find.textContaining('other'), findsOneWidget);
    expect(find.text('×3'), findsOneWidget);
    expect(find.byKey(const ValueKey('error-count')), findsOneWidget);
  });

  testWidgets('mdns: the servers found, with what they announce', (
    tester,
  ) async {
    final mdns = _FakeMdns()
      ..found = {
        const MdnsService(
          name: 'Elite Dangerous Navigation Assistant',
          host: '192.168.1.20',
          port: 7500,
          hostname: 'gamer.local',
          addresses: ['192.168.1.20', 'fe80::1'],
          resolved: true,
          version: '1.2.3',
          serverId: 'own-id',
          os: 'linux',
          deviceName: 'Gaming PC',
          attributes: {'app': 'edna', 'game': '4.1.0.100', 'os': 'linux'},
        ),
      }
      ..pending = {
        const MdnsService(
          name: 'Elite Dangerous Navigation Assistant #2',
          host: '',
          port: 7501,
        ),
      };
    await tester.binding.setSurfaceSize(const Size(1000, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DebugView(mdns: mdns, ownId: 'own-id'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('debug-mdns')));
    await tester.pumpAndSettle();

    expect(find.text('Gaming PC'), findsOneWidget);
    expect(find.text('192.168.1.20:7500'), findsOneWidget);
    expect(find.text('This device'), findsOneWidget);
    expect(find.text('gamer.local'), findsOneWidget);
    expect(find.text('4.1.0.100'), findsOneWidget);
    expect(
      find.byKey(
        const ValueKey('mdns-txt-Elite Dangerous Navigation Assistant'),
      ),
      findsOneWidget,
    );
    expect(find.text('Unresolved'), findsOneWidget);
    expect(find.text('No address yet'), findsOneWidget);
    expect(find.textContaining('Announced on port 7500'), findsOneWidget);
    expect(find.textContaining('2 found'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('mdns-rescan')));
    expect(mdns.rescans, 1);

    mdns
      ..found = {}
      ..pending = {}
      ..update();
    await tester.pumpAndSettle();
    expect(
      find.text('No E.D.N.A. servers found on the network.'),
      findsOneWidget,
    );
  });

  testWidgets('logs: sorted by time either way, to the millisecond', (
    tester,
  ) async {
    final today = DateTime.now();
    final morning = DateTime(today.year, today.month, today.day, 0, 0, 1, 7);
    LogStore.instance
      ..add(LogStream.app, 'later', at: morning.add(const Duration(hours: 1)))
      ..add(LogStream.app, 'earlier', at: morning)
      ..add(
        LogStream.app,
        'yesterday',
        at: morning.subtract(const Duration(days: 1)),
      );
    await show(tester);
    double y(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(y('later'), lessThan(y('earlier')));
    expect(y('earlier'), lessThan(y('yesterday')));
    expect(find.text('00:00:01.007'), findsOneWidget);
    final yesterday = morning.subtract(const Duration(days: 1));
    expect(
      find.textContaining(
        '${yesterday.year}-${yesterday.month.toString().padLeft(2, '0')}-'
        '${yesterday.day.toString().padLeft(2, '0')} 00:00:01.007',
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('log-sort')));
    await tester.pumpAndSettle();
    expect(y('yesterday'), lessThan(y('earlier')));
    expect(y('earlier'), lessThan(y('later')));
  });

  test('times are shown in local time, with the date when not today', () {
    final now = DateTime(2026, 12, 9, 15);
    expect(
      logTime(DateTime(2026, 12, 9, 9, 5, 7, 42), today: now),
      '09:05:07.042',
    );
    expect(
      logTime(DateTime(2026, 12, 8, 23, 59, 59, 999), today: now),
      '2026-12-08 23:59:59.999',
    );
    final utc = DateTime.utc(2026, 12, 9, 12);
    expect(logTime(utc, today: now), logTime(utc.toLocal(), today: now));
    expect(
      logTimeExact(DateTime(2026, 12, 9, 9, 5, 7, 42, 9)),
      startsWith('2026-12-09T09:05:07.042009'),
    );
  });

  group('client', () {
    /// The log of a server, as `WebsocketServer` answers `DataKind.logs`.
    final server = LogStore.forTesting()
      ..add(LogStream.app, 'Server started')
      ..add(LogStream.inara, '→ POST https://inara.cz/inapi/v1/');
    final asked = <Map<String, Object?>>[];

    Future<void> showClient(WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LogsPanel(
              store: LogStore.instance,
              localStreams: const [LogStream.app],
              server: (final kind, final params) {
                expect(kind, DataKind.logs);
                asked.add(params);
                return server.answer(params);
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows its own app log, and the log of its server', (
      tester,
    ) async {
      LogStore.instance.add(LogStream.app, 'Client started');
      await showClient(tester);
      expect(find.text('Client started'), findsOneWidget);
      expect(find.text('Server started'), findsNothing);

      // A client has the log of the app alone.
      await tester.tap(find.byKey(const ValueKey('log-stream')));
      await tester.pumpAndSettle();
      expect(find.text('Inara API'), findsNothing);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('log-source')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('The E.D.N.A. server').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('log-server-note')), findsOneWidget);
      expect(find.text('Server started'), findsOneWidget);
      expect(find.text('Client started'), findsNothing);
      expect(asked.last['stream'], 'app');

      // The server has every stream.
      await tester.tap(find.byKey(const ValueKey('log-stream')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Inara API').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('inara.cz'), findsOneWidget);
    });
  });

  test('entries travel as JSON', () {
    final entry = LogEntry(
      stream: LogStream.edsm,
      level: LogLevel.warning,
      message: 'm',
      detail: 'd',
      at: DateTime.utc(2026, 12, 12, 1, 2, 3),
    );
    final back = LogEntry.fromJson(entry.toJson())!;
    expect(back.stream, LogStream.edsm);
    expect(back.level, LogLevel.warning);
    expect(back.message, 'm');
    expect(back.detail, 'd');
    expect(back.at.isAtSameMomentAs(entry.at), isTrue);
    expect(LogEntry.fromJson({'message': 1}), isNull);
  });
}

class _FakeMdns extends MdnsManager {
  Set<MdnsService> found = {};
  Set<MdnsService> pending = {};
  int rescans = 0;

  void update() => notifyListeners();

  @override
  Set<MdnsService> get services => found;
  @override
  Set<MdnsService> get pendingServices => pending;
  @override
  bool get isDiscovering => true;
  @override
  bool get isAnnouncing => true;
  @override
  int? get announcedPort => 7500;
  @override
  String? get lastError => null;
  @override
  Future<void> startDiscovery() async {}
  @override
  Future<void> stopDiscovery() async {}
  @override
  Future<void> rescan() async => rescans++;
  @override
  Future<void> startAnnouncing(int port, {bool force = false}) async {}
  @override
  Future<void> stopAnnouncing() async {}
  @override
  Future<void> stop() async {}
}
