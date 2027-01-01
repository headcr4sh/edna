import 'package:edna/l10n/dates.dart' show formatDateTime;
import 'package:edna/network/protocol.dart' show GameStateMessage;
import 'package:edna/player_journal/status.dart' show Status;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:edna/debug/error_log.dart';
import 'package:edna/network/service_health.dart';
import 'package:edna/notices.dart';
import 'package:edna/theme/hud_fx.dart';
import 'package:edna/widgets/notice_ticker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const Notice _a = (level: NoticeLevel.error, text: 'A', detail: null);
const Notice _b = (level: NoticeLevel.warning, text: 'B', detail: 'b');
const Notice _version = (level: NoticeLevel.info, text: 'V', detail: null);
// 14 pixels a letter in the font of the tests: far wider than the room.
final Notice _long = (level: NoticeLevel.error, text: 'L' * 40, detail: 'l');

void main() {
  late ValueNotifier<List<Notice>> notices;

  setUp(() {
    HudFx.still = false;
    notices = ValueNotifier(const []);
  });
  tearDown(() => HudFx.still = true);

  Future<void> show(WidgetTester tester, {Notice? greeting}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 200,
            height: 40,
            child: Material(
              child: NoticeTicker(
                notices: () => notices.value,
                changes: notices,
                greeting: greeting,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  /// Lets [time] pass in small steps, as frames do.
  Future<void> pass(WidgetTester tester, Duration time) async {
    const step = Duration(milliseconds: 50);
    for (var t = Duration.zero; t < time; t += step) {
      await tester.pump(step);
    }
  }

  const fade = NoticeTicker.fadeTime;
  const soon = Duration(milliseconds: 100);

  double opacity(WidgetTester tester) => tester
      .widget<FadeTransition>(
        find.descendant(
          of: find.byType(NoticeTicker),
          matching: find.byType(FadeTransition),
        ),
      )
      .opacity
      .value;

  double ran(WidgetTester tester) => tester
      .state<ScrollableState>(find.byType(Scrollable).first)
      .position
      .pixels;

  testWidgets('the version first, then one after the other, fading', (
    tester,
  ) async {
    notices.value = [_a, _b];
    await show(tester, greeting: _version);
    expect(find.text('V'), findsOneWidget);
    // Whatever happens meanwhile, the version stays.
    notices.value = [_b, _a];
    await pass(tester, NoticeTicker.holdTime - soon);
    expect(find.text('V'), findsOneWidget);
    expect(opacity(tester), 1);

    await pass(tester, soon + fade ~/ 2);
    expect(opacity(tester), inExclusiveRange(0, 1));
    await pass(tester, fade ~/ 2 + soon);
    expect(find.text('B'), findsOneWidget);
    expect(find.text('V'), findsNothing);

    await pass(tester, NoticeTicker.holdTime + fade + soon);
    expect(find.text('A'), findsOneWidget);
    await pass(tester, NoticeTicker.holdTime + fade + soon);
    expect(find.text('B'), findsOneWidget);
  });

  testWidgets('a long one is held once its end was shown', (tester) async {
    notices.value = [_long, _a];
    await show(tester);
    final end = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .maxScrollExtent;
    expect(end, greaterThan(100));
    await pass(tester, NoticeTicker.leadTime);
    expect(ran(tester), lessThan(5));

    await pass(
      tester,
      Duration(milliseconds: (end / NoticeTicker.speed * 1000).ceil()) + soon,
    );
    expect(ran(tester), end);
    expect(tester.getTopLeft(find.text('l')).dx, lessThan(30), reason: 'stays');
    await pass(tester, NoticeTicker.holdTime - soon * 3);
    expect(find.text(_long.text), findsOneWidget);
    expect(ran(tester), end);
    await pass(tester, soon * 4 + fade);
    expect(find.text('A'), findsOneWidget);
  });

  testWidgets('a long one alone runs once, then stands at its beginning', (
    tester,
  ) async {
    notices.value = [_long];
    await show(tester);
    await pass(tester, const Duration(seconds: 25));
    expect(find.byType(Scrollable), findsNothing);
    expect(find.text(_long.text), findsOneWidget);
    expect(opacity(tester), 1);
    // Nothing moves any more.
    await pass(tester, const Duration(seconds: 10));
    expect(tester.hasRunningAnimations, isFalse);
    expect(find.byType(Scrollable), findsNothing);
  });

  testWidgets('a new one shows at once, one which is over goes', (
    tester,
  ) async {
    await show(tester);
    expect(find.byKey(const ValueKey('nav-notice')), findsNothing);
    notices.value = [_a];
    await tester.pump();
    expect(find.text('A'), findsOneWidget);
    notices.value = [_b];
    await pass(tester, fade + soon);
    expect(find.text('B'), findsOneWidget);
    notices.value = [];
    await pass(tester, fade + soon);
    expect(find.byKey(const ValueKey('nav-notice')), findsNothing);
  });

  testWidgets('without motion nothing fades or runs', (tester) async {
    HudFx.still = true;
    notices.value = [_long, _a];
    await show(tester);
    expect(find.byType(Scrollable), findsNothing);
    await tester.pump(NoticeTicker.holdTime);
    await tester.pump();
    expect(find.text('A'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
  });

  group('what there is to tell', () {
    setUp(() {
      ServiceHealth.instance.clear();
      ErrorLog.instance.clear();
    });
    tearDown(() {
      ServiceHealth.instance.clear();
      ErrorLog.instance.clear();
    });
    List<String> texts({Notice? offline}) => [
      for (final n in currentNotices(offline: offline)) n.text,
    ];

    test('services which do not answer: named, or counted if many', () {
      ServiceHealth.instance.observe('www.edsm.net', status: 503);
      expect(texts(), contains('Not answering: EDSM'));
      // Out of date without the server.
      expect(texts(offline: _a), ['A']);
      for (final host in ['inara.cz', 'spansh.co.uk', 'eddn.edcd.io']) {
        ServiceHealth.instance.observe(host, status: 503);
      }
      expect(texts(), contains('4 services not answering'));
    });

    test('a client says of when the state is while no game runs', () {
      addTearDown(() => SessionStorage().applyServerState(null));
      SessionStorage().applyServerState(
        GameStateMessage(
          loading: false,
          running: false,
          status: Status.fromServer(
            online: false,
            flags: 0x04000000,
            flags2: 0,
            guiFocus: 0,
          ),
          journal: const {},
          sections: const {
            'gameSession': {'active': false, 'asOf': '2026-12-31T16:32:00Z'},
          },
        ),
      );
      final notice = currentNotices().singleWhere(
        (final n) => n.text == 'Elite Dangerous is not running',
      );
      final at = formatDateTime(DateTime.utc(2026, 12, 31, 16, 32));
      expect(notice.detail, 'As of $at');
    });

    test('an error of the app, for a while', () {
      final now = DateTime.now();
      ErrorLog.instance.record('old', null, at: now.subtract(errorNoticeTime));
      expect(texts(), isNot(contains('Error in E.D.N.A.')));
      ErrorLog.instance.record('new', null, at: now);
      expect(texts(), contains('Error in E.D.N.A.'));
    });
  });
}
