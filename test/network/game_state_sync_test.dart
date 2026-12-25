import 'dart:convert';

import 'package:edna/network/game_state_sync.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<String, Object?> state({
    final int flags = 0,
    final List<Object?> visited = const [],
    final Map<String, Object?> sections = const {},
  }) => {
    'type': 'gameState',
    'loading': false,
    'status': {'flags': flags},
    'journal': {
      'Commander': {'Name': 'Test'},
    },
    'galaxy': {'visited': visited},
    'sections': sections,
  };
  final systems = [
    for (var i = 0; i < 1000; i++) {'name': 'System $i', 'x': i},
  ];

  test('patches lead to the same JSON, in the same order', () {
    for (final (old, next) in <(Object?, Object?)>[
      (1, 2),
      (null, <String, Object?>{}),
      ({'a': 1}, {'a': null}),
      ({'a': 1, 'c': 3}, {'a': 1, 'b': 2, 'c': 3}),
      ({'a': 1, 'b': 2}, {'b': 2}),
      ({'a': 1, 'b': 2}, {'b': 2, 'a': 1}),
      (<Object?>[], [1]),
      ([1], <Object?>[]),
      ([1, 1, 2], [1, 2, 1, 1]),
      ([1, 2, 3, 4], [2, 3, 4, 5]),
      ([1, 2, 3], [0, 1, 2]),
      ([1, 2, 3], [1, 9, 3]),
    ]) {
      final patch = jsonDecode(jsonEncode(diffJson(old, next)));
      expect(jsonEncode(patchJson(old, patch)), jsonEncode(next));
      expect(diffJson(next, jsonDecode(jsonEncode(next))), isNull);
    }
  });

  test('only what changed is sent', () {
    final sender = GameStateSender()..update(state(visited: systems));
    final receiver = GameStateReceiver();
    Map<String, String> have() =>
        GameStateSync.tryDecodeRequest(receiver.request())!;

    final first = sender.answer(have());
    expect(receiver.apply(first)!['galaxy'], {'visited': systems});

    expect(sender.update(state(visited: systems)), isNull);
    final status = sender.update(state(flags: 1, visited: systems))!;
    expect(status.length, lessThan(150));
    expect(receiver.apply(status)!['status'], {'flags': 1});

    final more = [
      ...systems,
      {'name': 'New', 'x': 1},
    ];
    final jump = sender.update(state(flags: 1, visited: more))!;
    expect(jump.length, lessThan(200));
    expect(receiver.apply(jump)!['galaxy'], {'visited': more});

    // Sections come and go.
    receiver.apply(
      sender.update(state(flags: 1, visited: more, sections: {'edcas': true}))!,
    );
    final gone = receiver.apply(
      sender.update(state(flags: 1, visited: more))!,
    )!;
    expect(gone['sections'], isEmpty);
    expect(gone['journal'], {
      'Commander': {'Name': 'Test'},
    });
  });

  test('a client which comes back gets only what it missed', () {
    final receiver = GameStateReceiver();
    final sender = GameStateSender()..update(state(visited: systems));
    receiver.apply(sender.answer(const {}));
    // The server was restarted meanwhile: the content counts, not the run.
    final restarted = GameStateSender()
      ..update(state(flags: 2, visited: systems));
    final answer = restarted.answer(
      GameStateSync.tryDecodeRequest(receiver.request())!,
    );
    expect(answer.length, lessThan(200));
    final json = receiver.apply(answer)!;
    expect(json['status'], {'flags': 2});
    expect(json['galaxy'], {'visited': systems});
  });

  test('a delta which does not fit makes the client ask for everything', () {
    final sender = GameStateSender()..update(state(visited: systems));
    final receiver = GameStateReceiver();
    final delta = sender.update(state(visited: systems.sublist(1)))!;
    expect(receiver.apply(delta), isNull);
    expect(GameStateSync.tryDecodeRequest(receiver.request()), isEmpty);
  });

  test('other messages are no requests', () {
    expect(GameStateSync.tryDecodeRequest('{"type":"keyPress"}'), isNull);
    expect(GameStateSync.tryDecodeRequest('{"type":"stateSync"'), isNull);
    expect(GameStateSync.tryDecodeRequest('{"type":"stateSync"}'), isNull);
  });
}
