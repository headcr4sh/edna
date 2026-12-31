import 'package:edna/data/reported_blocks.dart';
import 'package:edna/data/state_block.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('what is reported while saving is told again', () {
    final block = StateBlock<int>(0, (v) => v);
    final reported = ReportedBlocks()..watch('a', block);
    expect(reported.changes, isEmpty);
    block.update(1);
    final saving = reported.changes.single;
    block.update(2);
    reported.saved(saving);
    expect(reported.changes.single.text, '2');
    reported.saved(reported.changes.single);
    expect(reported.changes, isEmpty);
  });

  test('saved too late, after a reset, it does not bring anything back', () {
    final block = StateBlock<int>(0, (v) => v);
    final reported = ReportedBlocks()..watch('a', block);
    block.update(1);
    final saving = reported.changes.single;
    block.update(0);
    reported
      ..reset()
      ..saved(saving);
    expect(reported.changes, isEmpty);
  });
}
