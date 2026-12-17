import 'dart:async' show Completer;

import 'package:edna/debug/app_log.dart' as app;
import 'package:edna/debug/startup_log.dart';
import 'package:edna/galaxy_map/visited_systems.dart' show JournalByteProgress;
import 'package:edna/startup_screen.dart';
import 'package:edna/theme/hud_fx.dart';
import 'package:edna/widgets/cobra_mesh.dart' as cobra;
import 'package:edna/widgets/cobra_wireframe.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _frames(WidgetTester tester, int count) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

// Measure the fades above the entire startup MaterialApp, including its backdrop.
double _startupOpacity(WidgetTester tester) => tester
    .widgetList<FadeTransition>(
      find.ancestor(
        of: find.byType(MaterialApp),
        matching: find.byType(FadeTransition),
      ),
    )
    .fold(1.0, (value, fade) => value * fade.opacity.value);

void main() {
  testWidgets('the Cobra keeps turning with HUD effects disabled', (
    tester,
  ) async {
    final previous = HudFx.enabled.value;
    addTearDown(() => HudFx.enabled.value = previous);
    HudFx.enabled.value = false;
    await tester.pumpWidget(const CobraWireframe());
    final painter = tester
        .widget<CustomPaint>(find.byType(CustomPaint))
        .painter!;
    var repaints = 0;
    painter.addListener(() => repaints++);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(repaints, greaterThanOrEqualTo(2));
  });

  test('the Cobra shows the outlets only from behind', () {
    final front = cobra.visibleEdges([
      for (final (x, y, _) in cobra.vertices)
        Offset(x.toDouble(), -y.toDouble()),
    ]);
    final rear = cobra.visibleEdges([
      for (final (x, y, _) in cobra.vertices)
        Offset(-x.toDouble(), -y.toDouble()),
    ]);
    for (final edge in cobra.detailEdgesByPolygon[9]!) {
      expect(front[edge], cobra.EdgeStyle.hidden);
      expect(rear[edge], cobra.EdgeStyle.detail);
    }
    expect(rear[22], cobra.EdgeStyle.hidden);
    expect(front[0], cobra.EdgeStyle.detail);
    expect(rear[0], cobra.EdgeStyle.hidden);
  });

  test('either side of the nose makes its detail visible', () {
    for (final side in [-1.0, 1.0]) {
      final view = cobra.visibleEdges([
        for (final (x, _, z) in cobra.vertices) Offset(x.toDouble(), side * z),
      ]);
      expect(view[22], cobra.EdgeStyle.detail);
      expect(view[0], cobra.EdgeStyle.outline);
    }
  });

  test('the startup log keeps what was said until the app runs', () {
    // Tests keep the files of E.D.N.A. apart, see flutter_test_config.dart.
    final log = StartupLog.begin(['--page', 'route'])!;
    expect(log.file.path, endsWith('startup.log'));
    app.log('Reading the identity', name: 'main');
    log.end('Started.');
    app.log('After the start');

    final text = log.file.readAsStringSync();
    expect(text, contains('Arguments: --page route'));
    expect(text, contains('[main] Reading the identity'));
    expect(text, contains('Started.'));
    expect(text, isNot(contains('After the start')));
  });

  testWidgets('a failed start says what failed and where the log is', (
    tester,
  ) async {
    final progress = StartupProgress(logPath: '/tmp/startup.log');
    await tester.pumpWidget(EdnaStartingApp(progress: progress));
    await tester.runAsync(
      () => progress
          .run(
            'Reading the identity of this device',
            () async => throw StateError('no credential store'),
          )
          .then((_) {}, onError: (_) {}),
    );
    await tester.pump();
    expect(find.text('E.D.N.A. could not start.'), findsOneWidget);
    expect(
      find.text('Failed while: Reading the identity of this device'),
      findsOneWidget,
    );
    expect(find.textContaining('no credential store'), findsOneWidget);
    expect(find.text('/tmp/startup.log'), findsOneWidget);
    expect(find.byKey(const ValueKey('copy-startup-details')), findsOneWidget);
  });

  testWidgets('startup shows byte progress and only warns on a stall', (
    tester,
  ) async {
    final progress = StartupProgress();
    addTearDown(progress.dispose);
    final done = Completer<void>();
    final importing = progress.run('Importing journals', () => done.future);
    await tester.binding.setSurfaceSize(const Size(320, 480));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(EdnaStartingApp(progress: progress));
    await tester.pump(const Duration(seconds: 1));
    final bar = find.byType(LinearProgressIndicator);
    expect(tester.widget<LinearProgressIndicator>(bar).value, isNull);
    expect(find.textContaining('MB/s'), findsNothing);
    await tester.pump(const Duration(seconds: 8));
    const file = 'Journal.2026-12-15T021906.01.log';
    progress.journalProgress((
      file: file,
      index: 2,
      files: 3,
      bytes: 1250000,
      totalBytes: 5000000,
    ));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(progress.slow, isFalse);
    expect(tester.widget<LinearProgressIndicator>(bar).value, 0.25);
    expect(find.text('25%'), findsOneWidget);
    expect(find.text('1.25 / 5 MB'), findsOneWidget);
    expect(find.textContaining(' MB/s'), findsOneWidget);
    expect(find.text(file), findsOneWidget);
    expect(find.text('2 / 3'), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
    expect(find.text('This takes longer than it should.'), findsOneWidget);
    progress.journalProgress((
      file: 'Journal.2026-12-15T021906.02.log',
      index: 3,
      files: 3,
      bytes: 5000000,
      totalBytes: 5000000,
    ));
    done.complete();
    await tester.pump();
    await importing;
    await tester.pump(const Duration(milliseconds: 150));
    expect(progress.slow, isFalse);
    expect(find.text('100%'), findsOneWidget);
    expect(tester.widget<LinearProgressIndicator>(bar).value, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a fast start fades straight to the app without a splash', (
    tester,
  ) async {
    final progress = StartupProgress();
    addTearDown(progress.dispose);
    await tester.pumpWidget(EdnaStartingApp(progress: progress));
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.byType(MaterialApp), findsNothing);
    await tester.pumpWidget(
      EdnaStartingApp(progress: progress, app: const SizedBox.expand()),
    );
    await tester.pump();
    await _frames(tester, 8);
    expect(find.byType(MaterialApp), findsNothing);
    expect(
      tester.widget<FadeTransition>(find.byType(FadeTransition)).opacity.value,
      closeTo(0.5, 0.05),
    );
    await tester.pumpAndSettle();
    expect(find.byType(FadeTransition), findsNothing);
    expect(find.byType(MaterialApp), findsNothing);
  });

  for (final finishEarly in [false, true]) {
    testWidgets('the whole startup screen fades into the app '
        '${finishEarly ? "during" : "after"} the intro', (tester) async {
      final progress = StartupProgress();
      addTearDown(progress.dispose);
      await tester.pumpWidget(EdnaStartingApp(progress: progress));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.byType(MaterialApp), findsOneWidget);
      expect(_startupOpacity(tester), 0);
      // A slow first frame must not skip straight to full brightness.
      await tester.pump(const Duration(seconds: 1));
      expect(_startupOpacity(tester), inExclusiveRange(0, 0.1));
      await _frames(tester, 7);
      expect(_startupOpacity(tester), closeTo(0.5, 0.05));
      if (!finishEarly) {
        await _frames(tester, 10);
        expect(_startupOpacity(tester), 1);
      }

      final brightness = _startupOpacity(tester);
      const app = SizedBox.expand(key: ValueKey('main-ui'));
      await tester.pumpWidget(EdnaStartingApp(progress: progress, app: app));
      expect(find.byWidget(app), findsOneWidget);
      expect(_startupOpacity(tester), brightness);
      await tester.pump();
      await _frames(tester, 8);
      expect(_startupOpacity(tester), closeTo(brightness / 2, 0.05));
      await tester.pumpAndSettle();
      expect(find.byType(MaterialApp), findsNothing);
      expect(find.byType(CobraWireframe), findsNothing);
      expect(find.byWidget(app), findsOneWidget);
    });
  }

  testWidgets('reading the journals again shows what the start shows', (
    tester,
  ) async {
    final done = Completer<int>();
    late void Function(JournalByteProgress) report;
    Future<int>? reading;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => reading = showJournalImport(context, (onBytes) {
              report = onBytes;
              return done.future;
            }),
            child: const Text('again'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('again'));
    await _frames(tester, 20);
    expect(find.byType(CobraWireframe), findsOneWidget);
    expect(find.text('IMPORTING JOURNALS'), findsOneWidget);
    report((
      file: 'Journal.2026-12-17T100000.01.log',
      index: 1,
      files: 2,
      bytes: 500,
      totalBytes: 1000,
    ));
    await tester.pump();
    expect(find.text('Journal.2026-12-17T100000.01.log'), findsOneWidget);
    expect(find.text('1 / 2'), findsOneWidget);
    // The player cannot leave it half read.
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(CobraWireframe), findsOneWidget);
    done.complete(3);
    expect(await reading, 3);
    await _frames(tester, 20);
    expect(find.byType(CobraWireframe), findsNothing);
    expect(find.text('again'), findsOneWidget);
  });
}
