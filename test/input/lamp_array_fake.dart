import 'package:edna/input/hidraw.dart' show HidPort;

/// A report descriptor of a LampArray as Microsoft's sample lays it out:
/// reports 1 (attributes), 2 (attributes request), 3 (attributes
/// response), 4 (multi update, 8 lamps), 5 (range update), 6 (control).
List<int> lampArrayDescriptor() {
  List<int> field(
    final List<int> usages,
    final int size,
    final int count, {
    final bool readOnly = false,
  }) => [
    for (final u in usages) ...[0x09, u],
    0x75,
    size,
    0x95,
    count,
    0xb1,
    readOnly ? 0x03 : 0x02,
  ];
  List<int> report(final int id, final int usage, final List<int> body) => [
    0x85,
    id,
    0x09,
    usage,
    0xa1,
    0x02,
    ...body,
    0xc0,
  ];
  return [
    0x05,
    0x59,
    0x09,
    0x01,
    0xa1,
    0x01,
    ...report(1, 0x02, [
      ...field([0x03], 16, 1, readOnly: true),
      ...field([0x04, 0x05, 0x06, 0x07, 0x08], 32, 5, readOnly: true),
    ]),
    ...report(2, 0x20, field([0x21], 16, 1)),
    ...report(3, 0x22, [
      ...field([0x21], 16, 1, readOnly: true),
      ...field([0x23, 0x24, 0x25, 0x27, 0x26], 32, 5, readOnly: true),
      ...field([0x28, 0x29, 0x2a, 0x2b, 0x2c, 0x2d], 8, 6, readOnly: true),
    ]),
    ...report(4, 0x50, [
      ...field([0x03, 0x55], 8, 2),
      ...field([0x21], 16, 8),
      ...field(
        [
          for (var i = 0; i < 8; i++) ...[0x51, 0x52, 0x53, 0x54],
        ],
        8,
        32,
      ),
    ]),
    ...report(5, 0x60, [
      ...field([0x55], 8, 1),
      ...field([0x61, 0x62], 16, 2),
      ...field([0x51, 0x52, 0x53, 0x54], 8, 4),
    ]),
    ...report(6, 0x70, field([0x71], 8, 1)),
    0xc0,
  ];
}

/// A lamp of [FakeLampArray]: where it is and what it is for (1 a key, 2
/// an accent: the edge).
typedef FakeLamp = ({int x, int y, int purposes});

/// A LampArray device as [lampArrayDescriptor] describes it.
class FakeLampArray implements HidPort {
  FakeLampArray(this.lamps);

  final List<FakeLamp> lamps;

  /// The colour each lamp was set to, as RGB.
  final Map<int, int> colours = {};
  bool autonomous = true;
  final updates = <int>[];
  int _asked = 0;
  var closed = false;

  @override
  void setFeature(final List<int> r) {
    if (closed) throw StateError('closed');
    updates.add(r[0]);
    int u16(final int at) => r[at] | r[at + 1] << 8;
    switch (r[0]) {
      case 2:
        _asked = u16(1);
      case 4:
        for (var n = 0; n < r[1]; n++) {
          final at = 19 + 4 * n;
          colours[u16(3 + 2 * n)] = r[at] << 16 | r[at + 1] << 8 | r[at + 2];
        }
      case 5:
        for (var id = u16(2); id <= u16(4); id++) {
          colours[id] = r[6] << 16 | r[7] << 8 | r[8];
        }
      case 6:
        autonomous = r[1] == 1;
    }
  }

  @override
  List<int> getFeature(final int id, final int length) {
    final r = List.filled(length, 0)..[0] = id;
    void put(final int at, final int value, final int bytes) {
      for (var b = 0; b < bytes; b++) {
        r[at + b] = value >> (8 * b) & 0xff;
      }
    }

    if (id == 1) put(1, lamps.length, 2);
    if (id == 3 && _asked < lamps.length) {
      final lamp = lamps[_asked];
      put(1, _asked, 2);
      put(3, lamp.x, 4);
      put(7, lamp.y, 4);
      put(19, lamp.purposes, 4);
      r.setRange(23, 29, [255, 255, 255, 1, 1, 0]);
      _asked++;
    }
    return r;
  }

  @override
  void write(final List<int> report) {}

  @override
  List<int>? read() => null;

  @override
  void close() => closed = true;
}
