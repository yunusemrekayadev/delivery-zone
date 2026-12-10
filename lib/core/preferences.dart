import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Preferences {
  const Preferences(
    this.storage, {
    this.theme = ThemeMode.system,
    this.language = 'en',
  });
  final SharedPreferencesAsync? storage;
  final ThemeMode theme;
  final String language;

  static Future<Preferences> load() async {
    final storage = SharedPreferencesAsync();
    try {
      final theme = await storage.getString('theme');
      final language = await storage.getString('language');
      return Preferences(
        storage,
        theme:
            ThemeMode.values
                .where((entry) => entry.name == theme)
                .firstOrNull ??
            ThemeMode.system,
        language: language == 'tr' ? 'tr' : 'en',
      );
    } on Exception {
      return Preferences(storage);
    }
  }
}

final initialPreferences = Provider<Preferences>(
  (_) => const Preferences(null),
);
final preferencesProvider =
    NotifierProvider<PreferencesController, Preferences>(
      PreferencesController.new,
    );

class PreferencesController extends Notifier<Preferences> {
  @override
  Preferences build() => ref.watch(initialPreferences);

  Future<bool> theme(ThemeMode theme) async {
    try {
      await state.storage?.setString('theme', theme.name);
      if (ref.mounted) {
        state = Preferences(
          state.storage,
          theme: theme,
          language: state.language,
        );
      }
      return true;
    } on Exception {
      return false;
    }
  }

  Future<bool> language(String language) async {
    if (language != 'en' && language != 'tr') return false;
    try {
      await state.storage?.setString('language', language);
      if (ref.mounted) {
        state = Preferences(
          state.storage,
          theme: state.theme,
          language: language,
        );
      }
      return true;
    } on Exception {
      return false;
    }
  }
}
