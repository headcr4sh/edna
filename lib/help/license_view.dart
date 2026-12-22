import 'dart:async' show unawaited;

import 'package:edna/emergency/open_link.dart' show openLink;
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:edna/theme/hud_fx.dart' show HudFx;
import 'package:edna/theme/hud_shapes.dart' show HudBorder;
import 'package:edna/widgets/elite_loader.dart';
import 'package:material_ui/material_ui.dart';

/// The asset with E.D.N.A.'s own licence: the `LICENSE` file at the root of
/// the repository, bundled as it is (see `pubspec.yaml`).
const ednaLicenseAsset = 'LICENSE';

/// The name of E.D.N.A.'s licence, and its SPDX identifier.
const ednaLicenseName = 'MIT License';
const ednaLicenseSpdx = 'MIT';
const ednaLicenseUrl = 'https://opensource.org/license/mit';

/// E.D.N.A.'s own licence: which one it is, what it means in short, and its
/// full text, read from [ednaLicenseAsset]. Part of a page which scrolls.
class LicenseView extends StatefulWidget {
  const LicenseView({super.key, this.text});

  /// The licence to show, for tests; else read from [ednaLicenseAsset].
  final Future<String>? text;

  @override
  State<LicenseView> createState() => _LicenseViewState();
}

class _LicenseViewState extends State<LicenseView> {
  Future<String>? _text;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _text ??=
        widget.text ??
        DefaultAssetBundle.of(context).loadString(ednaLicenseAsset);
  }

  @override
  Widget build(final BuildContext context) {
    final accent = EdnaTheme.orange;
    return Container(
      key: const ValueKey('edna-license'),
      margin: const EdgeInsets.only(bottom: 20),
      decoration: ShapeDecoration(
        color: EdnaTheme.panelBg.withValues(alpha: 0.78),
        shape: HudBorder(
          side: EdnaTheme.frameSide(color: EdnaTheme.headingRule),
        ),
        shadows: HudFx.bloom(accent, strength: 0.35),
      ),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: FutureBuilder<String>(
        future: _text,
        builder: (final context, final snapshot) {
          final text = snapshot.data?.trim();
          final copyright = text?.split('\n').first.trim();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    key: const ValueKey('edna-license-name'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: ShapeDecoration(
                      color: accent,
                      shape: const HudBorder(),
                      shadows: HudFx.bloom(accent, strength: 0.6),
                    ),
                    child: Text(
                      ednaLicenseName.toUpperCase(),
                      style: const TextStyle(
                        fontFamily: EdnaTheme.fontFamily,
                        fontSize: EdnaTheme.fontTitle,
                        letterSpacing: 1,
                        color: Colors.black,
                      ),
                    ),
                  ),
                  Text(
                    tr('SPDX: {id}', {'id': ednaLicenseSpdx}),
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: EdnaTheme.fontBody,
                      color: EdnaTheme.label,
                    ),
                  ),
                ],
              ),
              if (copyright != null && copyright.startsWith('Copyright')) ...[
                const SizedBox(height: 10),
                Text(
                  copyright,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: EdnaTheme.textHighEmphasis,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                tr(
                  'E.D.N.A. is free and open source software under the MIT '
                  'License: anyone may use, copy, change, merge, publish, '
                  'distribute, sublicense and sell it, as long as the '
                  'copyright and permission notice go with it. It comes '
                  'without any warranty.',
                ),
                style: const TextStyle(
                  fontSize: EdnaTheme.fontBody,
                  height: 1.45,
                  color: EdnaTheme.textMediumEmphasis,
                ),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                key: const ValueKey('edna-license-link'),
                onPressed: () => unawaited(openLink(Uri.parse(ednaLicenseUrl))),
                icon: const Icon(Icons.open_in_new, size: 16),
                label: Text(Uri.parse(ednaLicenseUrl).host),
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                color: Colors.black.withValues(alpha: 0.35),
                child: snapshot.hasError
                    ? Text(tr('The licence could not be read.'))
                    : text == null
                    ? const Center(child: EliteLoader())
                    : SelectableText(
                        text,
                        key: const ValueKey('edna-license-text'),
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: EdnaTheme.fontSmall,
                          height: 1.45,
                          color: EdnaTheme.textHighEmphasis,
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
