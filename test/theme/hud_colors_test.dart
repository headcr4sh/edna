import 'dart:io';

import 'package:edna/app_settings.dart';
import 'package:edna/network/protocol.dart';
import 'package:edna/player_journal/status.dart';
import 'package:edna/status/session_storage.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_colors.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:flutter_test/flutter_test.dart';
import '../mock_preferences.dart';

const _blue = '''<?xml version="1.0" encoding="UTF-8" ?>
<GraphicsConfig>
  <GUIColour>
    <Default>
      <LocalisationName>Standard</LocalisationName>
      <MatrixRed> 0, 0, 1 </MatrixRed>
      <MatrixGreen> 0, 1, 0 </MatrixGreen>
      <MatrixBlue> 1, 0, 0 </MatrixBlue>
    </Default>
  </GUIColour>
</GraphicsConfig>''';

void main() {
  tearDown(() {
    HudColors().stopWatching();
    HudColors().applyJson(null);
  });

  test('without customization the HUD is orange', () {
    expect(HudColors().matrix.isStandard, isTrue);
    expect(HudColors().accent, HudColorMatrix.defaultHud);
    expect(EdnaTheme.orange, HudColorMatrix.defaultHud);
    expect(EdnaTheme.orange.r, 1.0);
    expect(EdnaTheme.orange.b, 0.0);
  });

  test('the matrix of the game file recolours the HUD', () {
    final matrix = HudColorMatrix.tryParse(_blue)!;
    expect(matrix.red, [0, 0, 1]);
    // Orange with red and blue swapped is blue.
    final blue = matrix.apply(HudColorMatrix.defaultHud);
    expect(blue.r, 0.0);
    expect(blue.b, 1.0);
    expect(blue.g, closeTo(0.443, 0.01));
  });

  test('files without colours or with nonsense mean the default HUD', () {
    expect(HudColorMatrix.tryParse('<GraphicsConfig/>'), isNull);
    expect(HudColorMatrix.tryParse('not xml'), isNull);
    expect(
      HudColorMatrix.tryParse(
        '<GraphicsConfig><GUIColour><Default>'
        '<MatrixRed>1,0</MatrixRed></Default></GUIColour></GraphicsConfig>',
      ),
      isNull,
    );
  });

  test('the watcher follows the file as the game rewrites it', () async {
    final dir = Directory.systemTemp.createTempSync('edna_hud');
    final file = File('${dir.path}/GraphicsConfigurationOverride.xml');
    try {
      HudColors().watch(file);
      expect(HudColors().matrix.isStandard, isTrue, reason: 'no file yet');

      file.writeAsStringSync(_blue);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      expect(HudColors().accent.b, 1.0);
      expect(EdnaTheme.orange.b, 1.0);

      // The game writes a new file next to it and renames it over the old.
      final next = File('${dir.path}/tmp.xml')
        ..writeAsStringSync('<GraphicsConfig/>');
      next.renameSync(file.path);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      expect(HudColors().matrix.isStandard, isTrue, reason: 'back to orange');
    } finally {
      HudColors().stopWatching();
      dir.deleteSync(recursive: true);
    }
  });

  test('clients take over the colours of their server', () {
    GameStateMessage state(final Map<String, Object?>? hud) => GameStateMessage(
      loading: false,
      running: true,
      status: Status.fromServer(online: true, flags: 0, flags2: 0, guiFocus: 0),
      journal: const {},
      hud: hud,
    );
    final sent = GameStateMessage.tryDecode(
      state(HudColorMatrix.tryParse(_blue)!.toJson()).encode(),
    )!;
    SessionStorage().applyServerState(sent);
    expect(HudColors().accent.b, 1.0);
    SessionStorage().applyServerState(
      GameStateMessage.tryDecode(state(null).encode()),
    );
    expect(HudColors().matrix.isStandard, isTrue);
  });

  group('schemes', () {
    test('a scheme of E.D.N.A. sets the accent, not the status colours', () {
      HudColors().matrix = HudColorMatrix.tryParse(_blue);
      final danger = EdnaTheme.danger;
      HudColors().scheme = HudScheme.green;
      expect(HudColors().accent, HudScheme.green.color);
      expect(EdnaTheme.orange, HudScheme.green.color);
      expect(EdnaTheme.danger, const Color(0xFFFF3B30));
      expect(danger, isNot(EdnaTheme.danger), reason: 'the game recolours');
      HudColors().scheme = HudScheme.game;
      expect(HudColors().accent.b, 1.0, reason: 'the game file again');
    });

    test('pictures drawn in orange are recoloured like the HUD', () {
      Color apply(final List<double> m, final Color c) => Color.from(
        alpha: 1,
        red: (m[0] * c.r + m[1] * c.g + m[2] * c.b).clamp(0, 1),
        green: (m[5] * c.r + m[6] * c.g + m[7] * c.b).clamp(0, 1),
        blue: (m[10] * c.r + m[11] * c.g + m[12] * c.b).clamp(0, 1),
      );
      void expectAccent(final Color c) {
        final accent = HudColors().accent;
        expect(c.r, closeTo(accent.r, 0.01));
        expect(c.g, closeTo(accent.g, 0.01));
        expect(c.b, closeTo(accent.b, 0.01));
      }

      expect(HudColors().pictureMatrix, isNull, reason: 'drawn in orange');
      HudColors().matrix = HudColorMatrix.tryParse(_blue);
      expectAccent(
        apply(HudColors().pictureMatrix!, HudColorMatrix.defaultHud),
      );
      HudColors().scheme = HudScheme.green;
      expectAccent(
        apply(HudColors().pictureMatrix!, HudColorMatrix.defaultHud),
      );
      HudColors().scheme = HudScheme.orange;
      expect(HudColors().pictureMatrix, isNull);
    });

    test('the scheme and the matrix travel together', () {
      expect(HudColors().toJson(), isNull);
      HudColors()
        ..matrix = HudColorMatrix.tryParse(_blue)
        ..scheme = HudScheme.white;
      final json = HudColors().toJson();
      HudColors().applyJson(null);
      expect(HudColors().scheme, HudScheme.game);
      HudColors().applyJson(json);
      expect(HudColors().scheme, HudScheme.white);
      expect(HudColors().matrix, HudColorMatrix.tryParse(_blue));
      // Servers which know no schemes send the matrix alone.
      HudColors().applyJson(HudColorMatrix.tryParse(_blue)!.toJson());
      expect(HudColors().scheme, HudScheme.game);
    });

    test('a client remembers the colours of its server', () async {
      mockPreferences(<String, Object>{});
      final settings = await EdnaAppSettings().initialize();
      SessionStorage().applyServerState(
        GameStateMessage(
          loading: false,
          running: true,
          status: Status.fromServer(
            online: true,
            flags: 0,
            flags2: 0,
            guiFocus: 0,
          ),
          journal: const {},
          hud: const {'scheme': 'blue'},
        ),
      );
      expect(HudColors().scheme, HudScheme.blue);
      HudColors().applyJson(null);
      // The next start: what the server said last.
      HudColors().applyJson(settings.rememberedHud);
      expect(HudColors().accent, HudScheme.blue.color);
    });
  });
}
