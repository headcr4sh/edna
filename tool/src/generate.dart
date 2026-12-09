// Helpers of the generators in tool/: reading CSV, writing Dart source.

import 'dart:io';

/// The root of the repository: the parent of tool/.
final Directory repository = File.fromUri(Platform.script).parent.parent;

/// [path] below the repository.
File repositoryFile(final String path) => File('${repository.path}/$path');

/// The rows of a CSV file with a header line, as maps from column name to
/// value. Quoted fields (`"a, b"`, `""` for a quote) are read as RFC 4180
/// has them.
List<Map<String, String>> readCsv(final String path) {
  final rows = parseCsv(File(path).readAsStringSync());
  if (rows.isEmpty) return const [];
  final header = rows.first;
  return [
    for (final row in rows.skip(1))
      if (row.length > 1 || row.first.isNotEmpty)
        {
          for (final (i, name) in header.indexed)
            name: i < row.length ? row[i] : '',
        },
  ];
}

/// The fields of each line of [text].
List<List<String>> parseCsv(final String text) {
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var quoted = false;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (quoted) {
      if (c != '"') {
        field.write(c);
      } else if (i + 1 < text.length && text[i + 1] == '"') {
        field.write('"');
        i++;
      } else {
        quoted = false;
      }
    } else if (c == '"') {
      quoted = true;
    } else if (c == ',') {
      row.add(field.toString());
      field.clear();
    } else if (c == '\n' || c == '\r') {
      if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      row.add(field.toString());
      field.clear();
      rows.add(row);
      row = [];
    } else {
      field.write(c);
    }
  }
  if (field.isNotEmpty || row.isNotEmpty) {
    row.add(field.toString());
    rows.add(row);
  }
  return rows;
}

/// [s] as a Dart string literal in single quotes.
String dartString(final String s) =>
    "'${s.replaceAll(r'\', r'\\').replaceAll("'", r"\'").replaceAll(r'$', r'\$')}'";

/// Today as `2026-12-09`.
String today() => DateTime.now().toIso8601String().substring(0, 10);

/// Sorts [list] by [compare], keeping the order of equal elements, as
/// Python's `sorted` does (Dart's `sort` may not).
List<T> sortedStable<T>(
  final Iterable<T> list,
  final int Function(T a, T b) compare,
) {
  final indexed = list.indexed.toList()
    ..sort((a, b) {
      final c = compare(a.$2, b.$2);
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
  return [for (final (_, e) in indexed) e];
}

/// Compares lists of strings and numbers element by element, like Python
/// tuples.
int compareTuples(
  final List<Comparable<Object>> a,
  final List<Comparable<Object>> b,
) {
  for (var i = 0; i < a.length && i < b.length; i++) {
    final c = a[i].compareTo(b[i]);
    if (c != 0) return c;
  }
  return a.length.compareTo(b.length);
}

/// A number as Python's `str` writes it.
String pythonStr(final Object? v) => v is double ? pythonRepr(v) : '$v';

/// [v] rounded to six decimals, always with a fraction: `2.0`, `0.39`.
String pythonRound6(final Object? value) {
  final v = double.parse((value! as num).toDouble().toStringAsFixed(6));
  return v == v.truncateToDouble() ? '${BigInt.from(v)}.0' : pythonRepr(v);
}

/// [v] as Python's `repr` writes a float: the shortest digits that read back
/// as [v], in exponent notation below 1e-4 and from 1e16.
String pythonRepr(final double v) {
  if (v == 0) return v.isNegative ? '-0.0' : '0.0';
  final sign = v < 0 ? '-' : '';
  final e = v.abs().toStringAsExponential(); // shortest: 1.5e-5
  final mantissa = e.substring(0, e.indexOf('e'));
  final exponent = int.parse(e.substring(e.indexOf('e') + 1));
  final digits = mantissa.replaceAll('.', '');
  if (exponent < -4 || exponent >= 16) {
    final m = digits.length == 1
        ? digits
        : '${digits[0]}.${digits.substring(1)}';
    final x = exponent.abs().toString().padLeft(2, '0');
    return '$sign${m}e${exponent < 0 ? '-' : '+'}$x';
  }
  if (exponent < 0) return '${sign}0.${'0' * (-exponent - 1)}$digits';
  if (digits.length <= exponent + 1) {
    return '$sign${digits.padRight(exponent + 1, '0')}.0';
  }
  return '$sign${digits.substring(0, exponent + 1)}.'
      '${digits.substring(exponent + 1)}';
}

/// Exits with [message] on stderr.
Never fail(final String message) {
  stderr.writeln(message);
  exit(1);
}
