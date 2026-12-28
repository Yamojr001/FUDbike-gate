import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fud_core/fud_core.dart';
import 'app/gate_app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  const envName = String.fromEnvironment('FUD_ENV', defaultValue: 'prod');
  final env = switch (envName) {
    'prod' => FudEnvironment.prod,
    'staging' => FudEnvironment.staging,
    _ => FudEnvironment.dev,
  };
  final config = AppConfig.forEnvironment(env, baseAppName: 'FUD Gate Security');

  runApp(
    ProviderScope(
      overrides: [appConfigProvider.overrideWithValue(config)],
      child: FudGateApp(config: config),
    ),
  );
}
