import 'dart:async' show unawaited;

import 'package:edna/emergency/open_link.dart' show openLink;
import 'package:edna/help/license_view.dart' show LicenseView;
import 'package:edna/l10n/tr.dart';
import 'package:edna/theme/hud_fx.dart' show HudAppBar;
import 'package:edna/theme/hud_shapes.dart' show HudBorder;
import 'package:edna/widgets/elite_loader.dart';
import 'package:edna/widgets/hud_section.dart' show HudSectionHeading;
import 'package:edna/theme/edna_theme.dart';
import 'package:flutter/foundation.dart'
    show
        LicenseEntry,
        LicenseEntryWithLineBreaks,
        LicenseParagraph,
        LicenseRegistry;
import 'package:edna/widgets/hud_search.dart';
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
    this.licenseUrl,
    this.supportUrl,
  });

  final String name;
  final String author;
  final String license;
  final String? url;

  /// The full licence text, if it is bundled with the app.
  final String? licenseAsset;

  /// Where the licence is published, when its text is not bundled.
  final String? licenseUrl;

  /// Where players can support the makers with money, as they ask for it.
  final String? supportUrl;
}

/// Who wrote E.D.N.A., as named in `LICENSE` and `assets/CREDITS.txt`.
/// The avatars are theirs from Inara, bundled under `assets/authors/`.
typedef EdnaAuthor = ({String name, String commander, String github});

const List<EdnaAuthor> ednaAuthors = [
  (name: 'Benjamin P. Jung', commander: 'headcr4sh', github: 'headcr4sh'),
  (name: 'Klaus Reimer', commander: 'Kayahr', github: 'kayahr'),
];

/// The licence of the Elite Dangerous Wiki, like all of Fandom's.
const _ccBySa3 = 'https://creativecommons.org/licenses/by-sa/3.0/';

/// The fonts, pictures and game data bundled with E.D.N.A., see
/// `assets/CREDITS.txt`.
const List<ThirdPartyCredit> bundledAssets = [
  ThirdPartyCredit(
    name: 'Aldrich (headings, tabs and buttons)',
    author: 'Matthew Desmond, MADType',
    license: 'SIL Open Font License 1.1',
    url: 'https://github.com/librefonts/aldrich',
    licenseAsset: 'assets/fonts/Aldrich-OFL.txt',
  ),
  ThirdPartyCredit(
    name: 'Sintony (text)',
    author: 'Eduardo Rodríguez Tunni',
    license: 'SIL Open Font License 1.1',
    url: 'https://github.com/etunni/sintony',
    licenseAsset: 'assets/fonts/Sintony-OFL.txt',
  ),
  ThirdPartyCredit(
    name: 'Share Tech Mono (numeric readouts)',
    author: 'Carrois Type Design, Ralph du Carrois',
    license: 'SIL Open Font License 1.1',
    url: 'https://fonts.google.com/specimen/Share+Tech+Mono',
    licenseAsset: 'assets/fonts/ShareTechMono-OFL.txt',
  ),
  // The icons of ICARUS Terminal (lib/theme/icarus_icons.dart), imported by
  // tool/update_icarus_icons.dart; part of them are based on the icons of
  // the game, see doc/icarus.md.
  ThirdPartyCredit(
    name: 'ICARUS Terminal icons',
    author:
        'Iain Collins; partly based on edassets.org and the icons of Elite '
        'Dangerous',
    license: 'ISC',
    url: 'https://github.com/iaincollins/icarus',
    licenseAsset: 'assets/licenses/ICARUS-ISC.txt',
  ),
  ThirdPartyCredit(
    name: 'Elite Dangerous orbital installation symbol',
    author: 'Frontier Developments plc',
    license: 'Elite Dangerous Media Usage Rules',
    url: 'https://www.elitedangerous.com',
  ),
  // The wing symbols of the Wing page (assets/wing/), rendered from the SVGs
  // of EDAssets without the gauge below them.
  ThirdPartyCredit(
    name: 'EDAssets wing icons',
    author: 'CMDR SpyTec (fan-made, after the icons of Elite Dangerous)',
    license: 'MIT',
    url: 'https://edassets.org/#/wings',
    licenseAsset: 'assets/licenses/EDAssets-MIT.txt',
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
  // The stats and the engineering of the codex
  // (lib/codex/coriolis_catalogue.dart) are generated from it.
  ThirdPartyCredit(
    name: 'coriolis-data',
    author: 'EDCD, Coriolis.io; game data of Frontier Developments plc',
    license: 'Data: Frontier Developments plc, used with credit',
    url: 'https://github.com/EDCD/coriolis-data',
  ),
  // The engineering on foot, the technology brokers, the unlocks of the
  // engineers, where things are found and German names of the codex
  // (lib/codex/edengineer_catalogue.dart) are generated from it.
  ThirdPartyCredit(
    name: 'EDEngineer',
    author: 'Max (msarilar) and contributors',
    license: 'MIT',
    url: 'https://github.com/msarilar/EDEngineer',
    licenseAsset: 'assets/licenses/EDEngineer-MIT.txt',
  ),
  // The entries of the codex of the game (lib/codex/canonn_catalogue.dart)
  // are generated from its codex reference, see doc/canonn.md.
  ThirdPartyCredit(
    name: 'Canonn codex reference',
    author: 'Canonn Interstellar Research Group',
    license: 'Community data, no licence stated',
    url: 'https://canonn.science',
  ),
  // What E.D.N.A. knows of the X52 (lib/input/x52_display.dart): the
  // protocol of its display and lights, and the udev rule; no code.
  ThirdPartyCredit(
    name: 'libx52 (how the display, lights and ministick of the X52 work)',
    author: 'Nirenjan Krishnan',
    license: 'GPL-2.0; only the protocol is used, no code',
    url: 'https://github.com/nirenjan/libx52',
  ),
  // What GX52 found out about the X52 Pro (lib/input/x52_display.dart,
  // x52_mouse.dart): the brightness the throttle's LEDs need, and the evdev
  // codes of the ministick; no code.
  ThirdPartyCredit(
    name: 'GX52 (the LEDs of the throttle, the ministick)',
    author: 'Roberto Leinardi and contributors',
    license: 'GPL-3.0; only its documentation is used, no code',
    url: 'https://github.com/leinardi/gx52',
  ),
  // The files of the OpenRazer kernel driver through which the lights of
  // Razer devices are set on Linux (lib/input/razer_sysfs.dart); no code.
  ThirdPartyCredit(
    name: 'OpenRazer (the lights of Razer devices)',
    author: 'The OpenRazer contributors',
    license: 'GPL-2.0; only its driver\'s files are written, no code',
    url: 'https://openrazer.github.io',
  ),
  // The REST API of the Chroma SDK which Razer Synapse serves on Windows
  // (lib/input/razer_chroma_sdk.dart, doc/razer-chroma.md); no code.
  ThirdPartyCredit(
    name: 'Razer Chroma SDK (the lights of Razer devices on Windows)',
    author: 'Razer, Inc.',
    license: 'only its API is used, no code',
    url: 'https://assets.razerzone.com/dev_portal/REST/html/index.html',
  ),
  // The protocol of VIA, as QMK defines it, through which the lights of
  // keyboards are set (lib/input/qmk_via.dart, doc/qmk-via.md); no code.
  ThirdPartyCredit(
    name: 'QMK Firmware (the lights of keyboards with VIA)',
    author: 'The QMK contributors',
    license: 'GPL-2.0-or-later; only its protocol is used, no code',
    url: 'https://qmk.fm',
  ),
  ThirdPartyCredit(
    name: 'VIA (its protocol and the names of the light groups)',
    author: 'The VIA team',
    license: 'GPL-3.0; no code is used',
    url: 'https://caniusevia.com',
  ),
  // The LampArray reports of the HID Usage Tables, through which devices
  // such as the Dark Mount are lit (lib/input/lamp_array.dart); no code.
  ThirdPartyCredit(
    name: 'HID LampArray (the lights of the be quiet! Dark Mount and others)',
    author: 'USB Implementers Forum, Microsoft',
    license: 'only the published specification is used, no code',
    url:
        'https://learn.microsoft.com/windows-hardware/design/component-guidelines/dynamic-lighting-devices',
  ),
  // What the community found out about the Dark Mount's protocol
  // (lib/input/dark_mount.dart, doc/bequiet-dark-mount.md); no code.
  ThirdPartyCredit(
    name: 'OnyxIO (the protocol of the Dark Mount\'s display keys)',
    author: 'Moepchi',
    license: 'MIT; only its documentation is used, no code',
    url: 'https://github.com/Moepchi/OnyxIO',
  ),
  ThirdPartyCredit(
    name: 'darkmount-linux-oss (the frames and sessions of QLink)',
    author: 'RJCogburn',
    license: 'MIT; only its documentation is used, no code',
    url: 'https://github.com/RJCogburn/darkmount-linux-oss',
  ),
  ThirdPartyCredit(
    name: 'OverMount (Dark Mount lighting, keyboard layout and bindings)',
    author: 'kosherplay-betatester',
    license: 'MIT; only its documentation is used, no code',
    url:
        'https://github.com/kosherplay-betatester/overmount/blob/main/docs/QLINK_KEYBOARD.md',
  ),
  ThirdPartyCredit(
    name: 'Dark Mount Setup (LED layout, JPEG identification and display keys)',
    author: 'Dark Mount Setup contributors',
    license: 'protocol and user-supplied colour layout only, no code',
    url:
        'https://github.com/headcr4sh/edna/blob/main/doc/bequiet-dark-mount.md',
  ),
  ThirdPartyCredit(
    name: 'Elite (1984) cargo canister (Dark Mount Cargo scoop icon)',
    author: 'David Braben and Ian Bell, documentation by Mark Moxon',
    license: 'Original vector drawing by E.D.N.A. inspired by the game',
    url: 'https://elite.bbcelite.com/compare/main/variable/ship_canister.html',
  ),
  // The callouts of the X52's lights (lib/settings/x52_lights_editor.dart)
  // are laid out like a bindings template of the DCS World community; the
  // drawing itself is E.D.N.A.'s own (assets/images/x52_pro.webp).
  ThirdPartyCredit(
    name: 'Layout of the X52 Pro bindings card',
    author: 'DCS World user files',
    license: 'The idea only; nothing is copied',
    url:
        'https://files.digitalcombatsimulator.com/upload/iblock/2a9/ckxobes0oo88mz624nb430011trt1wfp/x52pro_template.jpg',
  ),
  ThirdPartyCredit(
    name: 'Commodity mean prices',
    author: 'Frontier Developments, EDDN contributors and edgalaxydata.space',
    license: 'Game data from public community observations',
    url: 'https://edgalaxydata.space/EDDN/',
  ),
  ThirdPartyCredit(
    name: 'EDDN observations for body prediction',
    author: 'EDDN contributors and edgalaxydata.space',
    license: 'Community observations used for model training',
    url: 'https://edgalaxydata.space/EDDN/',
  ),
  ThirdPartyCredit(
    name: 'Exploration value formulae',
    author: 'MattG and Frontier Forums contributors',
    license: 'Community research, no licence stated',
    url:
        'https://forums.frontier.co.uk/threads/exploration-value-formulae.232000/',
  ),
  ThirdPartyCredit(
    name: 'Elite Pulsar – Neutron star jets',
    author: 'CMDR Kayahr and Aster',
    license: 'Community research, no licence stated',
    url: 'https://github.com/asterborne/elite-pulsar',
  ),
  ThirdPartyCredit(
    name: 'Elite Meridian – Planetary rotation',
    author: 'CMDR Kayahr and Codex',
    license: 'Community research, no licence stated',
    url: 'https://github.com/kayahr/elite-meridian',
  ),
  ThirdPartyCredit(
    name: 'Elite Dangerous Astrometrics – Planets and Moons',
    author: 'CMDR Orvidius and EDAstro contributors',
    license: 'Website',
    url: 'https://edastro.com/mapcharts/files.html',
  ),
  ThirdPartyCredit(
    name: 'EDMC-Canonn – Orbital encounters',
    author: 'Canonn Interstellar Research Group',
    license: 'Website',
    url: 'https://github.com/canonn-science/EDMC-Canonn/releases/tag/7.7.0',
  ),
  ThirdPartyCredit(
    name: 'Fleet Carrier fuel estimates',
    author: 'New Pilots Initiative (NEWP)',
    license: 'Community formula',
    url: 'https://newp.io/fc-calculator',
  ),
  ThirdPartyCredit(
    name: 'Dart Image Library',
    author: 'Brendan Duncan',
    license: 'MIT',
    url: 'https://pub.dev/packages/image',
  ),
  ThirdPartyCredit(
    name: 'Dart Archive',
    author: 'Brendan Duncan',
    license: 'MIT',
    url: 'https://pub.dev/packages/archive',
  ),
  ThirdPartyCredit(
    name: 'zlib',
    author: 'Jean-loup Gailly and Mark Adler',
    license: 'zlib',
    url: 'https://zlib.net/',
    licenseUrl: 'https://github.com/madler/zlib/blob/v1.4/LICENSE',
  ),
  ThirdPartyCredit(
    name: 'Dart XML',
    author: 'Lukas Renggli',
    license: 'MIT',
    url: 'https://pub.dev/packages/xml',
  ),
  ThirdPartyCredit(
    name: 'Hyperspace fuel equation and FSD specifications',
    author: 'Elite Dangerous Wiki contributors',
    license: 'Community research and game data',
    url:
        'https://elite-dangerous.fandom.com/wiki/Frame_Shift_Drive#Hyperspace_Fuel_Equation',
  ),
  ThirdPartyCredit(
    name: 'Metal_rich.png',
    author: 'CMDR Mandrac (Elite Dangerous, Frontier Developments plc)',
    license: 'Website',
    url: 'https://elite-dangerous.fandom.com/wiki/File:Metal_rich.png',
  ),
  ThirdPartyCredit(
    name: 'Exobiology habitat observations',
    author: 'Deep Space Network',
    license: 'Website',
    url:
        'https://ed-dsn.net/en/conditions-of-emergence-of-exobiological-species-on-planets-a-atmosphere-fine/',
  ),
  ThirdPartyCredit(
    name: 'How long docking is granted',
    author: 'Elite Dangerous Wiki contributors',
    license: 'Community research and game data',
    url: 'https://elite-dangerous.fandom.com/wiki/Docking',
  ),
  ThirdPartyCredit(
    name:
        'EDDI (where the landing pads of a station are, names of suit and weapon modifications)',
    author: 'The EDCD organization EDDI development team',
    license: 'Apache-2.0',
    url: 'https://github.com/EDCD/EDDI',
    licenseAsset: 'assets/licenses/EDDI-Apache-2.0.txt',
  ),
  ThirdPartyCredit(
    name: 'LandingPad (fleet carrier pad numbering)',
    author: 'Bernd Gollesch',
    license: 'Game data, credited in an independent diagram',
    url: 'https://github.com/bgol/LandingPad',
  ),
  ThirdPartyCredit(
    name: 'Elite Dangerous Inspired Loader',
    author: 'James Panter',
    license: 'MIT',
    url: 'https://codepen.io/jpanter/pen/PWWQXK',
    licenseAsset: 'assets/licenses/EliteLoader-MIT.txt',
  ),
  ThirdPartyCredit(
    name: 'GeoPredictor',
    author: 'mcmuttons and contributors',
    license: 'MIT',
    url: 'https://github.com/mcmuttons/GeoPredictor',
    licenseAsset: 'assets/licenses/GeoPredictor-MIT.txt',
  ),
  ThirdPartyCredit(
    name: 'EDTS',
    author: 'Andy Martin',
    license: 'BSD 3-Clause',
    url: 'https://bitbucket.org/Esvandiary/edts',
    licenseAsset: 'assets/licenses/EDTS-BSD-3-Clause.txt',
  ),
  // Independent datasets for the optional Galaxy Map layers.
  ThirdPartyCredit(
    name: 'EliteDangerousRegionMap',
    author: 'Ben Peddell',
    license: 'MIT',
    url: 'https://github.com/klightspeed/EliteDangerousRegionMap',
    licenseAsset: 'assets/licenses/EliteDangerousRegionMap.txt',
  ),
  ThirdPartyCredit(
    name: 'Galactic Exploration Catalog',
    author: 'EDAstro, CMDR Orvidius and GEC contributors',
    license: 'CC BY-NC-SA 3.0',
    url: 'https://edastro.com/gec/',
    licenseUrl: 'https://creativecommons.org/licenses/by-nc-sa/3.0/',
  ),
  ThirdPartyCredit(
    name: 'Galactic Mapping Project',
    author: 'GMP contributors, EDSM and CMDR Orvidius (EDAstro)',
    license: 'CC BY-NC-SA 3.0 (EDAstro)',
    url: 'https://edastro.com/gec/APIinfo',
    licenseUrl: 'https://creativecommons.org/licenses/by-nc-sa/3.0/',
  ),
  ThirdPartyCredit(
    name: 'Raven Colonial (construction materials)',
    author: 'njthomson and Raven Colonial contributors',
    license: 'GPL-3.0',
    url:
        'https://github.com/njthomson/RavenColonialWeb/blob/main/src/assets/haul-costs.json',
    licenseAsset: 'assets/licenses/SrvSurvey-GPL-3.0.txt',
  ),
  ThirdPartyCredit(
    name: 'SrvSurvey',
    author: 'njthomson and SrvSurvey contributors',
    license: 'GPL-3.0',
    url: 'https://github.com/njthomson/SrvSurvey',
    licenseAsset: 'assets/licenses/SrvSurvey-GPL-3.0.txt',
  ),
  ThirdPartyCredit(
    name: 'CanonnED3D-Map',
    author: 'Canonn Interstellar Research Group',
    license: 'MIT',
    url: 'https://github.com/canonn-science/CanonnED3D-Map',
    licenseAsset: 'assets/licenses/CanonnED3D-Map-MIT.txt',
  ),
  // The ship modules, materials and commodities (lib/ship/module_catalogue.dart,
  // lib/materials/material_catalogue.dart,
  // lib/codex/fdev_catalogue.dart) are generated from it.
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
    license: 'API, nightly dumps and outfitting data',
    url: 'https://www.edsm.net',
  ),
  // Route plotting (neutron, galaxy), the nearest services, colonies and the
  // best prices nearby, see DataKind.spanshRoute, spanshStations,
  // spanshSystems.
  ThirdPartyCredit(
    name: 'Spansh',
    author: 'spansh.co.uk',
    license: 'API',
    url: 'https://spansh.co.uk',
  ),
  ThirdPartyCredit(
    name: 'Spansh Data Dumps',
    author: 'CMDR Spansh and contributors',
    license: 'Community data, no licence stated',
    url: 'https://www.spansh.co.uk/dumps',
  ),
  ThirdPartyCredit(
    name: 'Inara',
    author: 'inara.cz',
    license: 'API',
    url: 'https://inara.cz',
    supportUrl: 'https://www.patreon.com/cw/artieinara/membership',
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
  ThirdPartyCredit(
    name: 'Raven Colonial (station types, layouts and colony points)',
    author: 'njthomson',
    license: 'Game data',
    url:
        'https://github.com/njthomson/RavenColonialWeb/blob/main/src/site-data.ts',
  ),
  ThirdPartyCredit(
    name: 'Raven Colonial (economy model)',
    author: 'njthomson',
    license: 'Community measurements',
    url:
        'https://github.com/njthomson/RavenColonialWeb/blob/main/src/economy-model2.ts',
  ),
  ThirdPartyCredit(
    name: 'EDColonisation (market links)',
    author: 'Herzbube',
    license: 'Community measurements',
    url: 'https://wiki.herzbube.ch/wiki/EDColonisation#Strong_and_weak_links',
  ),
  // The RES nearest to the player, on the system map while mining, see doc/edtools.md.
  ThirdPartyCredit(
    name: 'RES Distances Calculator (edtools.cc)',
    author: 'CMDR VicTic',
    license: 'Data offered for download, bundled; no licence stated',
    url: 'https://edtools.cc/res.php',
  ),
  // When a system ticks, on the local news page, see doc/edcas.md.
  ThirdPartyCredit(
    name: 'EDCAS (BGS ticks)',
    author: 'Legion LXVI and the commanders who send it their journals',
    license: 'API',
    url: 'https://edcas.de',
  ),
  // What commanders reported about a system, on client request, and the
  // events the player may send it, see doc/edastro.md.
  ThirdPartyCredit(
    name: 'EDAstro (systems, Galactic Exploration Catalog)',
    author: 'CMDR Orvidius and the commanders who send EDAstro their finds',
    license: 'API, CC BY-NC-SA 3.0',
    url: 'https://edastro.com/api-details.html',
    licenseUrl: 'https://creativecommons.org/licenses/by-nc-sa/3.0/',
  ),
  // The ship of the player, opened from the loadout, see Shipyard.
  ThirdPartyCredit(
    name: 'EDSY (loadout: link)',
    author: 'taleden',
    license: 'Website',
    url: 'https://edsy.org',
  ),
  ThirdPartyCredit(
    name: 'Coriolis (loadout: link)',
    author: 'EDCD',
    license: 'Website',
    url: 'https://coriolis.io',
  ),
  // Linked from the details of a commander, see gankersOrgUrl. Only a link:
  // gankers.org asks programs not to read its pages.
  ThirdPartyCredit(
    name: 'gankers.org (commander details: link)',
    author: 'Galactic Gank Initiative',
    license: 'Website',
    url: 'https://gankers.org/elite',
  ),
  // The articles the codex links to, opened in the browser. Only
  // links: Fandom's terms forbid automated access, see doc/fandom-wiki.md.
  ThirdPartyCredit(
    name: 'Elite Dangerous Wiki (codex: links)',
    author: 'The contributors of the Elite Dangerous Wiki, Fandom',
    license: 'CC BY-SA 3.0',
    licenseUrl: _ccBySa3,
    url: 'https://elite-dangerous.fandom.com/wiki/Elite_Dangerous_Wiki',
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
    name:
        'Frontier: account login, Companion API, Galnet with its images, '
        'news and update notes, server status',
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
          // E.D.N.A.'s own licence comes first, see `LicenseView`.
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

/// All licences on one page: E.D.N.A.'s own first (see [LicenseView]), then
/// the fonts, artwork and data it bundles, the services it talks to, and the
/// libraries it is built from, each with its licence.
class LicensesView extends StatefulWidget {
  const LicensesView({super.key, this.licenses, this.ednaLicense});

  /// The licences of the libraries, for tests; else [collectLicenses].
  final Future<Map<String, List<LicenseEntry>>>? licenses;

  /// E.D.N.A.'s licence, for tests; else read from its asset.
  final Future<String>? ednaLicense;

  @override
  State<LicensesView> createState() => _LicensesViewState();
}

class _LicensesViewState extends State<LicensesView> {
  late final Future<Map<String, List<LicenseEntry>>> _licenses =
      widget.licenses ?? collectLicenses();
  String _filter = '';

  @override
  Widget build(
    final BuildContext context,
  ) => FutureBuilder<Map<String, List<LicenseEntry>>>(
    future: _licenses,
    builder: (final context, final snapshot) {
      final all = snapshot.data ?? const {};
      final query = _filter.trim().toLowerCase();
      final packages = [
        for (final name in all.keys)
          if (query.isEmpty || name.toLowerCase().contains(query)) name,
      ];
      return Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            key: const PageStorageKey('licenses'),
            padding: const EdgeInsets.all(16),
            children: [
              HudSectionHeading(
                key: const ValueKey('licenses-authors'),
                icon: Icons.person_outline,
                title: tr('Authors'),
              ),
              // Side by side where there is room, else one below the other.
              LayoutBuilder(
                builder: (final context, final box) => box.maxWidth < 480
                    ? Column(
                        children: [
                          for (final a in ednaAuthors) _AuthorTile(author: a),
                        ],
                      )
                    : IntrinsicHeight(
                        child: Row(
                          key: const ValueKey('authors-row'),
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 8,
                          children: [
                            for (final a in ednaAuthors)
                              Expanded(child: _AuthorTile(author: a)),
                          ],
                        ),
                      ),
              ),
              const SizedBox(height: 12),
              HudSectionHeading(
                key: const ValueKey('licenses-edna'),
                icon: Icons.gavel_outlined,
                title: tr("E.D.N.A.'s licence"),
              ),
              LicenseView(text: widget.ednaLicense),
              HudSectionHeading(
                key: const ValueKey('licenses-assets'),
                icon: Icons.brush_outlined,
                title: tr('Fonts, artwork and data'),
                intro: tr(
                  'E.D.N.A. is built on the work of others. Thank you! '
                  'E.D.N.A. was created using assets and imagery from '
                  'Elite Dangerous, with the permission of Frontier '
                  'Developments plc, for non-commercial purposes. It is '
                  'not endorsed by nor reflects the views or opinions of '
                  'Frontier Developments and no employee of Frontier '
                  'Developments was involved in the making of it.',
                ),
              ),
              for (final c in bundledAssets) _CreditTile(credit: c),
              const SizedBox(height: 12),
              HudSectionHeading(
                key: const ValueKey('licenses-services'),
                icon: Icons.cloud_outlined,
                title: tr('Data services'),
              ),
              for (final c in dataServices) _CreditTile(credit: c),
              const SizedBox(height: 12),
              HudSectionHeading(
                key: const ValueKey('licenses-libraries'),
                icon: Icons.extension_outlined,
                title: snapshot.hasData
                    ? tr('Libraries ({n})', {'n': '${all.length}'})
                    : tr('Libraries'),
              ),
              HudSearchField(
                key: const ValueKey('third-party-filter'),
                hintText: tr('Filter libraries'),
                onChanged: (final value) => setState(() => _filter = value),
              ),
              const SizedBox(height: HudSearch.resultsGap + 4),
              if (!snapshot.hasData)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: EliteLoader()),
                )
              else
                for (final name in packages)
                  _HudRow(
                    key: ValueKey('library-$name'),
                    icon: Icons.extension_outlined,
                    title: name,
                    subtitle: all[name]!.length == 1
                        ? tr('1 licence')
                        : tr('{n} licences', {'n': '${all[name]!.length}'}),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            LicenseTextPage(package: name, entries: all[name]!),
                      ),
                    ),
                  ),
            ],
          ),
        ),
      );
    },
  );
}

/// A line of the libraries: framed like the fields above it, lit on hover.
class _HudRow extends StatelessWidget {
  const _HudRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(final BuildContext context) {
    final accent = EdnaTheme.orange;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: HudSearch.fill,
        shape: HudBorder(side: EdnaTheme.frameSide()),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            child: Row(
              children: [
                Icon(icon, size: 20, color: accent),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: EdnaTheme.textHighEmphasis,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: EdnaTheme.fontSmall,
                          color: EdnaTheme.label,
                        ),
                      ),
                    ],
                  ),
                ),
                if (onTap != null)
                  Icon(Icons.chevron_right, color: EdnaTheme.label),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Something E.D.N.A. uses which others made: who, under which licence,
/// where. Tapped, it shows the licence text where one is bundled, else the
/// website.
/// One author of E.D.N.A., with links to GitHub and Inara.
class _AuthorTile extends StatelessWidget {
  const _AuthorTile({required this.author});

  final EdnaAuthor author;

  @override
  Widget build(final BuildContext context) {
    final accent = EdnaTheme.orange;
    Widget link(final String label, final Uri url) => InkWell(
      key: ValueKey('author-$label-${author.commander}'),
      onTap: () => unawaited(openLink(url)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text(
          label,
          style: TextStyle(
            fontSize: EdnaTheme.fontSmall,
            color: accent,
            decoration: TextDecoration.underline,
            decorationColor: accent.withValues(alpha: 0.5),
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: accent.withValues(alpha: 0.05),
        shape: HudBorder(side: EdnaTheme.frameSide()),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: EdnaTheme.frame(color: accent),
                  image: DecorationImage(
                    image: AssetImage('assets/authors/${author.github}.webp'),
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      author.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: EdnaTheme.textHighEmphasis,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tr('CMDR {name}', {'name': author.commander}),
                      style: TextStyle(
                        fontSize: EdnaTheme.fontSmall,
                        color: EdnaTheme.label,
                      ),
                    ),
                    Wrap(
                      spacing: 16,
                      children: [
                        link(
                          'GitHub',
                          Uri.https('github.com', '/${author.github}'),
                        ),
                        link(
                          'Inara',
                          Uri.https('inara.cz', '/elite/searchglobal/', {
                            'search': author.commander,
                          }),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The name of a site to show: `www.patreon.com` is Patreon.
String _siteName(final String host) {
  final parts = host.split('.');
  final name = parts.length >= 2 ? parts[parts.length - 2] : host;
  return name.isEmpty ? host : name[0].toUpperCase() + name.substring(1);
}

class _CreditTile extends StatelessWidget {
  const _CreditTile({required this.credit});

  final ThirdPartyCredit credit;

  @override
  Widget build(final BuildContext context) {
    final c = credit;
    final url = c.url == null ? null : Uri.parse(c.url!);
    final asset = c.licenseAsset;
    final accent = EdnaTheme.orange;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: accent.withValues(alpha: 0.05),
        shape: HudBorder(side: EdnaTheme.frameSide()),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('credit-${c.name}'),
          onTap: asset != null
              ? () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => FutureBuilder<String>(
                      future: rootBundle.loadString(asset),
                      builder: (final context, final text) => LicenseTextPage(
                        package: c.name,
                        entries: [
                          if (text.data case final t?)
                            LicenseEntryWithLineBreaks([c.name], t),
                        ],
                      ),
                    ),
                  ),
                )
              : url == null
              ? null
              : () => unawaited(openLink(url)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: EdnaTheme.textHighEmphasis,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        c.license == 'API' || c.license == 'Website'
                            ? c.author
                            : '${c.author} · ${c.license}',
                        style: TextStyle(
                          fontSize: EdnaTheme.fontSmall,
                          color: EdnaTheme.label,
                        ),
                      ),
                      if (url != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          url.host,
                          style: TextStyle(
                            fontSize: EdnaTheme.fontSmall,
                            color: accent,
                            decoration: TextDecoration.underline,
                            decorationColor: accent.withValues(alpha: 0.5),
                          ),
                        ),
                      ],
                      if (c.supportUrl case final support?)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: TextButton.icon(
                            key: ValueKey('credit-support-${c.name}'),
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              visualDensity: VisualDensity.compact,
                              alignment: Alignment.centerLeft,
                            ),
                            icon: const Icon(
                              Icons.volunteer_activism,
                              size: 16,
                            ),
                            label: Text(
                              tr('Support {name} on {site}', {
                                'name': c.name,
                                'site': _siteName(Uri.parse(support).host),
                              }),
                            ),
                            onPressed: () =>
                                unawaited(openLink(Uri.parse(support))),
                          ),
                        ),
                    ],
                  ),
                ),
                if (c.licenseUrl case final licence?)
                  IconButton(
                    key: ValueKey('credit-licence-${c.name}'),
                    tooltip: tr('Licence: {license}', {'license': c.license}),
                    icon: Icon(Icons.gavel, size: 18, color: accent),
                    onPressed: () => unawaited(openLink(Uri.parse(licence))),
                  ),
                if (asset != null && url != null)
                  IconButton(
                    tooltip: url.host,
                    icon: Icon(Icons.open_in_new, size: 18, color: accent),
                    onPressed: () => unawaited(openLink(url)),
                  ),
                Icon(
                  asset != null ? Icons.chevron_right : Icons.open_in_new,
                  size: asset != null ? 24 : 18,
                  color: asset != null ? EdnaTheme.label : accent,
                ),
                const SizedBox(width: 4),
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
    appBar: HudAppBar(child: AppBar(title: Text(package.toUpperCase()))),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final (i, entry) in entries.indexed) ...[
          if (i > 0) EdnaTheme.blockGap,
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
                style: const TextStyle(fontSize: EdnaTheme.fontBody),
              ),
            ),
        ],
      ],
    ),
  );
}
