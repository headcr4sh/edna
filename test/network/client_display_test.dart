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
    const display = ClientDisplay(
      section: NavSection.nav,
      orientation: ClientOrientation.landscape,
    );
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
      ClientDisplay.fromJson({'section': 'future', 'orientation': 'tilted'}),
      ClientDisplay.standard,
    );
    expect(ClientDisplay.fromJson('nonsense'), ClientDisplay.standard);
  });

  test('is remembered per server', () {
    const display = ClientDisplay(page: 'codex');
    final text = rememberDisplay(display, 'server-1');
    expect(rememberedDisplay(text, 'server-1'), display);
    expect(rememberedDisplay(text, 'server-2'), ClientDisplay.standard);
    expect(rememberedDisplay(null, 'server-1'), ClientDisplay.standard);
    expect(rememberedDisplay('{', 'server-1'), ClientDisplay.standard);
  });
}
