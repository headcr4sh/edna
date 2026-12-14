import 'dart:async' show Timer;

import 'package:edna/debug/app_log.dart' as app;
import 'package:edna/l10n/tr.dart' show tr;
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/version.dart' show ednaVersion;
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

  /// Runs [run] as the step [description]: logged, shown, and - should it
  /// fail - shown with its error instead of the app.
  Future<T> run<T>(
    final String description,
    final Future<T> Function() run,
  ) async {
    step = description;
    slow = false;
    notifyListeners();
    app.log('Startup: $description', name: 'main');
    _timer?.cancel();
    _timer = Timer(slowAfter, () {
      slow = true;
      app.log('Startup: still $description', name: 'main', level: 900);
      notifyListeners();
    });
    try {
      return await run();
    } on Object catch (e, stack) {
      fail(e, stack);
      rethrow;
    } finally {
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

/// What E.D.N.A. shows before the app itself: the step of the start it is on,
/// and, should one fail, what went wrong and where the startup log is - not
/// a white window which tells nothing.
class EdnaStartingApp extends StatelessWidget {
  const EdnaStartingApp({super.key, required this.progress});

  final StartupProgress progress;

  @override
  Widget build(final BuildContext context) => MaterialApp(
    title: 'E.D.N.A.',
    darkTheme: EdnaTheme.darkTheme,
    theme: EdnaTheme.darkTheme,
    themeMode: ThemeMode.dark,
    builder: (context, child) =>
        EdnaTheme.backdrop(child ?? const SizedBox.shrink()),
    home: Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: progress,
        builder: (final context, _) => Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: progress.error == null
                  ? _starting(context)
                  : _failed(context),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _starting(final BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const CircularProgressIndicator(),
      const SizedBox(height: 16),
      Text(progress.step, textAlign: TextAlign.center),
      if (progress.slow) ...[
        const SizedBox(height: 16),
        Text(
          tr('This takes longer than it should.'),
          textAlign: TextAlign.center,
          style: TextStyle(color: EdnaTheme.warn),
        ),
        ..._log(context),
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
        '${progress.error}',
        textAlign: TextAlign.center,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
      ..._log(context),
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

  List<Widget> _log(final BuildContext context) => [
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
