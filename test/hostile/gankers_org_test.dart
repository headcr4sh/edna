import 'package:edna/chat/chat_model.dart';
import 'package:edna/chat/commander_info.dart';
import 'package:edna/data/remote_data.dart';
import 'package:edna/hostile/gankers_org.dart';
import 'package:edna/status/chat_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('a commander page, the name one encoded path segment', () {
    expect(
      gankersOrgUrl('Jameson').toString(),
      'https://gankers.org/elite/cmdrs/Jameson',
    );
    expect(
      gankersOrgUrl(' Space Dad ').toString(),
      'https://gankers.org/elite/cmdrs/Space%20Dad',
    );
  });

  test('no name leads anywhere but to gankers.org', () {
    for (final name in [
      'javascript:alert(1)',
      '<script>alert(1)<script>',
      '"><img src=x onerror=alert(1)>',
      'x?redirect=evil.example',
      'x#top',
      '%2e%2e',
      '@evil.example',
    ]) {
      final url = gankersOrgUrl(name)!;
      expect(url.scheme, 'https', reason: name);
      expect(url.host, 'gankers.org', reason: name);
      expect(url.pathSegments, ['elite', 'cmdrs', name], reason: name);
      expect(url.hasQuery, isFalse, reason: name);
      expect(url.hasFragment, isFalse, reason: name);
      expect(url.userInfo, isEmpty, reason: name);
      // The string a browser gets parses back to the same.
      expect(Uri.parse(url.toString()), url, reason: name);
    }
  });

  test('names which could only be meant to escape get no link', () {
    for (final name in [
      '',
      '  ',
      '.',
      '..',
      '../../admin',
      'https://evil.example',
      '<script>alert(1)</script>',
      'x?redirect=https://evil.example',
      r'..\admin',
      'a\nb',
      'a\u0000b',
      'x' * 65,
    ]) {
      expect(gankersOrgUrl(name), isNull, reason: name);
    }
  });

  testWidgets('the comms link to the commander at gankers.org', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatView(
            directory: CommanderDirectory(
              data: RemoteData(persist: false, direct: (_, _) async => null),
            ),
            messages: [
              ChatMessage(
                at: DateTime(2026),
                channel: 'local',
                from: 'Erimus',
                text: 'o7',
              ),
              ChatMessage(
                at: DateTime(2026),
                channel: 'local',
                from: '..',
                text: 'hi',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('cmdr-gankers-Erimus')), findsOneWidget);
    // The details stay where they were.
    expect(find.byKey(const ValueKey('cmdr-Erimus')), findsOneWidget);
    expect(find.byKey(const ValueKey('cmdr-gankers-..')), findsNothing);
  });
}
