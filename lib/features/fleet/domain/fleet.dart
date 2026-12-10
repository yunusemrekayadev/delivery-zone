import 'dart:math' as math;

enum CrossingDirection { enter, exit }

enum FleetIssue { invalid, unauthorized, unavailable, storage }

enum LocationSource { redis, postgres, demo, none }

sealed class Result<T> {
  const Result();
}

class Ok<T> extends Result<T> {
  const Ok(this.value);
  final T value;
}

class Err<T> extends Result<T> {
  const Err(this.issue);
  final FleetIssue issue;
}

class FleetException implements Exception {
  const FleetException(this.issue);
  final FleetIssue issue;
}

bool validAccessKey(String value) => RegExp(r'^[a-f0-9]{64}$').hasMatch(value);

Map<String, Object?> object(Object? value) {
  if (value is Map<String, Object?>) return value;
  throw const FormatException('Expected a JSON object.');
}

T field<T>(Map<String, Object?> json, String key) {
  if (json[key] case final T value) return value;
  throw FormatException('Invalid field: $key');
}

List<Object?> rows(Map<String, Object?> value, String key, int max) {
  final list = field<List<Object?>>(value, key);
  if (list.length > max) throw FormatException('Too many $key records.');
  return list;
}

String identifier(Map<String, Object?> json, String key) {
  final value = field<String>(json, key);
  if (!RegExp(r'^[a-z][a-z0-9-]{1,31}$').hasMatch(value)) {
    throw FormatException('Invalid identifier: $key');
  }
  return value;
}

String fleetLabel(Map<String, Object?> json) {
  final value = field<String>(json, 'label');
  if (value.isEmpty || value.length > 120) {
    throw const FormatException('Invalid label.');
  }
  return value;
}

DateTime timestamp(Map<String, Object?> json, String key) =>
    DateTime.parse(field(json, key)).toUtc();

class GeoPoint {
  const GeoPoint(this.longitude, this.latitude);
  factory GeoPoint.parse(Object? raw) {
    if (raw case [final num longitude, final num latitude]
        when longitude.isFinite &&
            latitude.isFinite &&
            longitude.abs() <= 180 &&
            latitude.abs() <= 90) {
      return GeoPoint(longitude.toDouble(), latitude.toDouble());
    }
    throw const FormatException('Invalid longitude and latitude.');
  }
  final double longitude;
  final double latitude;
  List<double> toJson() => [longitude, latitude];
}

class DeliveryZone {
  const DeliveryZone(this.id, this.label, this.rings);
  factory DeliveryZone.fromJson(Map<String, Object?> json) {
    final rings = rows(json, 'rings', 20).map((ring) {
      if (ring is! List<Object?> || ring.length < 4 || ring.length > 1000) {
        throw const FormatException('Invalid polygon.');
      }
      final coords = ring.map(GeoPoint.parse).toList();
      if (coords.first.longitude != coords.last.longitude ||
          coords.first.latitude != coords.last.latitude) {
        throw const FormatException('Open polygon ring.');
      }
      return List<GeoPoint>.unmodifiable(coords);
    }).toList();
    if (rings.isEmpty) throw const FormatException('Empty polygon.');
    return DeliveryZone(
      identifier(json, 'id'),
      fleetLabel(json),
      List.unmodifiable(rings),
    );
  }
  final String id;
  final String label;
  final List<List<GeoPoint>> rings;
  Map<String, Object> toJson() => {
    'id': id,
    'label': label,
    'rings': rings.map((r) => r.map((p) => p.toJson()).toList()).toList(),
  };
}

enum _Relation { inside, outside, boundary }

_Relation _ring(GeoPoint point, List<GeoPoint> coords) {
  var inside = false;
  final x = point.longitude;
  final y = point.latitude;
  for (var i = 1; i < coords.length; i++) {
    final start = coords[i - 1];
    final end = coords[i];
    final dx = end.longitude - start.longitude;
    final dy = end.latitude - start.latitude;
    final cross = dx * (y - start.latitude) - dy * (x - start.longitude);
    const epsilon = 1e-12;
    if (cross.abs() <= epsilon * math.max(dx.abs(), dy.abs()) &&
        x >= math.min(start.longitude, end.longitude) - epsilon &&
        x <= math.max(start.longitude, end.longitude) + epsilon &&
        y >= math.min(start.latitude, end.latitude) - epsilon &&
        y <= math.max(start.latitude, end.latitude) + epsilon) {
      return _Relation.boundary;
    }
    if ((start.latitude > y) != (end.latitude > y) &&
        x < start.longitude + dx * (y - start.latitude) / dy) {
      inside = !inside;
    }
  }
  return inside ? _Relation.inside : _Relation.outside;
}

bool covers(DeliveryZone zone, GeoPoint point) {
  final outer = _ring(point, zone.rings.first);
  if (outer != _Relation.inside) return outer == _Relation.boundary;
  for (final hole in zone.rings.skip(1)) {
    final result = _ring(point, hole);
    if (result != _Relation.outside) return result == _Relation.boundary;
  }
  return true;
}

class PositionFix {
  const PositionFix(
    this.vehicleId,
    this.sequence,
    this.at,
    this.point,
    this.zoneIds,
  );
  factory PositionFix.fromJson(Map<String, Object?> json) {
    final sequence = field<int>(json, 'sequence');
    if (sequence < 1 || sequence > 2147483647) {
      throw const FormatException('Invalid fix sequence.');
    }
    final zones = rows(json, 'zones', 100);
    if (zones.any((value) => value is! String)) {
      throw const FormatException('Invalid membership list.');
    }
    return PositionFix(
      identifier(json, 'vehicleId'),
      sequence,
      timestamp(json, 'observedAt'),
      GeoPoint.parse([json['longitude'], json['latitude']]),
      List.unmodifiable(zones.cast<String>()),
    );
  }
  final String vehicleId;
  final int sequence;
  final DateTime at;
  final GeoPoint point;
  final List<String> zoneIds;
  Map<String, Object> toJson() => {
    'vehicleId': vehicleId,
    'sequence': sequence,
    'observedAt': at.toIso8601String(),
    'longitude': point.longitude,
    'latitude': point.latitude,
    'zones': zoneIds,
  };
}

class VehicleStatus {
  const VehicleStatus(this.id, this.label, this.fix, this.trail, this.source);
  factory VehicleStatus.fromJson(Map<String, Object?> json) {
    final id = identifier(json, 'id');
    final raw = json['fix'];
    final fix = raw == null ? null : PositionFix.fromJson(object(raw));
    if (fix != null && fix.vehicleId != id) {
      throw const FormatException('Position belongs to another vehicle.');
    }
    return VehicleStatus(
      id,
      fleetLabel(json),
      fix,
      List.unmodifiable(rows(json, 'trail', 16).map(GeoPoint.parse)),
      LocationSource.values.byName(field(json, 'source')),
    );
  }
  final String id;
  final String label;
  final PositionFix? fix;
  final List<GeoPoint> trail;
  final LocationSource source;
  Map<String, Object?> toJson() => {
    'id': id,
    'label': label,
    'fix': fix?.toJson(),
    'trail': trail.map((p) => p.toJson()).toList(),
    'source': source.name,
  };
}

class Crossing {
  const Crossing(
    this.id,
    this.vehicleId,
    this.zoneId,
    this.direction,
    this.at,
    this.sequence,
  );
  factory Crossing.fromJson(Map<String, Object?> json) => Crossing(
    field(json, 'id'),
    identifier(json, 'vehicleId'),
    identifier(json, 'zoneId'),
    CrossingDirection.values.byName(field(json, 'direction')),
    timestamp(json, 'observedAt'),
    field(json, 'sequence'),
  );
  final String id;
  final String vehicleId;
  final String zoneId;
  final CrossingDirection direction;
  final DateTime at;
  final int sequence;
  Map<String, Object> toJson() => {
    'id': id,
    'vehicleId': vehicleId,
    'zoneId': zoneId,
    'direction': direction.name,
    'observedAt': at.toIso8601String(),
    'sequence': sequence,
  };
}

List<Crossing> detectTransitions(PositionFix? earlier, PositionFix current) {
  if (earlier == null) return const [];
  return [
    for (final zone in earlier.zoneIds)
      if (!current.zoneIds.contains(zone))
        Crossing(
          '${current.vehicleId}:${current.sequence}:$zone',
          current.vehicleId,
          zone,
          CrossingDirection.exit,
          current.at,
          current.sequence,
        ),
    for (final zone in current.zoneIds)
      if (!earlier.zoneIds.contains(zone))
        Crossing(
          '${current.vehicleId}:${current.sequence}:$zone',
          current.vehicleId,
          zone,
          CrossingDirection.enter,
          current.at,
          current.sequence,
        ),
  ];
}

class FleetSnapshot {
  const FleetSnapshot(this.zones, this.vehicles, this.events, this.fetchedAt);
  factory FleetSnapshot.fromJson(Map<String, Object?> json) => FleetSnapshot(
    List.unmodifiable(
      rows(
        json,
        'zones',
        100,
      ).map((item) => DeliveryZone.fromJson(object(item))),
    ),
    List.unmodifiable(
      rows(
        json,
        'vehicles',
        100,
      ).map((item) => VehicleStatus.fromJson(object(item))),
    ),
    List.unmodifiable(
      rows(json, 'events', 100).map((item) => Crossing.fromJson(object(item))),
    ),
    timestamp(json, 'fetchedAt'),
  );
  final List<DeliveryZone> zones;
  final List<VehicleStatus> vehicles;
  final List<Crossing> events;
  final DateTime fetchedAt;
  VehicleStatus? vehicle(String id) =>
      vehicles.where((row) => row.id == id).firstOrNull;
  DeliveryZone? zone(String id) =>
      zones.where((row) => row.id == id).firstOrNull;
  Map<String, Object> toJson() => {
    'zones': zones.map((item) => item.toJson()).toList(),
    'vehicles': vehicles.map((item) => item.toJson()).toList(),
    'events': events.map((item) => item.toJson()).toList(),
    'fetchedAt': fetchedAt.toIso8601String(),
  };
}

abstract interface class FleetGateway {
  bool get demo;
  Future<Result<void>> connect(String key);
  Future<Result<FleetSnapshot>> overview(String? key);
}

abstract interface class FleetCache {
  Future<FleetSnapshot?> load();
  Future<void> save(FleetSnapshot snapshot);
  Future<String?> readKey();
  Future<void> saveKey(String? key);
}
