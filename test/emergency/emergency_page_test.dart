import 'dart:convert' show base64Decode;

import 'package:edna/emergency/emergency_services.dart';
import 'package:edna/nav_structure.dart';
import 'package:edna/player_journal/status.dart' show PlayerLocation;
import 'package:edna/status/emergency_page.dart';
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// A 1x1 PNG.
final _pixel = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

void main() {
  Future<void> show(
    final WidgetTester tester,
    final Widget view, {
    final Size size = const Size(1400, 1400),
  }) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: view)));
    await tester.pump();
  }

  group('EmergencyVitals', () {
    test('tells whom to call first', () {
      const fine = EmergencyVitals(fuel: 20, fuelCapacity: 32, hull: 0.9);
      for (final id in EmergencyServiceId.values) {
        expect(fine.reasonFor(id), isNull, reason: id.name);
      }
      const dry = EmergencyVitals(fuel: 2, fuelCapacity: 32);
      expect(
        dry.reasonFor(EmergencyServiceId.fuelRats),
        'Fuel low: 2.0 t of 32 t',
      );
      // The game's own warning counts, also without the size of the tank.
      expect(
        const EmergencyVitals(
          lowFuel: true,
        ).reasonFor(EmergencyServiceId.fuelRats),
        'Fuel low',
      );
      expect(
        const EmergencyVitals(
          hull: 0.31,
        ).reasonFor(EmergencyServiceId.hullSeals),
        'Hull at 31 %',
      );
    });
  });

  testWidgets('lists the groups with a way to call each', (tester) async {
    final opened = <Uri>[];
    await show(
      tester,
      EmergencyView(
        logoFor: (_) => null,
        onOpen: (url) async {
          opened.add(url);
          return true;
        },
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('THE FUEL RATS'), findsOneWidget);
    expect(find.text('THE HULL SEALS'), findsOneWidget);
    expect(find.text('SPEAR'), findsNothing);
    expect(find.byKey(const ValueKey('emergency-oxygen')), findsOneWidget);
    // Without logos, badges of our own.
    for (final id in EmergencyServiceId.values) {
      expect(
        find.byKey(ValueKey('emergency-badge-${id.name}')),
        findsOneWidget,
      );
      expect(find.byKey(ValueKey('emergency-reason-${id.name}')), findsNothing);
    }
    // Fuel and hull always have their place, known or not.
    expect(find.text('Fuel unknown'), findsOneWidget);
    expect(find.text('Hull unknown'), findsOneWidget);
    expect(find.byKey(const ValueKey('emergency-copy')), findsNothing);
    expect(find.byKey(const ValueKey('emergency-outdated')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('emergency-request-fuelRats')));
    await tester.tap(find.byKey(const ValueKey('emergency-request-hullSeals')));
    await tester.tap(find.byKey(const ValueKey('emergency-website-hullSeals')));
    expect(opened, [
      Uri.parse('https://fuelrats.com/i-need-fuel'),
      Uri.parse('https://hullseals.space/repair-requests/'),
      Uri.parse('https://hullseals.space'),
    ]);
  });

  testWidgets('marks whom the ship needs and what to tell them', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await show(
      tester,
      EmergencyView(
        logoFor: (_) => null,
        vitals: const EmergencyVitals(
          fuel: 1.5,
          fuelCapacity: 32,
          lowFuel: true,
          hull: 0.8,
        ),
        commander: 'Jameson',
        system: 'Shinrarta Dezhra',
        gameMode: 'Group',
        group: 'Mobius',
      ),
    );
    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const ValueKey('emergency-reason-fuelRats')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('emergency-reason-hullSeals')),
      findsNothing,
    );
    expect(find.text('Suggestion · Fuel low: 1.5 t of 32 t'), findsOneWidget);
    expect(find.text('Fuel 1.5 t of 32 t'), findsOneWidget);
    expect(find.text('Hull 80 %'), findsOneWidget);
    expect(find.text('Private group Mobius'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('emergency-copy')));
    await tester.pump();
    expect(
      copied,
      'CMDR Jameson · Shinrarta Dezhra · PC · Private group Mobius',
    );
  });

  testWidgets('says that the last known values may be off', (tester) async {
    await show(
      tester,
      EmergencyView(
        logoFor: (_) => null,
        vitals: EmergencyVitals(
          fuel: 20,
          fuelCapacity: 32,
          hull: 0.4,
          outdated: true,
          asOf: DateTime(2026, 12, 30, 20, 15),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Fuel 20.0 t of 32 t'), findsOneWidget);
    expect(find.text('Hull 40 %'), findsOneWidget);
    expect(find.textContaining('may be off. As of '), findsOneWidget);
  });

  testWidgets('says when a link cannot be opened', (tester) async {
    await show(
      tester,
      EmergencyView(logoFor: (_) => null, onOpen: (_) async => false),
    );
    await tester.tap(find.byKey(const ValueKey('emergency-request-fuelRats')));
    await tester.pump();
    expect(
      find.text('Could not open https://fuelrats.com/i-need-fuel'),
      findsOneWidget,
    );
  });

  testWidgets('shows the logos which come, and which websites do not answer', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await show(
        tester,
        EmergencyView(
          logoFor: (s) => s.id == EmergencyServiceId.hullSeals
              ? _FailingImage()
              : MemoryImage(_pixel),
          onOpen: (_) async => true,
        ),
      );
      // Decoding takes real time.
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
    });
    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const ValueKey('emergency-logo-fuelRats')),
      findsOneWidget,
    );
    expect(find.text('Volunteers · free of charge'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('emergency-badge-hullSeals')),
      findsOneWidget,
    );
    expect(find.text('Website not reachable right now'), findsOneWidget);
  });

  testWidgets('a logo already loaded stays when the card is built again', (
    tester,
  ) async {
    final logo = MemoryImage(_pixel);
    Widget view(final Key key) => KeyedSubtree(
      key: key,
      child: EmergencyView(logoFor: (_) => logo, onOpen: (_) async => true),
    );
    await tester.runAsync(() async {
      await show(tester, view(const ValueKey(1)));
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
    });
    expect(
      find.byKey(const ValueKey('emergency-logo-fuelRats')),
      findsOneWidget,
    );
    // New cards, e.g. after an animation around the page ended: the logo is
    // in the image cache and reported at once.
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: view(const ValueKey(2)))),
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey('emergency-logo-fuelRats')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('emergency-badge-fuelRats')),
      findsNothing,
    );
  });

  testWidgets('fits narrow and wide screens', (tester) async {
    for (final size in const [
      Size(360, 2400),
      Size(800, 1600),
      Size(1400, 1000),
    ]) {
      await show(
        tester,
        EmergencyView(
          logoFor: (_) => null,
          vitals: const EmergencyVitals(hull: 0.2),
          commander: 'Jameson',
          system: 'Sol',
          gameMode: 'Open',
        ),
        size: size,
      );
      expect(tester.takeException(), isNull, reason: '$size');
    }
  });

  test('is a section of the navigation of its own', () {
    expect(navSectionOf('emergency'), NavSection.emergency);
    expect(
      sectionSubtitle(NavSection.emergency, PlayerLocation.unknown),
      'Fuel Rats & Hull Seals',
    );
    // A single page: no bar to choose from.
    expect(
      subNavigationBar(
        currentPage: 'emergency',
        location: PlayerLocation.unknown,
        onPage: (_) {},
      ),
      isNull,
    );
  });
}

/// An image which never comes: a website which does not answer.
class _FailingImage extends ImageProvider<_FailingImage> {
  @override
  Future<_FailingImage> obtainKey(final ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    final _FailingImage key,
    final ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(Future.error(StateError('unreachable')));
}
