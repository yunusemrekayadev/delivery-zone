import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../domain/fleet.dart';

bool allowedOrigin(Uri url, {required bool debug}) =>
    url.userInfo.isEmpty &&
    url.host.isNotEmpty &&
    !url.hasQuery &&
    !url.hasFragment &&
    (url.path.isEmpty || url.path == '/') &&
    (url.scheme == 'https' ||
        debug &&
            url.scheme == 'http' &&
            const {'localhost', '127.0.0.1', '10.0.2.2'}.contains(url.host));

class HttpFleetGateway implements FleetGateway {
  const HttpFleetGateway(this.origin, this.client);
  final Uri origin;
  final http.Client client;
  @override
  bool get demo => false;

  Future<Map<String, Object?>> _get(String? key, String path) async {
    if (key == null) throw const FleetException(FleetIssue.unauthorized);
    final request = http.Request('GET', origin.resolve(path))
      ..followRedirects = false
      ..headers['authorization'] = 'Bearer $key';
    final response = await client.send(request);
    if (response.statusCode != 200) {
      await response.stream.listen((_) {}).cancel();
      throw FleetException(
        response.statusCode == 401 || response.statusCode == 403
            ? FleetIssue.unauthorized
            : FleetIssue.unavailable,
      );
    }
    final bytes = <int>[];
    await for (final chunk in response.stream) {
      if (bytes.length + chunk.length > 7000000) {
        throw const FleetException(FleetIssue.invalid);
      }
      bytes.addAll(chunk);
    }
    return object(jsonDecode(utf8.decode(bytes)));
  }

  Future<Result<T>> _read<T>(Future<T> Function() action) async {
    try {
      return Ok(await action().timeout(const Duration(seconds: 8)));
    } on FleetException catch (error) {
      return Err(error.issue);
    } on FormatException {
      return const Err(FleetIssue.invalid);
    } on ArgumentError {
      return const Err(FleetIssue.invalid);
    } on Exception {
      return const Err(FleetIssue.unavailable);
    }
  }

  @override
  Future<Result<void>> connect(String key) => _read(() async {
    final reply = await _get(key, 'v1/session');
    if (reply['ok'] != true) throw const FormatException('Invalid session.');
  });

  @override
  Future<Result<FleetSnapshot>> overview(String? key) =>
      _read(() async => FleetSnapshot.fromJson(await _get(key, 'v1/overview')));
}

class DemoFleetGateway implements FleetGateway {
  DemoFleetGateway(this.fixture, {DateTime Function()? clock})
    : clock = clock ?? DateTime.now;
  final Map<String, Object?> fixture;
  final DateTime Function() clock;
  late final _route = rows(fixture, 'route', 100).map(GeoPoint.parse).toList();
  late final _zones = rows(
    fixture,
    'zones',
    100,
  ).map((value) => DeliveryZone.fromJson(object(value))).toList();
  late final _vehicles = rows(fixture, 'vehicles', 100).map(object).toList();
  FleetSnapshot? _snapshot;

  bool online = true;
  @override
  bool get demo => true;

  void restore(FleetSnapshot? saved) {
    _snapshot = saved;
  }

  PositionFix _fix(String id, GeoPoint point, int sequence, DateTime time) =>
      PositionFix(
        id,
        sequence,
        time,
        point,
        _zones
            .where((zone) => covers(zone, point))
            .map((zone) => zone.id)
            .toList(),
      );

  FleetSnapshot _initial() {
    final time = clock().toUtc();
    final fleet = [
      for (final (index, entry) in _vehicles.indexed)
        _vehicle(
          entry,
          index == 0 ? _route.first : GeoPoint.parse(fixture['parked']),
          time,
        ),
    ];
    return FleetSnapshot(_zones, fleet, const [], time);
  }

  VehicleStatus _vehicle(
    Map<String, Object?> entry,
    GeoPoint point,
    DateTime time,
  ) {
    final id = identifier(entry, 'id');
    return VehicleStatus(id, fleetLabel(entry), _fix(id, point, 1, time), [
      point,
    ], LocationSource.demo);
  }

  Result<FleetSnapshot> advance() {
    if (!online) return const Err(FleetIssue.unavailable);
    final snapshot = _snapshot ?? _initial();
    final time = clock().toUtc();
    final primary = snapshot.vehicles.first;
    final previous = primary.fix;
    final sequence = (previous?.sequence ?? 0) + 1;
    final point = _route[(sequence - 1) % _route.length];
    final next = _fix(primary.id, point, sequence, time);
    final trail = [...primary.trail, point];
    final fleet = [
      VehicleStatus(
        primary.id,
        primary.label,
        next,
        trail.skip(trail.length > 16 ? trail.length - 16 : 0).toList(),
        LocationSource.demo,
      ),
      ...snapshot.vehicles.skip(1),
    ];
    final recent = [
      ...detectTransitions(previous, next).reversed,
      ...snapshot.events,
    ].take(100).toList();
    return Ok(_snapshot = FleetSnapshot(_zones, fleet, recent, time));
  }

  @override
  Future<Result<void>> connect(String key) async => const Ok(null);

  @override
  Future<Result<FleetSnapshot>> overview(String? key) async {
    if (!online) return const Err(FleetIssue.unavailable);
    final saved = _snapshot ??= _initial();
    return Ok(
      FleetSnapshot(saved.zones, saved.vehicles, saved.events, clock().toUtc()),
    );
  }
}
