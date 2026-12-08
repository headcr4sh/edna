import 'package:edna/commander/commander.dart';
import 'package:edna/commander/statistics.dart';
import 'package:edna/l10n/de/all.dart';
import 'package:flutter_test/flutter_test.dart';

/// The texts of the commander which are translated with `tr(variable)` and
/// so escape the check of `l10n_test.dart`.
void main() {
  test('every name of the commander page has a German translation', () {
    final texts = <String>{
      for (final kind in RankKind.values) ...kind.names,
      for (final level in ReputationLevel.values) level.label,
      for (final power in Superpower.values) power.journalKey,
      for (final stage in EngineerStage.values) stage.journalName,
      ...statisticCategories.values,
      for (final label in statisticLabels.values) label.$1,
    };
    final missing = [
      for (final text in texts)
        if (!germanStrings.containsKey(text)) text,
    ];
    expect(missing, isEmpty, reason: missing.join('\n'));
  });
}
