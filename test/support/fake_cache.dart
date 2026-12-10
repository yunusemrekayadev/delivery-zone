import 'package:delivery_zone/features/fleet/domain/fleet.dart';

class MemoryFleetCache implements FleetCache {
  FleetSnapshot? value;
  String? key;

  @override
  Future<FleetSnapshot?> load() async => value;

  @override
  Future<void> save(FleetSnapshot snapshot) async {
    value = snapshot;
  }

  @override
  Future<String?> readKey() async => key;

  @override
  Future<void> saveKey(String? key) async {
    this.key = key;
  }
}
