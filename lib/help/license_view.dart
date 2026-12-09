import 'package:edna/l10n/tr.dart';
import 'package:material_ui/material_ui.dart';

/// The asset with E.D.N.A.'s own licence: the `LICENSE` file at the root of
/// the repository, bundled as it is (see `pubspec.yaml`).
const ednaLicenseAsset = 'LICENSE';

/// E.D.N.A.'s own licence, read from [ednaLicenseAsset].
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
  Widget build(final BuildContext context) => FutureBuilder<String>(
    future: _text,
    builder: (final context, final snapshot) {
      if (snapshot.hasError) {
        return Center(child: Text(tr('The licence could not be read.')));
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      return SingleChildScrollView(
        key: const PageStorageKey('edna-license'),
        padding: const EdgeInsets.all(16),
        child: SelectableText(
          snapshot.requireData.trim(),
          key: const ValueKey('edna-license-text'),
        ),
      );
    },
  );
}
