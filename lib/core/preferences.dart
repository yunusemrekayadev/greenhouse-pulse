import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Appearance {
  const Appearance(this.theme, this.language);
  final ThemeMode theme;
  final String language;
}

final preferencesStoreProvider = Provider(
  (ref) => SharedPreferencesAsync().setString,
);
final initialAppearanceProvider = Provider(
  (ref) => const Appearance(ThemeMode.system, 'en'),
);
final appearanceProvider = NotifierProvider<AppearanceController, Appearance>(
  AppearanceController.new,
);

Future<Appearance> loadAppearance(SharedPreferencesAsync store) async {
  try {
    final name = await store.getString('theme');
    final language = await store.getString('language');
    return Appearance(
      ThemeMode.values.where((value) => value.name == name).firstOrNull ??
          ThemeMode.system,
      language == 'tr' ? 'tr' : 'en',
    );
  } on Exception {
    return const Appearance(ThemeMode.system, 'en');
  }
}

class AppearanceController extends Notifier<Appearance> {
  @override
  Appearance build() => ref.watch(initialAppearanceProvider);

  Future<bool> setTheme(ThemeMode theme) async {
    try {
      await ref.read(preferencesStoreProvider)('theme', theme.name);
      if (ref.mounted) state = Appearance(theme, state.language);
      return true;
    } on Exception {
      return false;
    }
  }

  Future<bool> setLanguage(String language) async {
    try {
      await ref.read(preferencesStoreProvider)('language', language);
      if (ref.mounted) state = Appearance(state.theme, language);
      return true;
    } on Exception {
      return false;
    }
  }
}
