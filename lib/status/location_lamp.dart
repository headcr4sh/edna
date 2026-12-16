import 'package:material_ui/material_ui.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/l10n/tr.dart';

/// A lamp showing one state of the player, e.g. that the landing gear is down.
///
/// [alarm] lamps are lit in red - for states to be worried about - and
/// the others in orange.
class LocationLamp extends StatelessWidget {
  const LocationLamp({
    super.key,
    required this.label,
    required this.isOn,
    required this.icon,
    this.alarm = false,
    this.onText,
    this.offText,
  });

  final String label;
  final bool isOn;
  final IconData icon;

  /// Whether [isOn] is a state to be worried about.
  final bool alarm;

  /// Texts next to the lamp, `ON` and `OFF` if not given.
  final String? onText;
  final String? offText;

  @override
  Widget build(final BuildContext context) {
    final color = !isOn
        ? EdnaTheme.textDisabled
        : (alarm ? EdnaTheme.danger : EdnaTheme.orange);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              label.toUpperCase(),
              style: TextStyle(
                color: isOn
                    ? EdnaTheme.textHighEmphasis
                    : EdnaTheme.textMediumEmphasis,
                fontSize: EdnaTheme.fontBody,
                letterSpacing: 1.1,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
              boxShadow: [
                if (isOn)
                  BoxShadow(color: color.withValues(alpha: 0.6), blurRadius: 6),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 44,
            child: Text(
              isOn ? (onText ?? tr('ON')) : (offText ?? tr('OFF')),
              style: TextStyle(
                color: color,
                fontSize: EdnaTheme.fontSmall,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
