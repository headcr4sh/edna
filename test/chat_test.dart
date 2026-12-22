import 'dart:async' show Completer;

import 'package:edna/chat/chat_model.dart';
import 'package:edna/chat/commander_info.dart';
import 'package:edna/data/remote_data.dart';
import 'package:edna/hostile/hostile_model.dart';
import 'package:edna/l10n/dates.dart' show formatClock;
import 'package:edna/network/protocol.dart';
import 'package:edna/network/response_cache.dart' show ResponseCache;
import 'package:edna/player_journal/player_journal.dart';
import 'package:edna/navigation.dart' show appBarSubtext;
import 'package:edna/status/chat_page.dart';
import 'package:edna/status/commander_details_page.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:edna/widgets/elite_spinner.dart' show EliteSpinner;
import 'package:edna/widgets/pilot_widgets.dart';
import 'package:flutter_test/flutter_test.dart';

PlayerJournalEventRecord ev(String event, Map<String, dynamic> fields) =>
    PlayerJournalEventRecord.fromJson({
      'timestamp': '2026-01-01T10:00:00Z',
      'event': event,
      ...fields,
    });

/// Keeps answers by the clock of the test: SQLite does not run in the fake
/// time of a widget test.
class _MemoryCache extends Fake implements ResponseCache {
  _MemoryCache(this.now);

  final DateTime Function() now;
  final _kept = <String, (DateTime, Map<String, Object?>)>{};

  @override
  Future<Map<String, Object?>?> read(
    final String key, {
    final Duration? maxAge,
  }) async => switch (_kept[key]) {
    (final at, final body) when now().difference(at) < maxAge! => body,
    _ => null,
  };

  @override
  Future<void> write(final String key, final Map<String, Object?> body) async =>
      _kept[key] = (now(), body);
}

void main() {
  test('chat lines are taken from ReceiveText and SendText', () {
    final log = ChatLog();
    log.apply(
      ev('ReceiveText', {
        'From': 'Erimus',
        'Message': 'o7',
        'Channel': 'local',
      }),
    );
    log.apply(
      ev('ReceiveText', {
        'From': r'$ShipName_Police_Federation;',
        'From_Localised': 'System Authority Vessel',
        'Message': 'Stop',
        'Channel': 'npc',
      }),
    );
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

  test(
    'a commander is asked about at EDSM once, then answered from cache',
    () async {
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
    },
  );

  testWidgets('the chat page filters by search', (tester) async {
    var asked = 0;
    final inara = <String>[];
    final data = RemoteData(
      persist: false,
      direct: (kind, params) async {
        if (kind == DataKind.inaraCommander) {
          inara.add('${params['name']}');
          return params['name'] == 'Erimus'
              ? {
                  'name': 'Erimus',
                  'avatar': 'https://inara.cz/data/users/1/1x1.jpg',
                }
              : null;
        }
        asked++;
        return {
          'ranksVerbose': {'Explore': 'Elite'},
        };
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
    // Who writes in chat is not looked up at EDSM: only who the player opens.
    expect(asked, 0);
    // At Inara, for the picture beside what they wrote: once each.
    expect(inara, unorderedEquals(['Erimus', 'Hades']));
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('chat-avatar-Erimus')),
        matching: find.byType(Image),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('chat-avatar-Hades')),
        matching: find.byType(Image),
      ),
      findsNothing,
    );
    // No pre-defined filters any more: the search is the filter.
    expect(find.byType(FilterChip), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('chat-search')), 'hades');
    await tester.pumpAndSettle();
    expect(find.text('fly safe'), findsOneWidget);
    expect(find.text('o7 hello'), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('chat-search')), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('No message matches.'), findsOneWidget);
  });

  test('where a commander was last seen, from EDSM', () {
    final p = CommanderPosition.fromEdsm({
      'msgnum': 100,
      'system': 'Sol',
      'isDocked': true,
      'station': 'Abraham Lincoln',
      'date': '2026-12-08 12:30:00',
      'coordinates': {'x': 0, 'y': 0, 'z': 0},
      'url': 'https://www.edsm.net/en/user/profile/id/1/cmdr/Erimus',
    })!;
    expect(p.system, 'Sol');
    expect(p.station, 'Abraham Lincoln');
    expect(p.at, DateTime.utc(2026, 12, 8, 12, 30));
    expect(p.x, 0);
    expect(CommanderPosition.fromEdsm({'msgnum': 203}), isNull);
    expect(dataTtl(DataKind.edsmCommanderPosition), const Duration(minutes: 5));
  });

  testWidgets('from a message to the commander and back to their messages', (
    tester,
  ) async {
    final data = RemoteData(
      persist: false,
      direct: (kind, params) async => switch (kind) {
        DataKind.edsmCommanderPosition => {
          'system': 'Sol',
          'date': '2026-12-08 12:30:00',
        },
        _ => {
          'ranksVerbose': {'Explore': 'Elite', 'Combat': 'Dangerous'},
          'progress': {'Explore': 47},
        },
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
    await tester.tap(find.byKey(const ValueKey('cmdr-Erimus')));
    await tester.pumpAndSettle();
    // As on the page of the player's own commander: circles, by EDSM.
    expect(find.byType(PilotHeader), findsOneWidget);
    expect(find.text('ERIMUS'), findsOneWidget);
    expect(find.byType(RankGauge), findsNWidgets(2));
    expect(find.text('47%'), findsOneWidget);
    expect(find.text('–'), findsOneWidget, reason: 'no progress told');
    expect(find.text('Elite'), findsOneWidget);
    expect(find.text('Dangerous'), findsOneWidget);
    expect(find.text('Sol'), findsOneWidget);

    // Back: the chat as it was.
    await tester.tap(find.byKey(const ValueKey('commander-back')));
    await tester.pumpAndSettle();
    expect(find.text('fly safe'), findsOneWidget);

    // A commander looked up by name.
    await tester.tap(find.byKey(const ValueKey('lookup-commander')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('lookup-name')),
      'CMDR Hades',
    );
    await tester.tap(find.byKey(const ValueKey('lookup-go')));
    await tester.pumpAndSettle();
    expect(find.text('HADES'), findsOneWidget);
  });

  testWidgets(
    'what is kept of a commander shows while EDSM is asked again',
    (tester) async {
      var now = DateTime(2026, 12, 22);
      final edsm = Completer<void>();
      final asked = <DataKind>[];
      final data = RemoteData(
        cache: _MemoryCache(() => now),
        direct: (kind, params) async {
          asked.add(kind);
          if (asked.length > 3) await edsm.future;
          return switch (kind) {
            DataKind.edsmCommander => {
              'ranksVerbose': {
                'Combat': edsm.isCompleted ? 'Deadly' : 'Dangerous',
              },
            },
            DataKind.edsmCommanderPosition => {
              'system': edsm.isCompleted ? 'Achenar' : 'Sol',
              'url': 'https://www.edsm.net/en/user/profile/id/1/cmdr/Kayahr',
            },
            DataKind.inaraCommander => {
              'name': 'Kayahr',
              'url': 'https://inara.cz/elite/cmdr/1/',
            },
            _ => null,
          };
        },
      );
      Future<void> open(final String name) => tester.pumpWidget(
        MaterialApp(
          home: CommanderDetailsPage(
            key: UniqueKey(),
            name: name,
            directory: CommanderDirectory(data: data),
          ),
        ),
      );
      await open('Kayahr');
      await tester.pumpAndSettle();
      expect(asked, hasLength(3));
      // The heading holds where they were seen and links to their pages.
      final header = find.byType(PilotHeader);
      expect(
        tester
            .widgetList<PilotLink>(find.byType(PilotLink))
            .map((l) => '${l.url}'),
        [
          'https://inara.cz/elite/cmdr/1/',
          'https://www.edsm.net/en/user/profile/id/1/cmdr/Kayahr',
          'https://gankers.org/elite/cmdrs/Kayahr',
        ],
      );
      expect(
        find.descendant(of: header, matching: find.byType(PilotLink)),
        findsNWidgets(3),
      );
      expect(
        find.descendant(of: header, matching: find.text('Sol')),
        findsOneWidget,
      );

      // However the name is written, it is the same commander.
      await open('kayahr');
      await tester.pumpAndSettle();
      expect(find.text('Dangerous'), findsOneWidget);
      expect(asked, hasLength(3));

      now = now.add(const Duration(hours: 2));
      await open('Kayahr');
      await tester.pump(const Duration(milliseconds: 10));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(EliteSpinner), findsNothing);
      expect(find.text('Dangerous'), findsOneWidget);
      expect(find.text('Sol'), findsOneWidget);

      edsm.complete();
      await tester.pumpAndSettle();
      expect(find.text('Deadly'), findsOneWidget);
      expect(find.text('Achenar'), findsOneWidget);
      expect(asked, hasLength(5), reason: 'ranks and position, once each');
    },
  );

  test('NPCs are told apart: stations, authorities, ships and events', () {
    final log = ChatLog();
    void receive(final Map<String, dynamic> fields) =>
        log.apply(ev('ReceiveText', {'Channel': 'npc', ...fields}));
    // As the game writes them (seen in real journals).
    receive({
      'From': '',
      'Message': r'$COMMS_entered:#name=Lyncis Sector KM-W c1-10;',
      'Message_Localised': 'Entered Channel: Lyncis Sector KM-W c1-10',
    });
    receive({
      'From': r'$npc_name_decorate:#name=Christopher Pollard;',
      'From_Localised': 'Christopher Pollard',
      'Message': r'$Commuter_AuthorityScan04;',
      'Message_Localised': 'Is this really necessary?',
    });
    receive({
      'From': 'Kayahr Enterprise',
      'Message': r'$STATION_NoFireZone_entered;',
      'Message_Localised': 'No fire zone entered.',
    });
    receive({
      'From': r'$CHAT_System;',
      'From_Localised': 'System',
      'Message': r'$HumanoidEmote_DefaultMessage:#player=x;',
      'Message_Localised': 'CMDR Jameson pointed',
    });
    receive({
      'From': r'$ShipName_Police_Federation;',
      'From_Localised': 'System Authority Vessel',
      'Message': r'$Police_StartPatrol03;',
      'Message_Localised': 'Patrolling.',
    });
    receive({
      'From': r'$npc_name_decorate:#name=Eleanor Read;',
      'From_Localised': 'Eleanor Read',
      'Message': r'$Pirate_OnStartScanCargo07;',
      'Message_Localised': 'Hand over the cargo.',
    });
    log.apply(
      ev('ReceiveText', {
        'From': r'$cmdr_decorate:#name=Jameson;',
        'Message': 'o7',
        'Channel': 'local',
      }),
    );
    final m = log.messages;
    expect(m.map((e) => e.kind), [
      ChatKind.event,
      ChatKind.ship,
      ChatKind.station,
      ChatKind.event,
      ChatKind.authority,
      ChatKind.ship,
      ChatKind.commander,
    ]);
    expect(m[1].role, 'Commuter');
    expect(m[1].from, 'Christopher Pollard');
    expect(m[1].commander, isNull, reason: 'NPCs are not looked up at EDSM');
    expect(m[5].role, 'Pirate');
    expect(m[6].commander, 'Jameson');
    // Kinds and roles reach clients.
    final back = ChatLog.messagesFromJson(log.toJson());
    expect(back.map((e) => e.kind), m.map((e) => e.kind));
    expect(back[5].role, 'Pirate');
    // Servers before kinds: an NPC stays an NPC.
    expect(
      ChatMessage.tryFromJson({
        'at': '2026-01-01T10:00:00Z',
        'channel': 'npc',
        'from': 'x',
        'text': 'y',
        'npc': true,
      })!.kind,
      ChatKind.npc,
    );
  });

  testWidgets('events are lines, not bubbles; NPCs say what they are', (
    tester,
  ) async {
    final at = DateTime.utc(2026, 1, 1, 10);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatView(
            directory: CommanderDirectory(
              data: RemoteData(persist: false, direct: (_, _) async => {}),
            ),
            messages: [
              ChatMessage(
                at: at,
                channel: 'npc',
                from: '',
                text: 'Entered Channel: Sol',
                kind: ChatKind.event,
              ),
              ChatMessage(
                at: at.add(const Duration(minutes: 1)),
                channel: 'npc',
                from: 'Eleanor Read',
                text: 'Hand over the cargo.',
                kind: ChatKind.ship,
                role: 'Pirate',
              ),
              ChatMessage(
                at: at.add(const Duration(minutes: 2)),
                channel: 'npc',
                from: 'Abraham Lincoln',
                text: 'No fire zone entered.',
                kind: ChatKind.station,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final event = find.textContaining('Entered Channel: Sol');
    expect(event, findsOneWidget);
    expect(find.ancestor(of: event, matching: find.byType(Card)), findsNothing);
    // The rules reach both edges alike.
    final rules = find.byKey(const ValueKey('chat-event-rule'));
    expect(rules, findsNWidgets(2));
    final list = tester.getRect(find.byKey(const PageStorageKey('comms')));
    final left = tester.getRect(rules.first),
        right = tester.getRect(rules.last);
    expect(left.left - list.left, closeTo(list.right - right.right, 0.5));
    expect(left.width, closeTo(right.width, 0.5));
    expect(left.width, greaterThan(20));
    expect(find.textContaining('Pirate'), findsOneWidget);
    expect(find.textContaining('Station'), findsOneWidget);
    expect(
      find.ancestor(
        of: find.text('Hand over the cargo.'),
        matching: find.byType(Card),
      ),
      findsOneWidget,
    );
  });

  group('times', () {
    // The journal writes UTC; what is shown is the time of the device.
    final utc = DateTime.utc(2026, 1, 1, 10);
    String hhmm(final DateTime t) =>
        '${t.hour.toString().padLeft(2, '0')}:'
        '${t.minute.toString().padLeft(2, '0')}';

    test('journal timestamps are read as UTC', () {
      final m = ChatLog().apply(
        ev('ReceiveText', {
          'From': 'Erimus',
          'Message': 'o7',
          'Channel': 'local',
        }),
      )!;
      expect(m.at.isUtc, isTrue);
      expect(m.at, utc);
    });

    test('the time survives the way to a client in another zone', () {
      for (final at in [utc, utc.toLocal()]) {
        final json = ChatMessage(
          at: at,
          channel: 'local',
          from: 'Erimus',
          text: 'o7',
        ).toJson();
        expect(json['at'], '2026-01-01T10:00:00.000Z');
        final back = ChatMessage.tryFromJson(json)!;
        expect(back.at.isAtSameMomentAs(utc), isTrue);
      }
    });

    testWidgets('a message shows the local time of the device', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChatView(
              directory: CommanderDirectory(
                data: RemoteData(
                  persist: false,
                  direct: (kind, params) async => const {},
                ),
              ),
              messages: [
                ChatMessage(
                  at: utc,
                  channel: 'local',
                  from: 'Erimus',
                  text: 'o7',
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining(hhmm(utc.toLocal())),
        findsWidgets,
        reason: 'local ${hhmm(utc.toLocal())}, UTC ${hhmm(utc)}',
      );
    });

    test('the age of the last message received', () {
      final storage = SessionStorage();
      addTearDown(() => storage.chat = const []);
      ChatMessage received(final Duration ago) => ChatMessage(
        // In UTC, as the journal writes it.
        at: DateTime.now().toUtc().subtract(ago),
        channel: 'local',
        from: 'Erimus',
        text: 'o7',
      );
      storage.chat = [received(const Duration(seconds: 10))];
      expect(appBarSubtext('comms'), 'Last message just now');
      storage.chat = [
        received(const Duration(hours: 3)),
        received(const Duration(minutes: 5, seconds: 10)),
      ];
      expect(appBarSubtext('comms'), 'Last message 5 min ago');
      storage.chat = [received(const Duration(hours: 3, minutes: 2))];
      expect(appBarSubtext('comms'), 'Last message 3 h ago');
      // Own messages are not received.
      storage.chat = [
        received(const Duration(hours: 3, minutes: 2)),
        ChatMessage(
          at: DateTime.now().toUtc(),
          channel: 'local',
          from: 'You',
          text: 'o7',
          own: true,
        ),
      ];
      expect(appBarSubtext('comms'), 'Last message 3 h ago');
    });
  });

  testWidgets('the commanders around are listed, the hostile ones in red', (
    tester,
  ) async {
    final seen = DateTime.utc(2026, 1, 1, 10);
    final report = HostileReport(
      hostiles: [
        HostileCommander(
          name: 'Jameson',
          reason: HostileReason.repeatedKills,
          since: seen,
        ),
      ],
      nearby: [
        NearbyCommander(name: 'Jameson', seen: seen, ship: 'Anaconda'),
        NearbyCommander(name: 'Erimus', seen: seen),
      ],
      friends: [
        Friend(name: 'Kayahr', status: FriendStatus.online, at: seen),
        Friend(name: 'Bob', status: FriendStatus.unknown, at: seen),
      ],
    );
    Future<void> show(final double width) async {
      tester.view.physicalSize = Size(width, 700);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChatView(messages: const [], nearby: report),
          ),
        ),
      );
    }

    addTearDown(tester.view.reset);
    await show(1000);
    expect(find.byKey(const ValueKey('nearby-side')), findsOneWidget);
    expect(find.byKey(const ValueKey('nearby-commanders')), findsNothing);
    final hostile = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const ValueKey('nearby-jameson')),
        matching: find.text('CMDR Jameson'),
      ),
    );
    expect(hostile.style?.color, EdnaTheme.danger);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('nearby-jameson')),
        matching: find.textContaining('Hostile commander · Anaconda'),
      ),
      findsOneWidget,
    );
    final friendly = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const ValueKey('nearby-erimus')),
        matching: find.text('CMDR Erimus'),
      ),
    );
    expect(friendly.style?.color, isNot(EdnaTheme.danger));

    // Friends, with what the game told.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('friend-kayahr')),
        matching: find.text('online since ${formatClock(seen)}'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('friend-bob')),
        matching: find.text('status unknown'),
      ),
      findsOneWidget,
    );

    // Narrow: behind a button, red while a hostile commander is around.
    await show(500);
    expect(find.byKey(const ValueKey('nearby-side')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('nearby-commanders')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('nearby-jameson')), findsOneWidget);
  });
}
