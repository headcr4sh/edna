import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/inara/inara_topics.dart';
import 'package:edna/l10n/tr.dart' show translations;
import 'package:flutter_test/flutter_test.dart';

import '../mock_preferences.dart';

void main() {
  test('every event belongs to one topic, every topic is translated', () {
    final seen = <String>{};
    for (final topic in InaraTopic.values) {
      for (final event in topic.events) {
        expect(seen.add(event), isTrue, reason: event);
        expect(InaraTopic.of(event), topic);
      }
      translations.forEach((language, strings) {
        expect(strings, contains(topic.label), reason: language);
      });
    }
    expect(InaraTopic.of('setCommunityGoal'), isNull);
  });

  test('combat is off until the player chooses', () async {
    mockPreferences(<String, Object>{});
    final settings = await EdnaAppSettings().initialize();
    expect(settings.inaraTopicsOff, {InaraTopic.combat});
    settings.inaraTopicsOff = {};
    expect(settings.inaraTopicsOff, isEmpty);
    settings.inaraTopicsOff = {InaraTopic.cargo, InaraTopic.missions};
    expect(settings.inaraTopicsOff, {InaraTopic.cargo, InaraTopic.missions});
  });
}
