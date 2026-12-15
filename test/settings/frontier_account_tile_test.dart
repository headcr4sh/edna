import 'package:edna/app_mode.dart' show EdnaAppMode;
import 'package:edna/frontier/frontier_auth.dart' show FrontierAuth;
import 'package:edna/frontier/frontier_oauth.dart' show FrontierOAuth;
import 'package:edna/settings/frontier_account_tile.dart';
import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late List<Uri> opened;
  String? copied;

  setUp(() {
    opened = [];
    copied = null;
    FrontierAuth().configure(
      EdnaAppMode.server,
      redirectEndpoints: () => const ['127.0.0.1:7500'],
      oauth: () => FrontierOAuth(clientId: 'edna-test'),
    );
  });
  tearDown(() => FrontierAuth().configure(EdnaAppMode.client));

  Future<void> show(final WidgetTester tester, {required bool browser}) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FrontierAccountTile(
            open: (url) async {
              opened.add(url);
              return browser;
            },
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('frontier-login')));
    await tester.pumpAndSettle();
  }

  testWidgets('a login opens the page of Frontier in the browser', (
    tester,
  ) async {
    await show(tester, browser: true);

    final url = FrontierAuth().state.loginUrl!;
    expect(opened, [Uri.parse(url)]);
    expect(find.textContaining('If it did not open'), findsOneWidget);
    // Copying is offered all the same.
    await tester.tap(find.byKey(const ValueKey('frontier-copy-link')));
    await tester.pumpAndSettle();
    expect(copied, url);
    expect(find.text('Address copied'), findsOneWidget);
  });

  testWidgets('without a browser the address is there to be copied', (
    tester,
  ) async {
    await show(tester, browser: false);

    final url = FrontierAuth().state.loginUrl!;
    expect(find.textContaining('No browser could be opened'), findsOneWidget);
    expect(find.textContaining(url), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('frontier-copy-link')));
    await tester.pumpAndSettle();
    expect(copied, url);

    // Trying again asks the browser again.
    await tester.tap(find.byKey(const ValueKey('frontier-open-browser')));
    await tester.pumpAndSettle();
    expect(opened, hasLength(2));
  });
}
