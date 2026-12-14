import 'dart:async';

import 'package:edna/hostile/hostile_model.dart';
import 'package:edna/l10n/tr.dart';
import 'package:edna/status/hostile_page.dart' show openHostileCommanders;
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_fx.dart' show HudFx;
import 'package:material_ui/material_ui.dart';

/// A small warning at the top of the screen while hostile commanders are in
/// the system: shown for [visibleFor], and again every [every] for as long
/// as they are there. Tapping it opens the list of hostile commanders.
class HostileAlert extends StatefulWidget {
  const HostileAlert({super.key, required this.child, this.report, this.now});

  final Widget child;

  /// What to watch, [SessionStorage] by default (for tests).
  final ValueGetter<HostileReport>? report;

  /// The clock, for tests.
  final DateTime Function()? now;

  static const Duration visibleFor = Duration(seconds: 5);
  static const Duration every = Duration(seconds: 30);

  @override
  State<HostileAlert> createState() => _HostileAlertState();
}

class _HostileAlertState extends State<HostileAlert>
    with SingleTickerProviderStateMixin {
  late final AnimationController _blink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  );
  Timer? _tick;
  DateTime? _shownAt;

  /// The showing the player tapped away.
  DateTime? _dismissed;
  List<HostileCommander> _shown = const [];
  bool _visible = false;

  DateTime _now() => (widget.now ?? DateTime.now)();
  HostileReport _report() =>
      (widget.report ?? () => SessionStorage().hostiles)();

  @override
  void initState() {
    super.initState();
    if (widget.report == null) SessionStorage().addListener(_check);
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _check());
    // Whether to blink depends on the context, which is not ready yet.
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void dispose() {
    if (widget.report == null) SessionStorage().removeListener(_check);
    _tick?.cancel();
    _blink.dispose();
    super.dispose();
  }

  void _check() {
    final now = _now();
    final near = _report().inRange(now);
    var visible = false;
    if (near.isEmpty) {
      _shownAt = null;
    } else {
      final shownAt = _shownAt;
      if (shownAt == null || now.difference(shownAt) >= HostileAlert.every) {
        _shownAt = now;
      }
      visible =
          _shownAt != _dismissed &&
          now.difference(_shownAt!) < HostileAlert.visibleFor;
    }
    if (visible == _visible && _sameNames(near)) return;
    if (!mounted) return;
    setState(() {
      _visible = visible;
      if (near.isNotEmpty) _shown = near;
    });
    if (visible && HudFx.animate(context)) {
      unawaited(_blink.repeat(reverse: true));
    } else {
      _blink
        ..stop()
        ..value = 1;
    }
  }

  bool _sameNames(final List<HostileCommander> near) =>
      near.isEmpty ||
      near.map((h) => h.name).join('\n') ==
          _shown.map((h) => h.name).join('\n');

  void _hide() => setState(() {
    _dismissed = _shownAt;
    _visible = false;
  });

  @override
  Widget build(final BuildContext context) {
    final names = _shown.map((h) => h.name).toList();
    final text = names.length == 1
        ? tr('Hostile CMDR {name} in this system', {'name': names.first})
        : tr('{count} hostile CMDRs in this system: {names}', {
            'count': names.length,
            'names': names.take(3).join(', '),
          });
    return Stack(
      children: [
        widget.child,
        Positioned(
          top: 8,
          left: 8,
          right: 8,
          child: IgnorePointer(
            ignoring: !_visible,
            child: AnimatedOpacity(
              opacity: _visible ? 1 : 0,
              duration: const Duration(milliseconds: 250),
              child: Center(
                // Read out by screen readers when it comes up.
                child: Semantics(
                  liveRegion: _visible,
                  child: Material(
                    key: const ValueKey('hostile-alert'),
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () {
                        _hide();
                        unawaited(openHostileCommanders(context));
                      },
                      child: FadeTransition(
                        opacity: Tween<double>(
                          begin: 0.45,
                          end: 1,
                        ).animate(_blink),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: EdnaTheme.panelBg.withValues(alpha: 0.92),
                            border: Border.all(color: EdnaTheme.danger),
                            borderRadius: BorderRadius.circular(3),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.gpp_maybe_outlined,
                                size: 18,
                                color: EdnaTheme.danger,
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  text,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: EdnaTheme.danger,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
