import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/preferences.dart';
import 'core/runtime.dart';
import 'features/fleet/presentation/app.dart';
import 'features/fleet/presentation/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await Preferences.load();
  FleetRuntime? runtime;
  try {
    runtime = await FleetRuntime.open();
  } on Exception {
    runtime = null;
  } on ArgumentError {
    runtime = null;
  }
  final active = runtime;
  runApp(
    ProviderScope(
      overrides: [
        initialPreferences.overrideWithValue(preferences),
        if (active != null)
          fleetRuntimeProvider.overrideWith((ref) {
            if (active.close case final close?) ref.onDispose(close);
            return active;
          }),
      ],
      child: DeliveryApp(ready: active != null),
    ),
  );
}
