import 'package:edna/emergency/emergency_services.dart';
import 'package:material_ui/material_ui.dart';

/// Where the E.D.N.A. server hands out the logo of a service, see
/// `serveEmergencyLogo`.
const emergencyLogoPath = '/emergency/logos/';

/// The token of this browser, which the server hands logos to paired
/// clients only by; set by the web client, see `WebClientConnection.token`.
String? Function()? emergencyLogoToken;

/// The logo from the server the web client was loaded from: same origin, so
/// no website has to allow it, and the browser keeps it for a day, then asks
/// again with its ETag.
ImageProvider emergencyLogo(final EmergencyService service) {
  final token = emergencyLogoToken?.call();
  return NetworkImage(
    Uri.base.resolve('$emergencyLogoPath${service.id.name}').toString(),
    headers: token == null ? null : {'Authorization': 'Bearer $token'},
  );
}
