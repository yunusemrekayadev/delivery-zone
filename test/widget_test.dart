import 'dart:convert';
import 'dart:io';

import 'package:delivery_zone/core/preferences.dart';
import 'package:delivery_zone/core/runtime.dart';
import 'package:delivery_zone/features/fleet/data/gateways.dart';
import 'package:delivery_zone/features/fleet/domain/fleet.dart';
import 'package:delivery_zone/features/fleet/presentation/app.dart';
import 'package:delivery_zone/features/fleet/presentation/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_cache.dart';

void main() {
  final fixture = object(
    jsonDecode(File('assets/demo_fleet.json').readAsStringSync()),
  );
  Finder id(String name) => find.byKey(ValueKey(name));

  Future<void> boot(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(500, 820);
    addTearDown(tester.view.reset);
    final gateway = DemoFleetGateway(fixture);
    final runtime = FleetRuntime(
      gateway,
      MemoryFleetCache(),
      replay: gateway.advance,
      setOnline: (online) => gateway.online = online,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [fleetRuntimeProvider.overrideWithValue(runtime)],
        child: const DeliveryApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    expect(target.hitTestable(), findsOneWidget);
    await tester.tap(target.hitTestable());
    await tester.pumpAndSettle();
  }

  testWidgets('shows the route and filters recorded crossings', (tester) async {
    await boot(tester);
    expect(find.text('Schematic map'), findsOneWidget);
    for (var step = 0; step < 4; step++) {
      await tap(tester, id('advance'));
    }
    await tap(tester, id('nav-/events'));
    expect(find.text('Entered · Harbor Yard'), findsOneWidget);
    expect(find.text('Exited · Harbor Yard'), findsOneWidget);
    await tap(tester, id('events-exit'));
    expect(find.text('Entered · Harbor Yard'), findsNothing);
    expect(find.text('Exited · Harbor Yard'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('switches appearance and language and labels cached data', (
    tester,
  ) async {
    await boot(tester);
    await tap(tester, id('nav-/settings'));
    await tap(tester, id('simulate-offline'));
    await tap(tester, id('theme'));
    await tap(tester, find.text('Dark').last);
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );
    await tap(tester, id('language'));
    await tap(tester, find.text('Türkçe').last);
    expect(find.text('Teslimat Bölgesi'), findsOneWidget);
    await tap(tester, id('theme'));
    await tap(tester, find.text('Açık').last);
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.light,
    );
    await tap(tester, id('nav-/'));
    expect(find.text('Önbellekteki görünüm'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('localizes startup errors', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          initialPreferences.overrideWithValue(
            const Preferences(null, language: 'tr'),
          ),
        ],
        child: const DeliveryApp(ready: false),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Teslimat Bölgesi başlatılamadı. Sunucuyu ve cihaz depolamasını kontrol edin.',
      ),
      findsOneWidget,
    );
  });
}
