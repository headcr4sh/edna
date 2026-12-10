import 'dart:convert' show jsonDecode;
import 'dart:io';

import 'package:edna/l10n/de/all.dart';
import 'package:edna/l10n/tr.dart';
import 'package:flutter_test/flutter_test.dart';

/// Source files whose strings are checked.
Iterable<File> _sources() => Directory('lib')
    .listSync(recursive: true)
    .whereType<File>()
    .where(
      (f) =>
          f.path.endsWith('.dart') &&
          !f.path.startsWith('lib/l10n/') &&
          !f.path.contains('.g.dart'),
    );

/// The text of the string literal at the start of [s] (adjacent literals are
/// joined), `null` if [s] does not start with one.
String? _literal(String s) {
  final out = StringBuffer();
  var rest = s;
  var any = false;
  final re = RegExp(r'''^\s*(?:r?)(['"])((?:\\.|(?!\1).)*)\1''', dotAll: true);
  while (true) {
    final m = re.firstMatch(rest);
    if (m == null) break;
    any = true;
    out.write(
      m
          .group(2)!
          .replaceAll(r"\'", "'")
          .replaceAll(r'\"', '"')
          .replaceAll(r'\n', '\n')
          .replaceAll(r'\$', r'$'),
    );
    rest = rest.substring(m.end);
  }
  return any ? out.toString() : null;
}

void main() {
  test('every tr() text has a German translation', () {
    final missing = <String>[];
    for (final file in _sources()) {
      final source = file.readAsStringSync();
      for (final m in RegExp(r'\btr\(').allMatches(source)) {
        final text = _literal(source.substring(m.end));
        if (text != null && !germanStrings.containsKey(text)) {
          missing.add('${file.path}: $text');
        }
      }
    }
    expect(missing, isEmpty, reason: missing.join('\n'));
  });

  test('every German translation is of a text still used', () {
    // Every string literal of the code (adjacent ones joined, comments left
    // out) and every string of the data files: tr() may be given either.
    final used = <String>{};
    final literals = RegExp(
      r'''(?:r?(['"])(?:\\.|(?!\1).)*\1\s*)+''',
      dotAll: true,
    );
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .where((f) => !f.path.startsWith('lib/l10n/de/'));
    for (final file in files) {
      final source = file
          .readAsLinesSync()
          .where((l) => !l.trimLeft().startsWith('//'))
          .join('\n');
      for (final m in literals.allMatches(source)) {
        if (_literal(m.group(0)!) case final text?) used.add(text);
      }
      // tr('…') inside the interpolation of another literal.
      for (final m in RegExp(r'\btr\(').allMatches(source)) {
        if (_literal(source.substring(m.end)) case final text?) used.add(text);
      }
    }
    void strings(final Object? json) => switch (json) {
      final String s => used.add(s),
      final List<Object?> l => l.forEach(strings),
      final Map<String, Object?> m => m.values.forEach(strings),
      _ => null,
    };
    for (final file in Directory('assets').listSync(recursive: true)) {
      if (file is File && file.path.endsWith('.json')) {
        strings(jsonDecode(file.readAsStringSync()));
      }
    }
    final unused = germanStrings.keys.where((k) => !used.contains(k)).toList();
    expect(unused, isEmpty, reason: unused.join('\n'));
  });

  test('translations keep their placeholders', () {
    final wrong = <String>[];
    final placeholder = RegExp(r'\{(\w+)\}');
    germanStrings.forEach((en, de) {
      final a = placeholder.allMatches(en).map((m) => m.group(1)).toSet();
      final b = placeholder.allMatches(de).map((m) => m.group(1)).toSet();
      if (a.length != b.length || !a.containsAll(b)) wrong.add(en);
    });
    expect(wrong, isEmpty);
  });

  test('no user visible text is left untranslated', () {
    // Text('…'), title: '…', tooltip: '…' and the like with a literal which
    // is not wrapped in tr(). Names which are no words are fine.
    final allowed = <String>{
      'E.D.N.A.',
      'Galnet',
      'EDSM',
      'EDDN',
      'Inara',
      'Frontier',
      'SRV',
    };
    final literal = RegExp(
      r'''(?:\bText\(|\bSelectableText\(|\b(?:title|subtitle|label|labelText|hintText|helperText|tooltip|semanticLabel)\s*:\s*(?:const\s+)?(?:Text\()?)\s*(?:const\s+)?(['"])((?:\\.|(?!\1).)*)\1''',
      dotAll: true,
    );
    final left = <String>[];
    for (final file in _sources()) {
      final source = file.readAsStringSync();
      for (final m in literal.allMatches(source)) {
        final text = m.group(2)!;
        final words = text.replaceAll(RegExp(r'\$\{[^}]*\}|\$\w+'), '');
        if (!RegExp(r'[A-Za-z]{3}').hasMatch(words)) continue; // symbols
        if (allowed.contains(text)) continue;
        final before = source.substring(0, m.start);
        final lineStart = before.lastIndexOf('\n') + 1;
        if (source.substring(lineStart, m.start).trimLeft().startsWith('//')) {
          continue; // a comment
        }
        if (text.startsWith(r'$')) continue; // computed, translated inside
        final line = '\n'.allMatches(before).length + 1;
        left.add('${file.path}:$line: $text');
      }
    }
    expect(left, isEmpty, reason: left.join('\n'));
  });

  test('tr() translates into German and fills in placeholders', () {
    TrLocale.language = 'de';
    addTearDown(() => TrLocale.language = null);
    expect(tr('Cancel'), 'Abbrechen');
    expect(tr('No such text'), 'No such text');
    TrLocale.language = 'en';
    expect(tr('Cancel'), 'Cancel');
    expect(tr('Hello {name}', {'name': 'x'}), 'Hello x');
  });
}
