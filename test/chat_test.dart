import 'package:edna/chat/chat_model.dart';
import 'package:edna/chat/commander_info.dart';
import 'package:edna/data/remote_data.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/status/chat_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

PlayerJournalEventRecord ev(String event, Map<String, dynamic> fields) =>
    PlayerJournalEventRecord.fromJson({
      'timestamp': '2026-01-01T10:00:00Z',
      'event': event,
      ...fields,
    });

void main() {
  test('chat lines are taken from ReceiveText and SendText', () {
    final log = ChatLog();
    log.apply(ev('ReceiveText', {
      'From': 'Erimus',
      'Message': 'o7',
      'Channel': 'local',
    }));
    log.apply(ev('ReceiveText', {
      'From': r'$ShipName_Police_Federation;',
      'From_Localised': 'System Authority Vessel',
      'Message': 'Stop',
      'Channel': 'npc',
    }));
    log.apply(ev('SendText', {'To': 'wing', 'Message': 'hello', 'Sent': true}));
    log.apply(ev('SendText', {'To': 'Erimus', 'Message': 'psst'}));
    final m = log.messages;
    expect(m.map((e) => e.channel), ['local', 'npc', 'wing', 'player']);
    expect(m[0].commander, 'Erimus');
    expect(m[1].npc, isTrue);
    expect(m[1].commander, isNull);
    expect(m[2].own, isTrue);
    expect(m[3].to, 'Erimus');
    expect(ChatLog.messagesFromJson(log.toJson()).length, 4);
    expect(cleanCommanderName(r'$cmdr_decorate:#name=Jameson;'), 'Jameson');
    expect(cleanCommanderName('CMDR Jameson'), 'Jameson');
  });

  test('a commander is asked about at EDSM once, then answered from cache', () async {
    var asked = 0;
    final data = RemoteData(
      persist: false,
      direct: (kind, params) async {
        asked++;
        expect(kind, DataKind.edsmCommander);
        return {
          'msgnum': 100,
          'ranksVerbose': {'Explore': 'Elite', 'Combat': 'Dangerous'},
          'progress': {'Explore': 47},
        };
      },
    );
    final directory = CommanderDirectory(data: data);
    final first = await directory.lookup('Erimus');
    await directory.lookup('Erimus');
    expect(asked, 1);
    expect(first.ranks['Explore'], 'Elite');
    expect(first.progress['Explore'], 47);
    expect(dataTtl(DataKind.edsmCommander), const Duration(minutes: 60));
    expect(CommanderInfo.fromEdsm({'msgnum': 203}).isEmpty, isTrue);
  });

  testWidgets('the chat page filters by channel and search', (tester) async {
    final data = RemoteData(
      persist: false,
      direct: (kind, params) async => {
        'ranksVerbose': {'Explore': 'Elite'},
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatView(
            directory: CommanderDirectory(data: data),
            messages: [
              ChatMessage(
                at: DateTime(2026),
                channel: 'local',
                from: 'Erimus',
                text: 'o7 hello',
              ),
              ChatMessage(
                at: DateTime(2026),
                channel: 'wing',
                from: 'Hades',
                text: 'fly safe',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('o7 hello'), findsOneWidget);
    expect(find.text('fly safe'), findsOneWidget);
    expect(find.byKey(const ValueKey('rank-Erimus-Explore')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('channel-wing')));
    await tester.pumpAndSettle();
    expect(find.text('fly safe'), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('chat-search')), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('No message matches.'), findsOneWidget);
  });
}
