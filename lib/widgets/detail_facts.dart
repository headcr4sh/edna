import 'package:edna/theme/edna_theme.dart';
import 'package:edna/widgets/edna_heading.dart';
import 'package:material_ui/material_ui.dart';

class DetailHeading extends StatelessWidget {
  const DetailHeading(this.title, {super.key, this.trailing});

  final String? trailing;

  final String title;

  @override
  Widget build(final BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 3),
    child: EdnaHeading(
      title,
      level: HeadingLevel.sub,
      trailing: trailing == null
          ? null
          : Text(trailing!.toUpperCase(), style: EdnaTheme.subHeading),
    ),
  );
}

class DetailFacts extends StatelessWidget {
  const DetailFacts({super.key, this.title, required this.facts});

  final String? title;
  final List<(String, String)> facts;

  @override
  Widget build(final BuildContext context) {
    if (facts.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title case final title?) DetailHeading(title),
        for (final (label, value) in facts) DetailRow(label, value),
      ],
    );
  }
}

class DetailRow extends StatelessWidget {
  const DetailRow(
    this.label,
    this.value, {
    super.key,
    this.valueWidget,
    this.expanded,
    this.secondary = false,
    this.warning,
    this.comparison,
    this.wideLabel = false,
  });
  final Widget? valueWidget;
  final bool wideLabel;
  final String? comparison;
  final bool secondary;
  final String? warning;
  final String label, value;
  final bool? expanded;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(letterSpacing: 0.3);
    final labelStyle = style?.copyWith(
      color: warning != null ? EdnaTheme.warn : EdnaTheme.textMediumEmphasis,
    );
    final caption = Text(label, style: labelStyle);
    final text = warning == null
        ? caption
        : Row(
            children: [
              Flexible(child: caption),
              Tooltip(
                message: warning!,
                triggerMode: TooltipTriggerMode.tap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: Icon(
                    Icons.info_outline,
                    size: 15,
                    color: EdnaTheme.warn,
                  ),
                ),
              ),
            ],
          );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: secondary || wideLabel ? 7 : 4,
            child: expanded == null
                ? text
                : Row(
                    children: [
                      Flexible(child: text),
                      Icon(
                        expanded! ? Icons.expand_less : Icons.expand_more,
                        size: style?.fontSize ?? 14,
                        color: labelStyle?.color,
                      ),
                    ],
                  ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: secondary || wideLabel ? 3 : 5,
            child: valueWidget != null
                ? Align(
                    alignment: Alignment.centerRight,
                    child: DefaultTextStyle.merge(
                      style: style,
                      child: valueWidget!,
                    ),
                  )
                : Text.rich(
                    TextSpan(
                      text: value,
                      children: [
                        if (comparison != null)
                          TextSpan(
                            text: ' ($comparison)',
                            style: TextStyle(color: EdnaTheme.warn),
                          ),
                      ],
                    ),
                    style: secondary
                        ? labelStyle
                        : style?.copyWith(color: EdnaTheme.textHighEmphasis),
                    textAlign: TextAlign.end,
                  ),
          ),
        ],
      ),
    );
  }
}
