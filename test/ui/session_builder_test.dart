import 'package:edna/chat/chat_model.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/widgets/session_builder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('builds again only when what it shows is another one', (
    tester,
  ) async {
    final session = (await tester.runAsync(
      () async => SessionStorage()..clear(),
    ))!;
    addTearDown(session.clear);
    final also = ValueNotifier(0);
    var built = 0;
    await tester.pumpWidget(
      SessionBuilder(
        shows: (s) => [s.chat, s.isGameRunning],
        also: also,
        builder: (_, _) {
          built++;
          return const SizedBox();
        },
      ),
    );
    expect(built, 1);
    // Something else changed.
    session.notifyListeners();
    await tester.pump();
    expect(built, 1);
    session
      ..chat = <ChatMessage>[]
      ..notifyListeners();
    await tester.pump();
    expect(built, 2);
    also.value++;
    await tester.pump();
    expect(built, 3);
    await tester.pumpWidget(const SizedBox());
    session
      ..chat = <ChatMessage>[]
      ..notifyListeners();
    expect(tester.takeException(), isNull);
  });
}
