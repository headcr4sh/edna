import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/edna_theme.dart';
import 'package:flutter/foundation.dart'
    show
        LicenseEntry,
        LicenseEntryWithLineBreaks,
        LicenseParagraph,
        LicenseRegistry;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show rootBundle;

/// Something E.D.N.A. uses which others made: a font, a picture, a service.
final class ThirdPartyCredit {
  const ThirdPartyCredit({
    required this.name,
    required this.author,
    required this.license,
    this.url,
    this.licenseAsset,
  });

  final String name;
  final String author;
  final String license;
  final String? url;

  /// The full licence text, if it is bundled with the app.
  final String? licenseAsset;
}

/// The fonts, pictures and game data bundled with E.D.N.A., see
/// `assets/CREDITS.txt`.
const List<ThirdPartyCredit> bundledAssets = [
  ThirdPartyCredit(
    name: 'Oxanium',
    author: 'Severin Meyer, The Oxanium Project Authors',
    license: 'SIL Open Font License 1.1',
    url: 'https://github.com/sevmeyer/oxanium',
    licenseAsset: 'assets/fonts/Oxanium-OFL.txt',
  ),
  ThirdPartyCredit(
    name: 'Elite Dangerous logo (clean vector)',
    author: 'Univero, Elite Dangerous Wiki',
    license: 'CC BY-SA',
    url:
        'https://elite-dangerous.fandom.com/wiki/Elite_logo?file=Elite_Dangerous_Logo_Clean_Vector_Big.png',
  ),
  // Served to browsers by the web client itself, in place of Google Fonts:
  // the engine's default font and the fallbacks for characters the bundled
  // fonts lack, see tool/web_fallback_fonts.cmake.
  ThirdPartyCredit(
    name: 'Noto fonts and Roboto (web client)',
    author:
        'The Noto Project Authors, Adobe, Google, The Roboto Project Authors',
    license: 'SIL Open Font License 1.1',
    url: 'https://github.com/notofonts',
    licenseAsset: 'assets/fonts/WebFallbackFonts-OFL.txt',
  ),
  // The ship modules and materials (lib/ship/module_catalogue.dart,
  // lib/materials/material_catalogue.dart) are generated from it.
  ThirdPartyCredit(
    name: 'FDevIDs',
    author: 'EDCD - Elite Dangerous Community Developers',
    license: 'Community data, no licence stated',
    url: 'https://github.com/EDCD/FDevIDs',
  ),
];

/// The services E.D.N.A. asks or reports to.
const List<ThirdPartyCredit> dataServices = [
  ThirdPartyCredit(
    name: 'EDSM - Elite Dangerous Star Map',
    author: 'edsm.net',
    license: 'API',
    url: 'https://www.edsm.net',
  ),
  // Route plotting (neutron, galaxy), the nearest services and the best
  // prices nearby, see DataKind.spanshRoute, spanshStations, spanshSystems.
  ThirdPartyCredit(
    name: 'Spansh',
    author: 'spansh.co.uk',
    license: 'API',
    url: 'https://spansh.co.uk',
  ),
  ThirdPartyCredit(
    name: 'Inara',
    author: 'inara.cz',
    license: 'API',
    url: 'https://inara.cz',
  ),
  ThirdPartyCredit(
    name: 'EDDN - Elite Dangerous Data Network',
    author: 'EDCD',
    license: 'API',
    url: 'https://github.com/EDCD/EDDN',
  ),
  ThirdPartyCredit(
    name: 'I.N.T.R.A.',
    author: 'iniv.space',
    license: 'API',
    url: 'https://iniv.space',
  ),
  // Linked from the emergency page, their logos shown from their own
  // websites, see lib/emergency/emergency_services.dart.
  ThirdPartyCredit(
    name: 'The Fuel Rats (emergency page: link and logo)',
    author: 'The Fuel Rats Mischief',
    license: 'Website',
    url: 'https://fuelrats.com',
  ),
  ThirdPartyCredit(
    name: 'The Hull Seals (emergency page: link and logo)',
    author: 'The Hull Seals',
    license: 'Website',
    url: 'https://hullseals.space',
  ),
  ThirdPartyCredit(
    name: 'Frontier: account login, Companion API, Galnet, server status',
    author: 'Frontier Developments',
    license: 'API',
    url: 'https://www.elitedangerous.com',
  ),
];

/// Adds the licences of the bundled assets to those of the libraries, so
/// that they show wherever licences are listed. Call once, at the start.
void registerBundledLicenses() {
  for (final credit in bundledAssets) {
    final asset = credit.licenseAsset;
    if (asset == null) continue;
    LicenseRegistry.addLicense(() async* {
      yield LicenseEntryWithLineBreaks([
        credit.name,
      ], await rootBundle.loadString(asset));
    });
  }
}

/// The licences of everything E.D.N.A. is built from, by package; collected
/// once.
Future<Map<String, List<LicenseEntry>>> collectLicenses() =>
    _licenses ??= () async {
      final byPackage = <String, List<LicenseEntry>>{};
      await for (final entry in LicenseRegistry.licenses) {
        for (final package in entry.packages) {
          // E.D.N.A.'s own licence has a tab of its own, see `LicenseView`.
          if (package == 'edna') continue;
          (byPackage[package] ??= []).add(entry);
        }
      }
      return Map.fromEntries(
        byPackage.entries.toList()
          ..sort((a, b) => a.key.toLowerCase().compareTo(b.key.toLowerCase())),
      );
    }();
Future<Map<String, List<LicenseEntry>>>? _licenses;

/// The third-party parts of E.D.N.A.: fonts and artwork, the services it
/// talks to, and the libraries it is built from with their licences.
class ThirdPartyView extends StatefulWidget {
  const ThirdPartyView({super.key, this.licenses});

  /// The licences to list, for tests; else [collectLicenses].
  final Future<Map<String, List<LicenseEntry>>>? licenses;

  @override
  State<ThirdPartyView> createState() => _ThirdPartyViewState();
}

class _ThirdPartyViewState extends State<ThirdPartyView> {
  late final Future<Map<String, List<LicenseEntry>>> _licenses =
      widget.licenses ?? collectLicenses();
  String _filter = '';

  @override
  Widget build(final BuildContext context) {
    final heading = Theme.of(
      context,
    ).textTheme.titleSmall?.copyWith(color: EdnaTheme.orange);
    Widget section(final String title) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Text(title, style: heading),
    );
    return FutureBuilder<Map<String, List<LicenseEntry>>>(
      future: _licenses,
      builder: (final context, final snapshot) {
        final all = snapshot.data ?? const {};
        final query = _filter.trim().toLowerCase();
        final packages = [
          for (final name in all.keys)
            if (query.isEmpty || name.toLowerCase().contains(query)) name,
        ];
        return ListView(
          key: const PageStorageKey('third-party'),
          padding: const EdgeInsets.only(bottom: 16),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Text(
                tr(
                  'E.D.N.A. is built on the work of others. Thank you! '
                  'Elite Dangerous is a trademark of Frontier Developments '
                  'plc; E.D.N.A. is not made or endorsed by Frontier.',
                ),
                style: TextStyle(color: EdnaTheme.label),
              ),
            ),
            section(tr('Fonts, artwork and data')),
            for (final c in bundledAssets) _CreditTile(credit: c),
            section(tr('Data services')),
            for (final c in dataServices) _CreditTile(credit: c),
            section(
              snapshot.hasData
                  ? tr('Libraries ({n})', {'n': '${all.length}'})
                  : tr('Libraries'),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                key: const ValueKey('third-party-filter'),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: tr('Filter libraries'),
                  isDense: true,
                ),
                onChanged: (final value) => setState(() => _filter = value),
              ),
            ),
            if (!snapshot.hasData)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else
              for (final name in packages)
                ListTile(
                  key: ValueKey('library-$name'),
                  dense: true,
                  leading: const Icon(Icons.extension_outlined),
                  title: Text(name),
                  subtitle: Text(
                    all[name]!.length == 1
                        ? tr('1 licence')
                        : tr('{n} licences', {'n': '${all[name]!.length}'}),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          LicenseTextPage(package: name, entries: all[name]!),
                    ),
                  ),
                ),
          ],
        );
      },
    );
  }
}

class _CreditTile extends StatelessWidget {
  const _CreditTile({required this.credit});

  final ThirdPartyCredit credit;

  @override
  Widget build(final BuildContext context) {
    final c = credit;
    return ListTile(
      key: ValueKey('credit-${c.name}'),
      dense: true,
      leading: Icon(
        c.license == 'API' ? Icons.cloud_outlined : Icons.brush_outlined,
      ),
      title: Text(c.name),
      subtitle: Text(
        [c.author, if (c.license != 'API') c.license, ?c.url].join('\n'),
      ),
      isThreeLine: c.url != null,
      trailing: c.licenseAsset == null ? null : const Icon(Icons.chevron_right),
      onTap: c.licenseAsset == null
          ? null
          : () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => FutureBuilder<String>(
                  future: rootBundle.loadString(c.licenseAsset!),
                  builder: (final context, final text) => LicenseTextPage(
                    package: c.name,
                    entries: [
                      if (text.data case final t?)
                        LicenseEntryWithLineBreaks([c.name], t),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

/// The licence texts of one package.
class LicenseTextPage extends StatelessWidget {
  const LicenseTextPage({
    super.key,
    required this.package,
    required this.entries,
  });

  final String package;
  final List<LicenseEntry> entries;

  @override
  Widget build(final BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(package)),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final (i, entry) in entries.indexed) ...[
          if (i > 0) const Divider(height: 32),
          for (final p in entry.paragraphs)
            Padding(
              padding: EdgeInsetsDirectional.only(
                bottom: 8,
                start: p.indent == LicenseParagraph.centeredIndent
                    ? 0
                    : 16.0 * p.indent,
              ),
              child: Text(
                p.text,
                textAlign: p.indent == LicenseParagraph.centeredIndent
                    ? TextAlign.center
                    : TextAlign.start,
                style: const TextStyle(fontSize: 13),
              ),
            ),
        ],
      ],
    ),
  );
}
