import 'dart:io';

import 'package:edna/version.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the version in the code is the one of pubspec.yaml', () {
    final line = File(
      'pubspec.yaml',
    ).readAsLinesSync().firstWhere((l) => l.startsWith('version:'));
    final version = line.substring('version:'.length).trim().split('+').first;
    expect(ednaVersion, version);
  });

  test('the version is a semantic version', () {
    expect(
      ednaVersion,
      matches(
        RegExp(
          r'^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)'
          r'(-[0-9A-Za-z-]+(\.[0-9A-Za-z-]+)*)?$',
        ),
      ),
    );
  });
}
