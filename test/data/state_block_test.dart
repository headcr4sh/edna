import 'package:edna/data/state_block.dart';
import 'package:edna/network/game_state_sync.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  StateBlock<List<int>> block() => StateBlock(
    const [],
    (v) => {
      'v': [...v],
    },
  );

  test('counts a change only if the JSON says something else', () {
    final b = block();
    expect(b.update([]), isFalse, reason: 'what it started with');
    expect(b.revision, 0);
    expect(b.update([1]), isTrue);
    final json = b.json;
    expect(b.update([1]), isFalse);
    expect(b.revision, 1);
    expect(b.json, same(json));
    expect(b.text, '{"v":[1]}');
  });

  test('notices a value changed in place', () {
    final list = [1];
    final b = block()..update(list);
    list.add(2);
    expect(b.update(list), isTrue);
    expect(b.text, '{"v":[1,2]}');
  });

  test('a value set directly is another one', () {
    final b = block()..update([1]);
    b.value = [2];
    expect(b.revision, 2);
    expect(b.text, '{"v":[2]}');
  });

  test('a block which is the same object is not encoded again', () {
    final counting = _Counting();
    final sender = GameStateSender();
    Map<String, Object?> state(final Object block, final int other) => {
      'sections': <String, Object?>{'block': block},
      'other': other,
    };
    sender.update(state(counting, 1));
    final encoded = counting.count;
    expect(sender.update(state(counting, 1)), isNull);
    expect(sender.update(state(counting, 2)), isNot(contains('block')));
    expect(counting.count, encoded);
    expect(sender.answer(const {}), contains('sections/block'));
  });
}

class _Counting {
  int count = 0;
  Object? toJson() => {'n': ++count};
}
