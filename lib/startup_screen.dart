import 'dart:async' show Timer, unawaited;

import 'package:edna/debug/app_log.dart' as app;
import 'package:edna/galaxy_map/visited_systems.dart'
    show GalaxySchemaTooNew, JournalByteProgress;
import 'package:edna/l10n/numbers.dart' show formatDecimal, formatNumber;
import 'package:edna/l10n/tr.dart' show tr;
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_colors.dart' show HudColors;
import 'package:edna/version.dart' show ednaVersion;
import 'package:edna/widgets/cobra_wireframe.dart';
import 'package:flutter/scheduler.dart' show Ticker, TickerCallback;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

/// How far the start of E.D.N.A. has come: the step it is on, whether that
/// takes suspiciously long, and the step which failed, see
/// [EdnaStartingApp].
class StartupProgress extends ChangeNotifier {
  StartupProgress({this.logPath});

  /// Where the startup log is written, see `StartupLog`; `null` if nowhere.
  final String? logPath;

  /// From this long on a step is said to take too long.
  static const Duration slowAfter = Duration(seconds: 10);

  String step = '';
  bool slow = false;
  Object? error;
  StackTrace? stackTrace;

  Timer? _timer;
  final _reading = Stopwatch();
  JournalByteProgress? journal;
  double megabytesPerSecond = 0;

  /// Measure from the first pending file, excluding setup and directory lookup.
  /// A byte per microsecond is one decimal MB/s.
  void journalProgress(final JournalByteProgress next) {
    if (!_reading.isRunning) _reading.start();
    final elapsed = _reading.elapsedMicroseconds;
    journal = next;
    megabytesPerSecond = elapsed > 0 ? next.bytes / elapsed : 0;
    _watchForStall();
    notifyListeners();
  }

  /// A long import is normal as long as it is making progress.
  void _watchForStall() {
    slow = false;
    _timer?.cancel();
    _timer = Timer(slowAfter, () {
      slow = true;
      app.log('Startup: still $step', name: 'main', level: 900);
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Runs [run] as the step [description]: logged, shown, and - should it
  /// fail - shown with its error instead of the app.
  Future<T> run<T>(
    final String description,
    final Future<T> Function() run,
  ) async {
    step = description;
    journal = null;
    _reading
      ..stop()
      ..reset();
    _watchForStall();
    notifyListeners();
    app.log('Startup: $description', name: 'main');
    try {
      return await run();
    } on Object catch (e, stack) {
      fail(e, stack);
      rethrow;
    } finally {
      _reading.stop();
      _timer?.cancel();
    }
  }

  void fail(final Object error, final StackTrace stack) {
    if (this.error != null) return;
    this.error = error;
    stackTrace = stack;
    app.log(
      'Startup failed: $step',
      name: 'main',
      level: 1000,
      error: error,
      stackTrace: stack,
    );
    notifyListeners();
  }

  /// What went wrong, to be copied into a report.
  String get details => [
    'E.D.N.A. $ednaVersion',
    'Step: $step',
    'Error: $error',
    if (stackTrace != null) '$stackTrace',
    if (logPath != null) 'Startup log: $logPath',
  ].join('\n');
}

/// Keep the same root while the finished app draws its first frame behind
/// the startup display. Remove the entire display and its tickers afterwards.
class EdnaStartingApp extends StatefulWidget {
  const EdnaStartingApp({super.key, required this.progress, this.app});

  final StartupProgress progress;
  final Widget? app;

  @override
  State<EdnaStartingApp> createState() => _EdnaStartingAppState();
}

class _EdnaStartingAppState extends State<EdnaStartingApp>
    with TickerProviderStateMixin {
  static const _fadeTime = Duration(milliseconds: 650);

  // A short startup goes straight from the window background to the app.
  // This delay never holds up the import or the app itself.
  Timer? _delay;
  bool _showStartup = false;
  bool _dismissed = false;
  late final _intro = AnimationController(vsync: this, duration: _fadeTime);
  late final _cover = AnimationController(
    vsync: this,
    value: 1,
    duration: _fadeTime,
  );

  // The first frames can take hundreds of milliseconds while Flutter lays
  // out and paints a new page. Don't skip most of either fade in one frame.
  @override
  Ticker createTicker(TickerCallback onTick) {
    const maxStep = Duration(milliseconds: 50);
    var previous = Duration.zero;
    var visible = Duration.zero;
    return super.createTicker((elapsed) {
      final step = elapsed - previous;
      previous = elapsed;
      visible += step > maxStep ? maxStep : step;
      onTick(visible);
    });
  }

  @override
  void initState() {
    super.initState();
    if (widget.app != null) {
      _revealApp();
    } else {
      _delay = Timer(const Duration(milliseconds: 900), () {
        if (widget.progress.error != null) return;
        setState(() => _showStartup = true);
        // Time spent building the first screen must not consume its fade.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && widget.app == null) _intro.forward();
        });
      });
    }
  }

  @override
  void didUpdateWidget(EdnaStartingApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.app == null && widget.app != null) _revealApp();
  }

  void _revealApp() {
    _delay?.cancel();
    // If the app caught up during the intro, fade from the current brightness.
    _intro.stop();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _cover.reverse().then((_) {
        if (mounted) setState(() => _dismissed = true);
      });
    });
  }

  @override
  void dispose() {
    _delay?.cancel();
    _intro.dispose();
    _cover.dispose();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) => Stack(
    alignment: Alignment.center,
    fit: StackFit.expand,
    children: [
      ?widget.app,
      if (!_dismissed)
        FadeTransition(
          opacity: _cover.drive(CurveTween(curve: Curves.easeInOutSine)),
          child: ColoredBox(
            color: EdnaTheme.bgBlack,
            child: ListenableBuilder(
              listenable: widget.progress,
              builder: (context, child) {
                // A failed startup needs attention even during the delay.
                if (widget.progress.error != null) return child!;
                if (!_showStartup) return const SizedBox.shrink();
                return FadeTransition(
                  opacity: _intro.drive(
                    CurveTween(curve: Curves.easeInOutSine),
                  ),
                  child: child,
                );
              },
              child: ListenableBuilder(
                listenable: HudColors(),
                builder: (_, _) => _StartupScreen(progress: widget.progress),
              ),
            ),
          ),
        ),
    ],
  );
}

/// Shows over the app what the start shows while it imports the journals,
/// as long as [run] takes; [run] is told how far the journals are read.
Future<T> showJournalImport<T>(
  final BuildContext context,
  final Future<T> Function(void Function(JournalByteProgress) onBytes) run,
) async {
  final progress = StartupProgress();
  final navigator = Navigator.of(context, rootNavigator: true);
  final route = PageRouteBuilder<void>(
    transitionDuration: const Duration(milliseconds: 650),
    reverseTransitionDuration: const Duration(milliseconds: 650),
    pageBuilder: (context, _, _) => PopScope(
      canPop: false,
      child: ColoredBox(
        color: EdnaTheme.bgBlack,
        child: EdnaTheme.backdrop(
          Scaffold(
            backgroundColor: Colors.transparent,
            body: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: ListenableBuilder(
                      listenable: progress,
                      child: const _StartupShip(),
                      builder: (context, ship) =>
                          _StartupScreen._importing(context, progress, ship!),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
    transitionsBuilder: (_, animation, _, child) => FadeTransition(
      opacity: animation.drive(CurveTween(curve: Curves.easeInOutSine)),
      child: child,
    ),
  );
  unawaited(navigator.push(route));
  progress.step = tr('Importing journals');
  try {
    return await run(progress.journalProgress);
  } finally {
    progress._timer?.cancel();
    // Fade out as it faded in, unless something was opened on top meanwhile.
    if (route.isCurrent) {
      navigator.pop();
    } else if (route.isActive) {
      navigator.removeRoute(route);
    }
  }
}

class _StartupScreen extends StatelessWidget {
  const _StartupScreen({required this.progress});

  final StartupProgress progress;

  @override
  Widget build(final BuildContext context) => MaterialApp(
    title: 'E.D.N.A.',
    debugShowCheckedModeBanner: false,
    theme: EdnaTheme.darkTheme,
    builder: (context, child) =>
        EdnaTheme.backdrop(child ?? const SizedBox.shrink()),
    home: Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: ListenableBuilder(
                listenable: progress,
                child: const _StartupShip(),
                builder: (context, ship) => progress.error != null
                    ? _failed(context)
                    : _importing(context, progress, ship!),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  static Widget _importing(
    final BuildContext context,
    final StartupProgress progress,
    final Widget ship,
  ) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      ship,
      _ImportReadout(progress: progress),
      if (progress.slow) ...[
        const SizedBox(height: 16),
        Text(
          tr('This takes longer than it should.'),
          textAlign: TextAlign.center,
          style: TextStyle(color: EdnaTheme.warn),
        ),
        ..._log(context, progress),
      ],
    ],
  );

  Widget _failed(final BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(
        Icons.error_outline,
        size: 48,
        color: Theme.of(context).colorScheme.error,
      ),
      const SizedBox(height: 16),
      Text(
        tr('E.D.N.A. could not start.'),
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 8),
      Text(
        tr('Failed while: {step}', {'step': progress.step}),
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 8),
      SelectableText(
        switch (progress.error) {
          GalaxySchemaTooNew(:final found, :final supported) => tr(
            'The galaxy database uses schema version {found}. This version of '
            'E.D.N.A. supports up to {supported}. Start a newer version of E.D.N.A.',
            {'found': found, 'supported': supported},
          ),
          final error => '$error',
        },
        textAlign: TextAlign.center,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
      ..._log(context, progress),
      const SizedBox(height: 16),
      Builder(
        builder: (final context) => TextButton.icon(
          key: const ValueKey('copy-startup-details'),
          icon: const Icon(Icons.copy),
          label: Text(tr('Copy details')),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: progress.details));
            if (!context.mounted) return;
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(tr('Copied.'))));
          },
        ),
      ),
    ],
  );

  static List<Widget> _log(
    final BuildContext context,
    final StartupProgress progress,
  ) => [
    if (progress.logPath case final path?) ...[
      const SizedBox(height: 16),
      Text(
        tr(
          'The startup log tells what happened. Please send it along when '
          'you report the problem:',
        ),
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 4),
      SelectableText(
        path,
        textAlign: TextAlign.center,
        style: const TextStyle(fontFamily: 'monospace'),
      ),
    ],
  ];
}

class _StartupShip extends StatelessWidget {
  const _StartupShip();

  @override
  Widget build(final BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final rule = Expanded(child: Divider());
    return Column(
      children: [
        Row(
          children: [
            rule,
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SizedBox(
                width: (size.width * 0.5).clamp(0.0, 164.0),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'E.D.N.A.',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontSize: EdnaTheme.fontDisplay,
                      letterSpacing: 3,
                    ),
                  ),
                ),
              ),
            ),
            rule,
          ],
        ),
        SizedBox(
          width: double.infinity,
          height: (size.height - 230).clamp(
            110.0,
            (size.width * 0.7).clamp(110.0, 360.0),
          ),
          child: const CobraWireframe(),
        ),
      ],
    );
  }
}

class _ImportReadout extends StatelessWidget {
  const _ImportReadout({required this.progress});

  final StartupProgress progress;

  @override
  Widget build(final BuildContext context) {
    final journal = progress.journal;
    final fraction = journal == null
        ? null
        : journal.bytes / journal.totalBytes;
    final accent = EdnaTheme.orange;
    final heading = Theme.of(context).textTheme.titleSmall;
    // Rounding up would show 100% while the final transaction is pending.
    final percentage = journal == null
        ? null
        : (journal.bytes * 1000 ~/ journal.totalBytes) / 10;
    return Column(
      children: [
        _line(
          Text(progress.step.toUpperCase(), style: heading),
          right: percentage == null
              ? null
              : Text(
                  '${formatDecimal(percentage, digits: 1)}%',
                  style: heading?.copyWith(fontSize: EdnaTheme.fontTitle),
                ),
        ),
        const SizedBox(height: 8),
        TweenAnimationBuilder<double>(
          tween: Tween(end: fraction ?? 0),
          duration: const Duration(milliseconds: 100),
          curve: Curves.easeOut,
          builder: (_, value, _) => LinearProgressIndicator(
            value: fraction == null ? null : value,
            minHeight: 6,
            color: accent,
            backgroundColor: accent.withValues(alpha: 0.16),
            borderRadius: BorderRadius.zero,
            trackGap: 0,
            stopIndicatorRadius: 0,
            semanticsLabel: progress.step,
          ),
        ),
        const SizedBox(height: 12),
        if (journal != null) ...[
          _line(
            Text(journal.file),
            right: Text(
              '${formatNumber(journal.index)} / ${formatNumber(journal.files)}',
            ),
          ),
          const SizedBox(height: 5),
          DefaultTextStyle.merge(
            style: const TextStyle(color: EdnaTheme.textMediumEmphasis),
            child: _line(
              Text(
                tr('{n} MB', {
                  'n': '${_mb(journal.bytes)} / ${_mb(journal.totalBytes)}',
                }),
              ),
              right: Text(
                tr('{n} MB/s', {
                  'n': formatDecimal(progress.megabytesPerSecond),
                }),
              ),
            ),
          ),
        ] else
          const SizedBox(height: 45),
      ],
    );
  }

  // A single appended journal record can be smaller than one kilobyte.
  String _mb(final int bytes) => formatDecimal(
    bytes / 1000000,
    digits: bytes < 1000
        ? 6
        : bytes < 1000000
        ? 3
        : 2,
  );

  Widget _line(final Widget left, {Widget? right}) => Row(
    children: [
      Expanded(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: left,
        ),
      ),
      if (right != null) ...[const SizedBox(width: 12), right],
    ],
  );
}
