import 'package:edna/galaxy_map/catalogue_stats.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a resumed download measures only new work', () {
    final meter = CatalogueMeter(
      100000000,
      offset: 50000000,
      processed: 500000,
      added: 123000,
    );
    final paused = meter.sample(Duration.zero);
    expect(paused.receivedBytes, 50000000);
    expect(meter.progress, 0.5);
    expect(paused.systemsPerSecond, 0);
    meter.receivedBytes += 5000000;
    meter.committed(55000000, 30000, 200);
    final stats = meter.sample(const Duration(seconds: 5));
    expect(stats.megabytesPerSecond, 1);
    expect(stats.systemsPerSecond, 6000);
    expect(stats.remaining, const Duration(seconds: 45));
    expect(stats.processed, 530000);
    expect(stats.added, 123200);
  });

  test('download speed and ETA follow different points in the pipeline', () {
    final meter = CatalogueMeter(100000000);
    final initial = meter.sample(Duration.zero);
    expect(initial.megabytesPerSecond, 0);
    expect(initial.systemsPerSecond, 0);
    expect(initial.remaining, isNull);

    meter.receivedBytes = 25000000;
    meter.committed(5000000, 10000, 0);
    expect(meter.sample(const Duration(seconds: 2)).remaining, isNull);
    meter.committed(10000000, 10000, 900);
    final stats = meter.sample(const Duration(seconds: 5));
    expect(stats.megabytesPerSecond, 5);
    expect(stats.processed, 20000);
    expect(stats.added, 900);
    expect(stats.systemsPerSecond, 4000);
    expect(meter.progress, 0.1);
    expect(stats.remaining, const Duration(seconds: 45));

    // The client has received the whole file, but SQLite is still busy.
    meter.receivedBytes = 100000000;
    final stalled = meter.sample(const Duration(seconds: 10));
    expect(stalled.megabytesPerSecond, 15);
    expect(stalled.systemsPerSecond, 0);
    expect(stalled.remaining, isNull);
    meter.committed(50000000, 30000, 200);
    final writing = meter.sample(const Duration(seconds: 15));
    expect(writing.megabytesPerSecond, 0);
    expect(writing.systemsPerSecond, 6000);
    expect(writing.remaining, const Duration(seconds: 15));

    meter.committed(100000000, 30000, 30);
    final done = meter.sample(const Duration(seconds: 20), finishing: true);
    expect(done.remaining, isNull);
    expect(done.finishing, isTrue);
    expect(meter.progress, lessThan(1));
  });

  test('a change in throughput ages out of the estimate after 30 seconds', () {
    final meter = CatalogueMeter(100000000);
    for (var second = 1; second <= 40; second++) {
      meter.receivedBytes += second <= 10 ? 4000000 : 1000000;
      meter.committed(meter.receivedBytes, second <= 10 ? 40000 : 10000, 0);
      final stats = meter.sample(Duration(seconds: second));
      if (second == 15) {
        expect(stats.megabytesPerSecond, 1);
        expect(stats.systemsPerSecond, 10000);
        expect(stats.remaining, const Duration(seconds: 19));
      }
      if (second == 40) {
        expect(stats.remaining, const Duration(seconds: 30));
      }
    }
  });
}
