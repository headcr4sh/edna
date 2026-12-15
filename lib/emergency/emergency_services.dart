import 'package:edna/l10n/tr.dart';
import 'package:edna/network/remote_image.dart';
import 'package:material_ui/material_ui.dart';

/// Which of the [emergencyServices] a service is.
enum EmergencyServiceId { fuelRats, hullSeals }

/// A group of players who help commanders in distress, free of charge. See
/// [emergencyServices].
///
/// E.D.N.A. bundles none of their artwork: the [logo] is loaded from the
/// group's own website when the page is shown, so it is always theirs and
/// up to date; without it the page draws a badge of its own (see [icon]).
final class EmergencyService {
  const EmergencyService({
    required this.id,
    required this.name,
    required this.accent,
    required this.icon,
    required this.logo,
    required this.request,
    required this.website,
  });

  final EmergencyServiceId id;

  /// The name, as the group writes it; not translated.
  final String name;

  /// The colour of the group's own branding.
  final Color accent;

  /// The badge drawn while (or when) the logo cannot be loaded.
  final IconData icon;

  /// The logo, on the group's website.
  final Uri logo;

  /// The [logo], kept for a day, then asked whether it changed.
  RemoteImage get logoImage => RemoteImage(
    '$emergencyLogoPath${id.name}',
    logo,
    maxAge: const Duration(hours: 24),
  );

  /// Where to ask for help.
  final Uri request;

  final Uri website;

  /// What they do, in a few words.
  String get tagline => switch (id) {
    EmergencyServiceId.fuelRats => tr('Emergency refuelling'),
    EmergencyServiceId.hullSeals => tr('Hull repairs & broken canopies'),
  };

  /// When to call them.
  List<String> get callWhen => switch (id) {
    EmergencyServiceId.fuelRats => [
      tr('Your tank is too low to reach a scoopable star or a station.'),
      tr('You ran dry and are stranded, however far out you are.'),
    ],
    EmergencyServiceId.hullSeals => [
      tr('Your hull is too damaged to make it to a station safely.'),
      tr('Your canopy is cracked or broken (Code Black).'),
      tr('Your SRV is stuck on a planet (the KingFishers).'),
    ],
  };

  /// The label of the button which asks for help.
  String get requestLabel => switch (id) {
    EmergencyServiceId.fuelRats => tr('I need fuel'),
    EmergencyServiceId.hullSeals => tr('I need repairs'),
  };
}

/// Where the E.D.N.A. server hands out the logos of the groups.
const emergencyLogoPath = '/emergency/logos/';

/// The logo the E.D.N.A. server hands out at [path], see
/// [EmergencyService.logoImage].
RemoteImage? emergencyLogoAt(final String path) =>
    path.startsWith(emergencyLogoPath)
    ? emergencyServices
          .where((s) => s.logoImage.path == path)
          .firstOrNull
          ?.logoImage
    : null;

/// The groups the emergency page lists, in this order.
final List<EmergencyService> emergencyServices = [
  EmergencyService(
    id: EmergencyServiceId.fuelRats,
    name: 'The Fuel Rats',
    accent: const Color(0xFFD65050),
    icon: Icons.local_gas_station,
    logo: Uri.parse('https://fuelrats.com/static/favicon/pwa-icon-512.png'),
    request: Uri.parse('https://fuelrats.com/i-need-fuel'),
    website: Uri.parse('https://fuelrats.com'),
  ),
  EmergencyService(
    id: EmergencyServiceId.hullSeals,
    name: 'The Hull Seals',
    accent: const Color(0xFFF7931E),
    icon: Icons.build,
    logo: Uri.parse('https://hullseals.space/images/emblem_loss.png'),
    request: Uri.parse('https://hullseals.space/repair-requests/'),
    website: Uri.parse('https://hullseals.space'),
  ),
];
