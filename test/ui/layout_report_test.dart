import 'dart:io' show File;
import 'dart:typed_data' show ByteData;

import 'package:edna/app.dart' show EdnaApp;
import 'package:edna/app_settings.dart' show EdnaAppSettings;
import 'package:edna/help/about_page.dart' show AboutPage;
import 'package:edna/l10n/app_localizations.dart' show AppLocalizations;
import 'package:edna/news/news_page.dart' show GalnetNewsPage;
import 'package:edna/player_journal/player_journal.dart'
    show PlayerJournal, PlayerJournalEventRecordSource;
import 'package:edna/settings/settings_page.dart' show SettingsPage;
import 'package:edna/status/pilot_information_page.dart'
    show PilotInformationPage;
import 'package:edna/status/session_storage.dart' show SessionStorage;
import 'package:edna/status/ship_controls_page.dart' show ShipControlsPage;
import 'package:edna/status/ship_status_page.dart' show ShipStatusPage;
import 'package:edna/theme/edna_theme.dart' show EdnaTheme;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Scratch harness: reports layout problems (overflow, truncated text, widgets
/// beyond the screen) of all screens at phone and desktop sizes and dumps the
/// box geometry of each screen to /tmp/edna_boxes_<name>.tsv, which can be
/// drawn with `tool/boxes.py`.
///
///   flutter test test/ui/layout_report_test.dart
final _errors = <String>[];
final _report = <String>[];
late Size _surface;
late String _name;

const _fontPath =
    '/home/ben/.local/opt/flutter/bin/cache/artifacts/material_fonts';

Future<ByteData> _readFont(final String name) async =>
    (await File('$_fontPath/$name').readAsBytes()).buffer.asByteData();

Future<void> _loadRealFonts(final WidgetTester tester) =>
    tester.runAsync(() async {
      final roboto = FontLoader('Roboto');
      for (final name in [
        'Roboto-Regular.ttf',
        'Roboto-Medium.ttf',
        'Roboto-Bold.ttf',
        'Roboto-Light.ttf',
      ]) {
        roboto.addFont(_readFont(name));
      }
      await roboto.load();
      final icons = FontLoader('MaterialIcons');
      icons.addFont(_readFont('MaterialIcons-Regular.otf'));
      await icons.load();
    });

Widget _screen(final Widget page) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  darkTheme: EdnaTheme.darkTheme,
  theme: EdnaTheme.lightTheme,
  themeMode: ThemeMode.dark,
  home: page,
);

Future<void> _pumpScreen(
  final WidgetTester tester,
  final Widget page,
  final Size size,
  final String name,
) async {
  _errors.clear();
  _surface = size;
  _name = name;
  final previous = FlutterError.onError;
  FlutterError.onError = (final details) {
    final buffer = StringBuffer(details.exception.toString().split('\n').first);
    for (final information
        in details.informationCollector?.call() ?? <DiagnosticsNode>[]) {
      final text = information
          .toStringDeep(minLevel: DiagnosticLevel.info)
          .trimRight();
      if (text.isNotEmpty) {
        buffer.write('\n  ${text.replaceAll('\n', '\n  ')}');
      }
      if (buffer.length > 4000) {
        break;
      }
    }
    _errors.add(buffer.toString());
  };
  await tester.binding.setSurfaceSize(size);
  await _loadRealFonts(tester);
  await tester.pumpWidget(_screen(page));
  await tester.pump(const Duration(milliseconds: 300));
  FlutterError.onError = previous;
}

String _describe(final Widget widget) {
  if (widget is Text) {
    return '"${widget.data ?? widget.textSpan?.toPlainText() ?? '<rich>'}"';
  }
  if (widget is Icon) {
    return 'icon';
  }
  return '';
}

/// Collects the geometry of the boxes a user can see and writes them to
/// /tmp/edna_boxes_<name>.tsv.
void _dumpBoxes() {
  final lines = <String>[
    '#surface ${_surface.width.round()} ${_surface.height.round()}',
  ];
  final seen = <String>{};
  for (final element in find.byWidgetPredicate((_) => true).evaluate()) {
    final widget = element.widget;
    final box = element.renderObject;
    if (box is! RenderBox || !box.hasSize) {
      continue;
    }
    final kind = box.runtimeType.toString();
    final interesting =
        box is RenderFlex ||
        box is RenderParagraph ||
        widget is Switch ||
        widget is DropdownButton ||
        widget is TextField ||
        widget is Dialog ||
        widget is Card;
    if (!interesting) {
      continue;
    }
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final label = _describe(widget);
    final key =
        '$kind${rect.left.round()}${rect.top.round()}'
        '${rect.width.round()}${rect.height.round()}$label';
    if (!seen.add(key)) {
      continue;
    }
    lines.add(
      [
        kind,
        rect.left.toStringAsFixed(1),
        rect.top.toStringAsFixed(1),
        rect.width.toStringAsFixed(1),
        rect.height.toStringAsFixed(1),
        label.replaceAll('\t', ' '),
      ].join('\t'),
    );
    if (lines.length > 240) {
      break;
    }
  }
  File('/tmp/edna_boxes_$_name.tsv').writeAsStringSync('${lines.join('\n')}\n');
}

void _inspect() {
  final problems = <String>{};
  final errorLog = StringBuffer();
  for (final error in _errors) {
    errorLog.writeln('---- $error\n');
    final firstLine = error.split('\n').first;
    if (firstLine.contains('overflowed')) {
      problems.add('OVERFLOW: $firstLine');
    } else if (!firstLine.startsWith('A Timer is still pending')) {
      problems.add('ERROR: $firstLine');
    }
  }
  if (errorLog.isNotEmpty) {
    File('/tmp/edna_err_$_name.txt').writeAsStringSync(errorLog.toString());
  }

  void checkVisible(final Finder finder, final String kind) {
    for (final element in finder.evaluate()) {
      final box = element.renderObject;
      if (box is! RenderBox || !box.hasSize) {
        continue;
      }
      final rect = box.localToGlobal(Offset.zero) & box.size;
      if (rect.width <= 0 || rect.height <= 0) {
        continue;
      }
      final horizontalScroll = find
          .ancestor(
            of: find.byWidget(element.widget),
            matching: find.byType(ScrollView),
          )
          .evaluate()
          .any(
            (final e) =>
                (e.widget as ScrollView).scrollDirection != Axis.vertical,
          );
      final verticallyScrollable = find
          .ancestor(
            of: find.byWidget(element.widget),
            matching: find.byType(Scrollable),
          )
          .evaluate()
          .isNotEmpty;
      final label = _describe(element.widget);
      if (rect.right > _surface.width + 0.5) {
        problems.add(
          'OFF-SCREEN RIGHT ($kind): $label ends at '
          '${rect.right.toStringAsFixed(0)} of ${_surface.width.round()}px',
        );
      }
      if (rect.left < -0.5) {
        problems.add(
          'OFF-SCREEN LEFT ($kind): $label starts at '
          '${rect.left.toStringAsFixed(0)}',
        );
      }
      if (!verticallyScrollable && rect.bottom > _surface.height + 0.5) {
        problems.add(
          'OFF-SCREEN BOTTOM ($kind): $label ends at '
          '${rect.bottom.toStringAsFixed(0)} of '
          '${_surface.height.round()}px',
        );
      }
    }
  }

  // Dialogs must not grow beyond the screen.
  for (final element
      in find
          .byWidgetPredicate((w) => w is Dialog || w is AlertDialog)
          .evaluate()) {
    final box = element.renderObject;
    if (box is! RenderBox || !box.hasSize) {
      continue;
    }
    final rect = box.localToGlobal(Offset.zero) & box.size;
    if (rect.height > _surface.height + 0.5 ||
        rect.width > _surface.width + 0.5) {
      problems.add(
        'DIALOG TOO BIG: ${rect.width.toStringAsFixed(0)} x '
        '${rect.height.toStringAsFixed(0)} on '
        '${_surface.width.round()} x ${_surface.height.round()} screen',
      );
    }
  }

  checkVisible(find.byType(Text), 'text');
  checkVisible(find.byType(Icon), 'icon');
  checkVisible(find.byWidgetPredicate((w) => w is Switch), 'switch');
  checkVisible(find.byWidgetPredicate((w) => w is DropdownButton), 'dropdown');
  checkVisible(find.byWidgetPredicate((w) => w is TextField), 'text field');
  checkVisible(find.byWidgetPredicate((w) => w is Tooltip), 'tooltip');

  for (final element in find.byType(Text).evaluate()) {
    final box = element.renderObject;
    final widget = element.widget;
    if (box is! RenderBox || widget is! Text || !box.hasSize) {
      continue;
    }
    final text = widget.data ?? widget.textSpan?.toPlainText();
    if (text == null || text.isEmpty) {
      continue;
    }
    final style = DefaultTextStyle.of(element).style.merge(widget.style);
    final fontSize = style.fontSize ?? 14.0;
    final lines = (box.size.height / (fontSize * 1.2)).round();
    if (lines > 3 && (widget.maxLines ?? 0) == 0) {
      problems.add(
        'SQUEEZED: "$text" wrapped into $lines lines of '
        '${box.size.width.toStringAsFixed(0)}px',
      );
    }
    if (widget.overflow != TextOverflow.ellipsis &&
        (widget.maxLines ?? 0) != 1) {
      continue;
    }
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(element),
      maxLines: widget.maxLines ?? 1,
    )..layout();
    if (painter.width > box.size.width + 1) {
      problems.add(
        'TRUNCATED: "$text" needs '
        '${painter.width.toStringAsFixed(0)}px, has '
        '${box.size.width.toStringAsFixed(0)}px',
      );
    }
  }

  _report.add(
    '== $_name (${_surface.width.round()}x${_surface.height.round()}) ==',
  );
  _report.addAll(problems.isEmpty ? ['   ok'] : problems.map((p) => '   $p'));
  _dumpBoxes();
}

Future<void> _setUpSettings(final String mode) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    'app.mode': mode,
    'app.theme': 'dark',
    'app.server.host': 'edna-server.local',
    'app.server.port': 7788,
  });
  await EdnaAppSettings().initialize();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // The singleton starts a timer, which must not happen in the fake async of
  // whichever test touches it first.
  setUpAll(() => PlayerJournal());

  for (final size in const [
    Size(320, 568),
    Size(360, 640),
    Size(390, 844),
    Size(844, 390),
    Size(1280, 800),
  ]) {
    final tag = '${size.width.round()}x${size.height.round()}';

    testWidgets('preferences $tag', (final tester) async {
      await _setUpSettings('server');
      await _pumpScreen(tester, const SettingsPage(), size, 'settings_$tag');
      _inspect();
    });

    testWidgets('preferences, journal dialog $tag', (final tester) async {
      await _setUpSettings('server');
      await _pumpScreen(
        tester,
        const SettingsPage(),
        size,
        'journaldialog_$tag',
      );
      await tester.ensureVisible(find.text('Player Journal Location'));
      await tester.pump();
      await tester.tap(find.text('Player Journal Location'));
      await tester.pump(const Duration(milliseconds: 400));
      _inspect();
    });

    testWidgets('preferences, server dialog $tag', (final tester) async {
      await _setUpSettings('client');
      await _pumpScreen(
        tester,
        const SettingsPage(),
        size,
        'serverdialog_$tag',
      );
      // The paired servers are listed in the preferences themselves.
      await tester.ensureVisible(find.text('E.D.N.A Servers'));
      await tester.pump(const Duration(milliseconds: 400));
      _inspect();
    });

    testWidgets('ship controls $tag', (final tester) async {
      await _setUpSettings('dummy');
      SessionStorage().listenTo(PlayerJournalEventRecordSource.dummy());
      await tester.pump(const Duration(seconds: 3));
      await _pumpScreen(
        tester,
        const ShipControlsPage(),
        size,
        'shipcontrols_$tag',
      );
      await tester.pump(const Duration(seconds: 3));
      _inspect();
    });

    testWidgets('ship status $tag', (final tester) async {
      await _setUpSettings('dummy');
      await _pumpScreen(
        tester,
        const ShipStatusPage(),
        size,
        'shipstatus_$tag',
      );
      _inspect();
    });

    testWidgets('pilot information $tag', (final tester) async {
      await _setUpSettings('dummy');
      await _pumpScreen(
        tester,
        const PilotInformationPage(),
        size,
        'pilot_$tag',
      );
      _inspect();
    });

    testWidgets('galnet $tag', (final tester) async {
      await _setUpSettings('dummy');
      await _pumpScreen(tester, const GalnetNewsPage(), size, 'galnet_$tag');
      _inspect();
    });

    testWidgets('about $tag', (final tester) async {
      await _setUpSettings('dummy');
      await _pumpScreen(tester, const AboutPage(), size, 'about_$tag');
      _inspect();
    });
  }

  tearDownAll(() {
    File(
      '/tmp/edna_layout_report.txt',
    ).writeAsStringSync('${_report.join('\n')}\n');
    // ignore: avoid_print
    print('REPORT\n${_report.join('\n')}');
  });
}
