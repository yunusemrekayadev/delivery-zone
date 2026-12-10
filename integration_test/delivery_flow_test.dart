import 'dart:convert';

import 'package:delivery_zone/core/runtime.dart';
import 'package:delivery_zone/features/fleet/domain/fleet.dart';
import 'package:delivery_zone/features/fleet/presentation/app.dart';
import 'package:delivery_zone/features/fleet/presentation/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const live = String.fromEnvironment('ZONE_BACKEND') == 'postgis';
  const read = String.fromEnvironment('ZONE_TEST_READ');
  const write = String.fromEnvironment('ZONE_TEST_WRITE');
  const origin = String.fromEnvironment('ZONE_API_URL');
  Finder id(String key) => find.byKey(ValueKey(key));

  Future<void> wait(WidgetTester tester, Finder finder) async {
    for (var attempt = 0; attempt < 150; attempt++) {
      if (finder.evaluate().isNotEmpty) return;
      final banner = find.byType(SnackBar).evaluate().firstOrNull?.widget;
      if (banner case SnackBar(content: Text(data: final String message))) {
        fail('App message: $message');
      }
      await tester.pump(const Duration(milliseconds: 125));
    }
    expect(finder, findsWidgets);
  }

  Future<void> tap(
    WidgetTester tester,
    Finder finder, {
    bool scroll = false,
  }) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(milliseconds: 280));
    final visible = finder.hitTestable();
    if (scroll) {
      final scrollable = find.byType(Scrollable).first;
      for (
        var attempt = 0;
        attempt < 10 && visible.evaluate().isEmpty;
        attempt++
      ) {
        await tester.drag(scrollable, const Offset(0, -110));
        await tester.pump(const Duration(milliseconds: 160));
      }
    }
    await wait(tester, visible);
    await tester.tap(visible.first);
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets(
    'shows enter and exit events and reopens their encrypted map snapshot',
    (tester) async {
      final namespace = DateTime.now().microsecondsSinceEpoch.toString();
      final peer = http.Client();
      addTearDown(peer.close);
      var sequence = 0;
      Future<void> show() async {
        final runtime = await FleetRuntime.open(namespace: namespace);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              fleetRuntimeProvider.overrideWith((ref) {
                if (runtime.close case final close?) ref.onDispose(close);
                return runtime;
              }),
            ],
            child: const DeliveryApp(),
          ),
        );
        await wait(tester, id('nav-/'));
      }

      Future<List<Object?>> report(double longitude, double latitude) async {
        final response = await peer.post(
          Uri.parse(origin).resolve('v1/fixes'),
          headers: {
            'authorization': 'Bearer $write',
            'content-type': 'application/json',
          },
          body: jsonEncode({
            'vehicleId': 'van-07',
            'sequence': ++sequence,
            'longitude': longitude,
            'latitude': latitude,
            'observedAt': DateTime.now().toUtc().toIso8601String(),
          }),
        );
        expect(response.statusCode, 200, reason: response.body);
        return field<List<Object?>>(
          object(jsonDecode(response.body)),
          'events',
        );
      }

      await show();
      if (live) {
        expect(read, hasLength(64));
        expect(write, hasLength(64));
        final response = await peer.get(
          Uri.parse(origin).resolve('v1/overview'),
          headers: {'authorization': 'Bearer $read'},
        );
        expect(response.statusCode, 200);
        final initial = FleetSnapshot.fromJson(
          object(jsonDecode(response.body)),
        );
        sequence = initial.vehicle('van-07')?.fix?.sequence ?? 0;
        await report(28.954, 41.001);
        await tap(tester, id('nav-/settings'));
        await tester.enterText(id('read-key'), read);
        await tap(tester, id('connect'), scroll: true);
        await wait(tester, id('disconnect'));
        await tap(tester, id('nav-/'));
        await wait(tester, find.text('Schematic map'));
      } else {
        await wait(tester, id('advance'));
      }

      String? entered;
      String? exited;
      if (live) {
        final edge = await report(28.958, 41.004);
        entered = field<String>(object(edge.single), 'id');
        final outside = await report(28.954, 41.001);
        exited = field<String>(object(outside.single), 'id');
        await tap(tester, id('refresh'));
      } else {
        for (var step = 0; step < 4; step++) {
          await tap(tester, id('advance'));
        }
      }

      await tap(tester, id('nav-/events'));
      final inbound = live
          ? id('event-enter-harbor-yard-$entered')
          : find.text('Entered · Harbor Yard');
      final outbound = live
          ? id('event-exit-harbor-yard-$exited')
          : find.text('Exited · Harbor Yard');
      await wait(tester, inbound);
      await wait(tester, outbound);
      await tap(tester, id('events-exit'));
      expect(inbound, findsNothing);

      if (live) {
        await tap(tester, id('nav-/settings'));
        await tap(tester, id('disconnect'), scroll: true);
        await wait(tester, id('read-key'));
        await tap(tester, id('nav-/'));
        await wait(tester, find.text('Cached view'));
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 350));
      await show();
      await wait(tester, find.text('Schematic map'));
      if (live) await wait(tester, find.text('Cached view'));
      await tap(tester, id('nav-/events'));
      await wait(tester, inbound);
      await wait(tester, outbound);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 350));
    },
    timeout: const Timeout(Duration(minutes: 4)),
  );
}
