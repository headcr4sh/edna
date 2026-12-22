import 'dart:async' show Timer, unawaited;
import 'dart:math' as math;

import 'package:edna/notices.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_fx.dart';
import 'package:material_ui/material_ui.dart';

/// Tells the [notices] one after the other, fading from one to the next.
///
/// A notice wider than the room runs through once, from its beginning to its
/// end, and is told for [holdTime] from then on. A single one does not run
/// again: it goes back to its beginning and stays. Where nothing moves (see
/// [HudFx.animate]) notices change at once and are cut short; pointing at
/// one tells all of it.
class NoticeTicker extends StatefulWidget {
  const NoticeTicker({
    super.key,
    required this.notices,
    required this.changes,
    this.greeting,
    this.onGreeted,
  });

  /// What there is to tell now, asked again before each change.
  final List<Notice> Function() notices;

  /// Tells when [notices] may have changed.
  final Listenable changes;

  /// Told before everything else, once; [onGreeted] is called after it.
  final Notice? greeting;
  final VoidCallback? onGreeted;

  /// How long a notice stays once all of it was shown.
  static const Duration holdTime = Duration(seconds: 5);

  /// How long fading out takes, and fading in.
  static const Duration fadeTime = Duration(milliseconds: 400);

  /// How long the beginning of a long notice stands still before it runs.
  static const Duration leadTime = Duration(milliseconds: 1500);

  /// How fast it runs, in logical pixels a second.
  static const double speed = 45;

  @override
  State<NoticeTicker> createState() => _NoticeTickerState();
}

class _NoticeTickerState extends State<NoticeTicker> {
  /// Of the text and of the detail: each runs as far as it has to.
  final List<ScrollController> _scrolls = [
    for (var i = 0; i < 2; i++) ScrollController(keepScrollOffset: false),
  ];

  /// How far the longer of the two has to run.
  double get _way => _scrolls.fold(
    0,
    (final way, final s) =>
        s.hasClients ? math.max(way, s.position.maxScrollExtent) : way,
  );

  /// What is told now; `null` for nothing.
  Notice? _current;

  bool _started = false;

  /// Whether [_current] is [NoticeTicker.greeting]: nothing cuts it short.
  bool _greeting = false;

  /// Whether [_current] stands still, cut short if it is too long.
  bool _still = true;
  bool _visible = true;

  /// Whether [_current] is fading out for the next one.
  bool _leaving = false;

  /// Whether [_current] ran through because it is too long.
  bool _ran = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    widget.changes.addListener(_update);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.greeting case final greeting?) {
      _greeting = true;
      _tell(greeting);
    } else {
      _update();
    }
  }

  @override
  void didUpdateWidget(final NoticeTicker old) {
    super.didUpdateWidget(old);
    if (old.changes != widget.changes) {
      old.changes.removeListener(_update);
      widget.changes.addListener(_update);
    }
    _update();
  }

  @override
  void dispose() {
    widget.changes.removeListener(_update);
    _timer?.cancel();
    for (final scroll in _scrolls) {
      scroll.dispose();
    }
    super.dispose();
  }

  /// Goes on at once if what is told is over, or nothing was told so far.
  void _update() {
    if (!mounted || _greeting || _leaving) return;
    final notices = widget.notices();
    final current = _current;
    if (current == null) {
      if (notices.firstOrNull case final first?) _tell(first);
    } else if (!notices.contains(current)) {
      _leave();
    }
  }

  void _tell(final Notice? notice, {final bool still = false}) {
    _timer?.cancel();
    setState(() {
      _current = notice;
      _still = still || !HudFx.animate(context);
      _visible = true;
      _leaving = false;
      _ran = false;
    });
    if (notice == null) return;
    if (_still) return _hold();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _current != notice || _still || _leaving) return;
      if (_way > 0) {
        _timer = Timer(NoticeTicker.leadTime, () => unawaited(_run(notice)));
      } else {
        _hold();
      }
    });
  }

  /// Shows the rest of a long [notice].
  Future<void> _run(final Notice notice) async {
    if (_way > 0) {
      _ran = true;
      await Future.wait([
        for (final scroll in _scrolls)
          if (scroll.hasClients && scroll.position.maxScrollExtent > 0)
            scroll.animateTo(
              scroll.position.maxScrollExtent,
              duration: Duration(
                milliseconds:
                    (scroll.position.maxScrollExtent /
                            NoticeTicker.speed *
                            1000)
                        .ceil(),
              ),
              curve: Curves.linear,
            ),
      ]);
    }
    if (mounted && _current == notice && !_leaving) _hold();
  }

  void _hold() {
    _timer?.cancel();
    _timer = Timer(NoticeTicker.holdTime, _next);
  }

  void _next() {
    if (_greeting) {
      _greeting = false;
      widget.onGreeted?.call();
      return _leave();
    }
    // The only one there is stays - at its beginning, if it ran.
    final notices = widget.notices();
    if (notices.length == 1 && notices.single == _current && !_ran) {
      return _hold();
    }
    _leave();
  }

  /// Fades out, then tells what comes next.
  void _leave() {
    _timer?.cancel();
    if (!HudFx.animate(context)) return _follow();
    setState(() {
      _visible = false;
      _leaving = true;
    });
    _timer = Timer(NoticeTicker.fadeTime, _follow);
  }

  void _follow() {
    final notices = widget.notices();
    final current = _current;
    if (notices.isEmpty) return _tell(null);
    // From the first one, if the one told is over.
    final next =
        notices[(notices.indexOf(current ?? notices.last) + 1) %
            notices.length];
    _tell(next, still: next == current);
  }

  @override
  Widget build(final BuildContext context) {
    final notice = _current;
    if (notice == null) return const SizedBox.shrink();
    final (IconData icon, Color color) = switch (notice.level) {
      NoticeLevel.info => (Icons.info_outline, EdnaTheme.orange),
      NoticeLevel.warning => (Icons.warning_amber, EdnaTheme.warn),
      NoticeLevel.error => (Icons.error_outline, EdnaTheme.danger),
    };
    return AnimatedOpacity(
      key: const ValueKey('nav-notice'),
      opacity: _visible ? 1 : 0,
      duration: HudFx.animate(context) ? NoticeTicker.fadeTime : Duration.zero,
      child: Tooltip(
        message: [notice.text, ?notice.detail].join('\n'),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(icon, size: 13, color: color),
            ),
            const SizedBox(width: 4),
            Expanded(child: _lines(notice, color)),
          ],
        ),
      ),
    );
  }

  Widget _lines(final Notice notice, final Color color) {
    final style = TextStyle(
      fontSize: EdnaTheme.fontSmall,
      height: 1.3,
      color: color,
    );
    return Column(
      // New for each notice: it starts at its beginning.
      key: ValueKey(notice),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _line(
          notice.text,
          style.copyWith(fontWeight: FontWeight.w600),
          _scrolls[0],
          maxLines: notice.detail == null ? 2 : 1,
        ),
        if (notice.detail case final detail?)
          _line(
            detail,
            style.copyWith(color: color.withValues(alpha: 0.75)),
            _scrolls[1],
          ),
      ],
    );
  }

  /// [text] in [maxLines], cut short, while the notice stands still, else on
  /// one line which [scroll] moves.
  Widget _line(
    final String text,
    final TextStyle style,
    final ScrollController scroll, {
    final int maxLines = 1,
  }) => _still
      ? Text(
          text,
          maxLines: maxLines,
          overflow: TextOverflow.ellipsis,
          style: style,
        )
      : SingleChildScrollView(
          controller: scroll,
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          child: Text(text, maxLines: 1, softWrap: false, style: style),
        );
}
