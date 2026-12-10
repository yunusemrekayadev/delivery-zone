import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../features/fleet/data/device_cache.dart';
import '../features/fleet/data/gateways.dart';
import '../features/fleet/domain/fleet.dart';

class FleetRuntime {
  const FleetRuntime(
    this.gateway,
    this.cache, {
    this.restore,
    this.replay,
    this.setOnline,
    this.close,
  });
  final FleetGateway gateway;
  final FleetCache cache;
  final void Function(FleetSnapshot?)? restore;
  final Result<FleetSnapshot> Function()? replay;
  final void Function(bool)? setOnline;
  final void Function()? close;

  static Future<FleetRuntime> open({String? namespace}) async {
    const mode = String.fromEnvironment('ZONE_BACKEND', defaultValue: 'demo');
    const endpoint = String.fromEnvironment('ZONE_API_URL');
    if (mode != 'demo' && mode != 'postgis') {
      throw const FormatException('Invalid backend mode.');
    }
    final url = mode == 'demo' ? null : Uri.parse(endpoint);
    if (url != null && !allowedOrigin(url, debug: kDebugMode)) {
      throw const FormatException('Invalid API origin.');
    }
    final digest = await Sha256().hash(
      utf8.encode('${url?.origin ?? 'demo'}:${namespace ?? ''}'),
    );
    final scope =
        'zone_${digest.bytes.take(14).map((octet) => octet.toRadixString(16).padLeft(2, '0')).join()}';
    const vault = FlutterSecureStorage();
    final directory = await getApplicationSupportDirectory();
    final file = File.fromUri(directory.uri.resolve('$scope.cache'));
    final cache = FileFleetCache(
      file,
      await FleetCipher.device(vault, scope),
      vault,
      scope,
    );
    if (url == null) {
      final fixture = object(
        jsonDecode(await rootBundle.loadString('assets/demo_fleet.json')),
      );
      final demo = DemoFleetGateway(fixture);
      return FleetRuntime(
        demo,
        cache,
        restore: demo.restore,
        replay: demo.advance,
        setOnline: (online) => demo.online = online,
      );
    }
    final client = http.Client();
    return FleetRuntime(
      HttpFleetGateway(url, client),
      cache,
      close: client.close,
    );
  }
}
