import 'package:edna/debug/app_log.dart' as app;
import 'package:edna/debug/startup_log.dart';
import 'package:edna/startup_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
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
}
