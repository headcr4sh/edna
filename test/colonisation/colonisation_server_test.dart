import 'package:edna/colonisation/colonisation_tracker.dart';
import 'package:edna/network/protocol.dart' show ColonisationRequestMessage;
import 'package:edna/status/session_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the server removes a site on request, and its state says so', () async {
    final storage = SessionStorage()..clear();
    storage.colonisationPart.apply({
      'timestamp': '2025-04-11T08:01:00Z',
      'event': 'ColonisationConstructionDepot',
      'MarketID': 42,
      'ConstructionProgress': 0.5,
      'ConstructionComplete': false,
      'ResourcesRequired': <Object>[],
    });
    await storage.colonisationPart.handle(
      const ColonisationRequestMessage(ColonisationOp.remove, {'marketId': 41}),
    );
    // Nothing of the kind: nothing changes.
    expect(storage.colonisation.depots, hasLength(1));
    await storage.colonisationPart.handle(
      const ColonisationRequestMessage(ColonisationOp.remove, {'marketId': 42}),
    );
    expect(storage.colonisation.depots, isEmpty);
    expect(storage.colonisation.depots, isEmpty);
    expect(storage.colonisation.removed.keys, [42]);
    await storage.colonisationPart.handle(
      const ColonisationRequestMessage(ColonisationOp.remove, {
        'marketId': 'x',
      }),
    );
  });
}
