import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../domain/fleet.dart';

class FleetCipher {
  const FleetCipher(this.key);
  final SecretKey key;
  static final _aes = AesGcm.with256bits();

  static Future<FleetCipher> device(
    FlutterSecureStorage storage,
    String scope,
  ) async {
    final current = await storage.read(key: '$scope.vault');
    if (current != null) return FleetCipher(SecretKey(base64Decode(current)));
    final key = await _aes.newSecretKey();
    await storage.write(
      key: '$scope.vault',
      value: base64Encode(await key.extractBytes()),
    );
    return FleetCipher(key);
  }

  Future<List<int>> seal(String value, String scope) async =>
      (await _aes.encrypt(
        utf8.encode(value),
        secretKey: key,
        aad: utf8.encode('fleet-v1:$scope'),
      )).concatenation();

  Future<String> open(List<int> bytes, String scope) async => utf8.decode(
    await _aes.decrypt(
      SecretBox.fromConcatenation(bytes, nonceLength: 12, macLength: 16),
      secretKey: key,
      aad: utf8.encode('fleet-v1:$scope'),
    ),
  );
}

class FileFleetCache implements FleetCache {
  const FileFleetCache(this.file, this.cipher, this.vault, this.scope);
  final File file;
  final FleetCipher cipher;
  final FlutterSecureStorage vault;
  final String scope;

  @override
  Future<FleetSnapshot?> load() async {
    if (!await file.exists()) return null;
    if (await file.length() > 8000000) {
      throw const FormatException('Invalid cache length.');
    }
    return FleetSnapshot.fromJson(
      object(jsonDecode(await cipher.open(await file.readAsBytes(), scope))),
    );
  }

  @override
  Future<void> save(FleetSnapshot snapshot) async {
    final temporary = File('${file.path}.tmp');
    final value = jsonEncode(snapshot.toJson());
    await temporary.writeAsBytes(await cipher.seal(value, scope), flush: true);
    await temporary.rename(file.path);
  }

  @override
  Future<String?> readKey() => vault.read(key: '$scope.access');

  @override
  Future<void> saveKey(String? key) =>
      vault.write(key: '$scope.access', value: key);
}
