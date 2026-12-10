import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:delivery_zone/core/runtime.dart';
import 'package:delivery_zone/features/fleet/data/device_cache.dart';
import 'package:delivery_zone/features/fleet/data/gateways.dart';
import 'package:delivery_zone/features/fleet/domain/fleet.dart';
import 'package:delivery_zone/features/fleet/presentation/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/fake_cache.dart';

void main() {
  final fixture = object(
    jsonDecode(File('assets/demo_fleet.json').readAsStringSync()),
  );
  final time = DateTime.utc(2026, 12, 11, 10);
  final key = 'a' * 64;

  test('includes polygon edges and hole boundaries in coverage', () {
    const zone = DeliveryZone('test-zone', 'Test', [
      [
        GeoPoint(0, 0),
        GeoPoint(4, 0),
        GeoPoint(4, 4),
        GeoPoint(0, 4),
        GeoPoint(0, 0),
      ],
      [
        GeoPoint(1, 1),
        GeoPoint(3, 1),
        GeoPoint(3, 3),
        GeoPoint(1, 3),
        GeoPoint(1, 1),
      ],
    ]);
    expect(covers(zone, const GeoPoint(0, 2)), isTrue);
    expect(covers(zone, const GeoPoint(1, 2)), isTrue);
    expect(covers(zone, const GeoPoint(2, 2)), isFalse);
    expect(covers(zone, const GeoPoint(0.4, 0.4)), isTrue);
    expect(covers(zone, const GeoPoint(-0.01, 2)), isFalse);
    expect(() => GeoPoint.parse([181, 20]), throwsFormatException);
  });

  test('replay changes only when sampled coverage changes', () async {
    final gateway = DemoFleetGateway(fixture, clock: () => time);
    final initial = (await gateway.overview(null) as Ok<FleetSnapshot>).value;
    expect(initial.vehicle('van-07')?.fix?.zoneIds, isEmpty);
    final edge = (gateway.advance() as Ok<FleetSnapshot>).value;
    expect(edge.events.single.direction, CrossingDirection.enter);
    expect(edge.events.single.zoneId, 'harbor-yard');
    final inside = (gateway.advance() as Ok<FleetSnapshot>).value;
    expect(inside.events, hasLength(1));
    final overlap = (gateway.advance() as Ok<FleetSnapshot>).value;
    expect(overlap.vehicle('van-07')?.fix?.zoneIds, [
      'harbor-yard',
      'north-dock',
    ]);
    final north = (gateway.advance() as Ok<FleetSnapshot>).value;
    expect(north.events.first.direction, CrossingDirection.exit);
    expect(north.events.first.zoneId, 'harbor-yard');
    expect(
      FleetSnapshot.fromJson(north.toJson()).vehicle('van-07')!.trail,
      hasLength(5),
    );
  });

  test(
    'retains the last snapshot while the demo connection is offline',
    () async {
      final gateway = DemoFleetGateway(fixture, clock: () => time);
      final cache = MemoryFleetCache();
      final container = ProviderContainer(
        overrides: [
          fleetRuntimeProvider.overrideWithValue(
            FleetRuntime(
              gateway,
              cache,
              restore: gateway.restore,
              replay: gateway.advance,
              setOnline: (online) => gateway.online = online,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      final controller = container.read(fleetProvider.notifier);
      await controller.start();
      await controller.replay();
      expect(cache.value?.events.single.zoneId, 'harbor-yard');
      await controller.demoOnline(false);
      expect(container.read(fleetProvider).cacheOnly, isTrue);
      expect(container.read(fleetProvider).online, isFalse);
      await controller.replay();
      expect(cache.value?.vehicle('van-07')?.fix?.sequence, 2);
      await controller.demoOnline(true);
      expect(container.read(fleetProvider).cacheOnly, isFalse);
      expect(container.read(fleetProvider).snapshot!.events, hasLength(1));
    },
  );

  test(
    'encrypts cached positions and binds them to the configured workspace',
    () async {
      final cipher = FleetCipher(SecretKey(List.filled(32, 29)));
      const source = '{"vehicleId":"van-07","longitude":28.958}';
      final first = await cipher.seal(source, 'scope');
      expect(first, isNot(await cipher.seal(source, 'scope')));
      expect(
        utf8.decode(first, allowMalformed: true),
        isNot(contains('van-07')),
      );
      expect(await cipher.open(first, 'scope'), source);
      await expectLater(
        cipher.open(first, 'other'),
        throwsA(isA<SecretBoxAuthenticationError>()),
      );
    },
  );

  test('decodes typed gateway data with an origin-scoped bearer', () async {
    final demo = DemoFleetGateway(fixture);
    final snapshot = (await demo.overview(null) as Ok<FleetSnapshot>).value;
    final paths = <String>[];
    final client = MockClient((request) async {
      expect(request.url.host, 'fleet.example');
      expect(request.followRedirects, isFalse);
      expect(request.headers['authorization'], 'Bearer $key');
      paths.add(request.url.path);
      final payload = request.url.path.endsWith('/session')
          ? {'ok': true}
          : snapshot.toJson();
      return http.Response(jsonEncode(payload), 200);
    });
    final origin = Uri.parse('https://fleet.example/');
    final gateway = HttpFleetGateway(origin, client);
    expect(await gateway.connect(key), isA<Ok<void>>());
    expect(
      (await gateway.overview(key) as Ok<FleetSnapshot>).value.zones,
      hasLength(2),
    );
    expect(paths, ['/v1/session', '/v1/overview']);
    expect(
      (await gateway.overview(null) as Err<FleetSnapshot>).issue,
      FleetIssue.unauthorized,
    );
    final invalid = HttpFleetGateway(
      origin,
      MockClient((_) async => http.Response('{}', 200)),
    );
    expect(
      (await invalid.overview(key) as Err<FleetSnapshot>).issue,
      FleetIssue.invalid,
    );
    expect(
      allowedOrigin(Uri.parse('http://10.0.2.2:18793'), debug: true),
      isTrue,
    );
    expect(
      allowedOrigin(Uri.parse('http://10.0.2.2:18793'), debug: false),
      isFalse,
    );
  });
}
