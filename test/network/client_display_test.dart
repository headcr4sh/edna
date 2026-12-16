import 'package:edna/nav_structure.dart';
import 'package:edna/network/client_display.dart';
import 'package:edna/network/protocol.dart' show ClientDisplayMessage;
import 'package:edna/network/trust.dart' show PairedPeer;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the whole app constrains nothing', () {
    final memory = SectionMemory();
    expect(ClientDisplay.standard.constrain('fleet', memory), 'fleet');
    expect(ClientDisplay.standard.allows('codex'), isTrue);
    expect(ClientDisplay.standard.showsSections, isTrue);
    expect(ClientDisplay.standard.showsPages, isTrue);
  });

  test('a section keeps the player among its pages', () {
    final memory = SectionMemory()..remember('wing');
    const display = ClientDisplay(section: NavSection.cmdr);
    expect(display.showsSections, isFalse);
    expect(display.showsPages, isTrue);
    expect(display.constrain('missions', memory), 'missions');
    // Elsewhere: back to the page last had there.
    expect(display.constrain('route', memory), 'wing');
    expect(display.allows('fleet'), isTrue);
    expect(display.allows('route'), isFalse);
    expect(display.allows('preferences'), isFalse);
  });

  test('a page is all there is', () {
    const display = ClientDisplay(page: 'missions');
    expect(display.showsSections, isFalse);
    expect(display.showsPages, isFalse);
    expect(display.pinnedSection, NavSection.cmdr);
    expect(display.constrain('route', SectionMemory()), 'missions');
    expect(display.allows('missions'), isFalse);
  });

  test('survives the protocol and the list of paired clients', () {
    const display = ClientDisplay(section: NavSection.nav);
    final message = ClientDisplayMessage.tryDecode(
      const ClientDisplayMessage(display).encode(),
    );
    expect(message?.display, display);
    final peer = PairedPeer.tryFromJson(
      const PairedPeer(
        id: 'a',
        name: 'Tablet',
        fingerprint: 'f',
        display: display,
      ).toJson(),
    );
    expect(peer?.display, display);
    // Older entries have none.
    expect(
      PairedPeer.tryFromJson({
        'id': 'a',
        'name': 'b',
        'fingerprint': 'c',
      })?.display,
      ClientDisplay.standard,
    );
  });

  test('what is not understood shows more, not less', () {
    expect(
      ClientDisplay.fromJson({'page': 'preferences'}),
      ClientDisplay.standard,
    );
    expect(
      ClientDisplay.fromJson({'section': 'future'}),
      ClientDisplay.standard,
    );
    expect(ClientDisplay.fromJson('nonsense'), ClientDisplay.standard);
  });

  test('is remembered per server', () {
    restoreDisplay(null, 'server-1');
    followServerDisplay(const ClientDisplay(page: 'codex'));
    clientDisplay.value = const ClientDisplay(section: NavSection.cmdr);
    final text = rememberDisplay('server-1');

    restoreDisplay(text, 'server-1');
    expect(clientDisplay.value, const ClientDisplay(section: NavSection.cmdr));
    expect(serverDisplay.value, const ClientDisplay(page: 'codex'));
    restoreDisplay(text, 'server-2');
    expect(clientDisplay.value, ClientDisplay.standard);
    expect(serverDisplay.value, ClientDisplay.standard);
    restoreDisplay('{', 'server-1');
    expect(clientDisplay.value, ClientDisplay.standard);
    // Written before the client chose for itself: shown as suggested.
    restoreDisplay('{"server":"server-1","page":"codex"}', 'server-1');
    expect(clientDisplay.value, const ClientDisplay(page: 'codex'));
    expect(serverDisplay.value, const ClientDisplay(page: 'codex'));
    restoreDisplay(null, 'server-1');
  });

  test('the client decides; the server suggests', () {
    restoreDisplay(null, 'server-1');
    const missions = ClientDisplay(page: 'missions');
    followServerDisplay(missions);
    expect(clientDisplay.value, missions);
    // The player chooses otherwise: told the same again on the next
    // connect, the client keeps its choice.
    clientDisplay.value = ClientDisplay.standard;
    followServerDisplay(missions);
    expect(clientDisplay.value, ClientDisplay.standard);
    // A new suggestion is followed.
    const nav = ClientDisplay(section: NavSection.nav);
    followServerDisplay(nav);
    expect(clientDisplay.value, nav);
    restoreDisplay(null, 'server-1');
  });
}
