import 'package:url_launcher/url_launcher.dart' as launcher;

/// Opens [url] outside of E.D.N.A.: in the browser of the system, or in a
/// new tab of the browser the web client runs in. Returns whether it did.
Future<bool> openLink(final Uri url) async {
  try {
    return await launcher.launchUrl(
      url,
      mode: launcher.LaunchMode.externalApplication,
      webOnlyWindowName: '_blank',
    );
  } on Object {
    return false;
  }
}
