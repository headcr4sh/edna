import 'package:edna/debug/app_log.dart' as app;
import 'package:edna/debug/log_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => LogStore.instance.reset());

  test('what is logged reaches the app log, with its level', () async {
    app.log('Watching file', name: 'JsonFile');
    app.log('Cannot read', name: 'JsonFile', level: 900);
    app.log('Broken', level: 1000, error: StateError('x'));
    final entries = await LogStore.instance.query(LogStream.app);
    expect(entries.map((e) => e.message), [
      'Broken',
      '[JsonFile] Cannot read',
      '[JsonFile] Watching file',
    ]);
    expect(entries.map((e) => e.level), [
      LogLevel.error,
      LogLevel.warning,
      LogLevel.info,
    ]);
    expect(entries.first.detail, contains('Bad state: x'));
  });
}
