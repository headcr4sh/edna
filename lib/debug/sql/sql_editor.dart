import 'package:edna/debug/sql/sql_model.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:material_ui/material_ui.dart';

const TextStyle sqlTextStyle = TextStyle(
  fontFamily: 'monospace',
  fontSize: EdnaTheme.fontSmall,
  height: 1.35,
  color: EdnaTheme.textHighEmphasis,
);

/// The text of a query, coloured by what its parts are, with what is wrong
/// underlined.
class SqlEditingController extends TextEditingController {
  SqlEditingController({super.text});

  SqlIssue? get issue => _issue;
  SqlIssue? _issue;

  /// Has to be about the current [text]; `null` while there is none.
  set issue(final SqlIssue? issue) {
    if (identical(issue, _issue)) return;
    _issue = issue;
    notifyListeners();
  }

  @override
  TextSpan buildTextSpan({
    required final BuildContext context,
    final TextStyle? style,
    required final bool withComposing,
  }) {
    final sql = text;
    final from = _issue?.start ?? -1;
    final to = _issue?.end ?? -1;
    final spans = <TextSpan>[];
    var at = 0;
    for (final token in sqlTokens(sql)) {
      if (token.start > at) {
        spans.add(TextSpan(text: sql.substring(at, token.start)));
      }
      final wrong = token.start < to && token.end > from;
      spans.add(
        TextSpan(
          text: sql.substring(token.start, token.end),
          style: wrong
              ? TextStyle(
                  color: EdnaTheme.danger,
                  decoration: TextDecoration.underline,
                  decorationStyle: TextDecorationStyle.wavy,
                  decorationColor: EdnaTheme.danger,
                )
              : _styleOf(token.kind),
        ),
      );
      at = token.end;
    }
    if (at < sql.length) spans.add(TextSpan(text: sql.substring(at)));
    return TextSpan(style: style, children: spans);
  }

  static TextStyle? _styleOf(final SqlTokenKind kind) => switch (kind) {
    SqlTokenKind.keyword => TextStyle(
      color: EdnaTheme.orange,
      fontWeight: FontWeight.bold,
    ),
    SqlTokenKind.string => TextStyle(color: EdnaTheme.ok),
    SqlTokenKind.number => TextStyle(color: EdnaTheme.warn),
    SqlTokenKind.comment => const TextStyle(
      color: EdnaTheme.textDisabled,
      fontStyle: FontStyle.italic,
    ),
    SqlTokenKind.name || SqlTokenKind.symbol => null,
  };
}
