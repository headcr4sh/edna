import 'package:edna/player_state/place.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _ev(
  final String event, [
  final Map<String, dynamic> fields = const {},
]) => {'timestamp': '2026-12-31T10:00:00Z', 'event': event, ...fields};

const _sol = {
  'StarSystem': 'Sol',
  'SystemAddress': 1,
  'StarPos': [0.0, 0.0, 0.0],
};
const _lave = {
  'StarSystem': 'Lave',
  'SystemAddress': 2,
  'StarPos': [75.75, 48.75, 70.75],
};
const _station = {
  'StationName': 'Galileo',
  'StationType': 'Ocellus',
  'MarketID': 7,
};

void main() {
  test('docked until undocked', () {
    final t = PlaceTracker()
      ..apply(_ev('Location', {..._sol, 'Body': 'Earth', 'BodyID': 4}))
      ..apply(_ev('Docked', {..._sol, ..._station}));
    expect(t.place!.docked, isTrue);
    expect(t.place!.station, 'Galileo');
    expect(t.place!.stationType, 'Ocellus');
    expect(t.place!.marketId, 7);
    expect(t.place!.body, 'Earth');
    // On foot in the station, the ship is still docked.
    t.apply(_ev('Disembark', {..._sol, ..._station, 'OnStation': true}));
    expect(t.place!.docked, isTrue);
    expect(t.apply(_ev('Undocked', _station)), isTrue);
    expect(t.place!.docked, isFalse);
    expect(t.place!.station, isNull);
    expect(t.place!.marketId, isNull);
    expect(t.place!.system, 'Sol');
    expect(t.place!.position!.name, 'Sol');
  });

  test('the last arrival counts, whatever it was', () {
    final t = PlaceTracker()
      ..apply(_ev('FSDJump', {..._sol, 'Body': 'Sol', 'BodyType': 'Star'}))
      ..apply(_ev('CarrierJump', {..._lave, ..._station, 'Docked': true}));
    expect(t.place!.system, 'Lave');
    expect(t.place!.position!.x, 75.75);
    expect(t.place!.body, isNull);
    expect(t.place!.docked, isTrue);
    t.apply(_ev('Location', {..._sol, 'Docked': false}));
    expect(t.place!.system, 'Sol');
    expect(t.place!.docked, isFalse);
    expect(t.place!.station, isNull);
  });

  test('bodies: near them, landed, and gone again', () {
    const moon = {'Body': 'Moon', 'BodyID': 5};
    final t = PlaceTracker()
      ..apply(_ev('FSDJump', _sol))
      ..apply(_ev('ApproachBody', {'StarSystem': 'Sol', ...moon}));
    expect(t.place!.body, 'Moon');
    expect(t.place!.bodyId, 5);
    // The ship left without its pilot.
    expect(
      t.apply(_ev('Liftoff', {'PlayerControlled': false, 'Body': 'Mars'})),
      isFalse,
    );
    expect(
      t.apply(_ev('Touchdown', {'PlayerControlled': true, ...moon})),
      isFalse,
    );
    t.apply(_ev('LeaveBody', {'StarSystem': 'Sol', ...moon}));
    expect(t.place!.body, isNull);
    expect(t.place!.bodyId, isNull);
  });

  test('nothing is told before the first system', () {
    final t = PlaceTracker();
    expect(t.apply(_ev('Undocked', _station)), isFalse);
    expect(t.place, isNull);
    expect(Place.tryFromJson(null), isNull);
  });
}
