import 'package:edna/galaxy_map/named_sectors.dart' show namedSectorAt;
import 'package:edna/galaxy_map/sector_names.dart' show sectorName;

// Community SystemAddress and boxel layout documented by EDTS, see doc/edts.md.
// Run on the native server before serialising to clients. System addresses use
// 55 bits, two more than can safely cross the JavaScript number boundary.
const _letters = 26 * 26 * 26;
const _alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
const _masses = 'abcdefgh';

/// The low three bits give the mass code. A larger boxel loses one local
/// coordinate bit per axis, leaving three more bits for its system number.
int systemNumberShift(final int code) => 44 - 3 * code;

/// Pack the fixed sector fields into a small key, independent of mass code.
int systemSector(final int address) {
  final code = address & 7;
  final x = (address >> (37 - 3 * code)) & 127;
  final y = (address >> (24 - 2 * code)) & 63;
  final z = (address >> (10 - code)) & 127;
  return x | y << 7 | z << 14;
}

// Cache one string per encountered sector, never individual system names.
final _sectors = <int, String>{};

/// The spelling shared by all procedural names in a sector.
String sectorLabel(final int id) =>
    _sectors[id] ??= sectorName(id & 127, (id >> 7) & 63, id >> 14);

/// Preserve spelling, named regions, renames and unexpected addresses verbatim.
String? storedSystemName(final int address, final String name) {
  if (address < 0 || address >= 1 << 55) return name;
  final sector = sectorLabel(systemSector(address));
  if (sector.isEmpty || !name.startsWith(sector)) return name;
  return systemName(address, null) == name ? null : name;
}

/// Resolve a database name. Local coordinates always use a stride of 128 in
/// the name, even though they are packed more tightly in the address.
String systemName(final int address, final String? stored) {
  if (stored != null) return stored;
  final code = address & 7;
  final mask = (128 >> code) - 1;
  final x = (address >> (30 - 2 * code)) & mask;
  final y = (address >> (17 - code)) & mask;
  final z = (address >> 3) & mask;
  final index = x | y << 7 | z << 14;
  final n2 = address >> systemNumberShift(code);
  return '${sectorLabel(systemSector(address))} ${_boxel(index, code)}'
      '${index < _letters ? '' : '-'}$n2';
}

/// The part of a name all systems of a boxel share, such as `EN-H d11`.
String _boxel(final int index, final int code) {
  final n1 = index ~/ _letters;
  return '${_alphabet[index % 26]}${_alphabet[index ~/ 26 % 26]}-'
      '${_alphabet[index ~/ 676 % 26]} ${_masses[code]}${n1 == 0 ? '' : n1}';
}

/// The boxel at a position in light years relative to Sol, named as the
/// systems in it are, and its `procedural` name where a hand-named sector
/// takes the place of that.
///
/// It is the largest that fits into [extent] light years, from 10 ly (`a`) up
/// to 640 ly (`g`), or only the sector. Empty outside of the grid.
({String name, String? procedural}) boxelNameAt(
  final ({double x, double y, double z}) position,
  final double extent,
) {
  // The corner of the grid, see [sectorName].
  const cornerX = -49985, cornerY = -40985, cornerZ = -24105;
  final x = position.x - cornerX;
  final y = position.y - cornerY;
  final z = position.z - cornerZ;
  final sector = sectorName(x ~/ 1280, y ~/ 1280, z ~/ 1280);
  if (sector.isEmpty || x < 0 || y < 0 || z < 0) {
    return (name: '', procedural: null);
  }
  var code = 0;
  while (code < 7 && 20 << code <= extent) {
    code++;
  }
  final size = 10 << code;
  String within(final String sector, double x, double y, double z) => code == 7
      ? sector
      : '$sector ${_boxel(x ~/ size | y ~/ size << 7 | z ~/ size << 14, code)}';

  final procedural = within(sector, x % 1280, y % 1280, z % 1280);
  final named = namedSectorAt(position);
  if (named == null) return (name: procedural, procedural: null);
  // Counted from the boxel of the grid its own corner is in.
  return (
    name: within(
      named.name,
      position.x - named.x + (named.x - cornerX) % size,
      position.y - named.y + (named.y - cornerY) % size,
      position.z - named.z + (named.z - cornerZ) % size,
    ),
    procedural: procedural,
  );
}

/// Three boxel letters, optionally followed by a mass code and number.
/// For example, "d11" can start both "d11-96" and "d110".
final class ProceduralPrefix {
  ProceduralPrefix._(this.sector, this._lettersIndex, this._code, this._digits);

  final String sector;
  final int _lettersIndex;
  final int? _code;
  final String _digits;

  static final _pattern = RegExp(
    r'^([a-z]+(?: [a-z]+)?) ([a-z])([a-z])-([a-z])(?: ([a-h])([0-9]{0,10}(?:-[0-9]{0,10})?))?$',
  );

  static ProceduralPrefix? parse(final String text) {
    final match = _pattern.firstMatch(text.toLowerCase());
    if (match == null) return null;
    int letter(int i) => match[i]!.codeUnitAt(0) - 97;
    return ProceduralPrefix._(
      match[1]!,
      letter(2) + 26 * letter(3) + 676 * letter(4),
      match[5] == null ? null : letter(5),
      match[6] ?? '',
    );
  }

  /// Legal boxels only. The numeric part before the hyphen is the quotient
  /// of the local boxel index divided by 26 cubed, omitted when zero.
  Iterable<({int base, String digits})> boxels(final int id) sync* {
    for (var code = _code ?? 0; code <= (_code ?? 7); code++) {
      yield* _boxesForCode(id, code);
    }
  }

  Iterable<({int base, String digits})> _boxesForCode(
    final int id,
    final int code,
  ) sync* {
    final size = 128 >> code;
    for (var index = _lettersIndex; index < size << 14; index += _letters) {
      final x = index & 127;
      final y = (index >> 7) & 127;
      final z = index >> 14;
      if (x >= size || y >= size) continue;
      final quotient = index ~/ _letters;
      final serial = quotient == 0 ? '' : '$quotient-';
      if (!_digits.startsWith(serial) && !serial.startsWith(_digits)) continue;
      final digits = _digits.length > serial.length
          ? _digits.substring(serial.length)
          : '';
      if (digits.contains('-')) continue;
      final base =
          (((id & 127) * size + x) << (30 - 2 * code)) |
          ((((id >> 7) & 63) * size + y) << (17 - code)) |
          (((id >> 14) * size + z) << 3) |
          code;
      yield (base: base, digits: digits);
    }
  }

  /// The single candidate for a complete name, even if its reported position
  /// would place it in a different cell. The catalogue must confirm it exists.
  int? address(final int id) {
    final code = _code;
    if (code == null || _digits.isEmpty || _digits.endsWith('-')) return null;
    final shift = systemNumberShift(code);
    for (final box in boxels(id)) {
      final number = int.tryParse(box.digits);
      if (number != null &&
          number.toString() == box.digits &&
          number < 1 << (55 - shift)) {
        return box.base | (number << shift);
      }
    }
    return null;
  }
}
