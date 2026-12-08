import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_strings.dart';
import '../../features/auth/data/secure_local_storage.dart';

// Note: relative imports from lib/core/providers/ to lib/core/ and lib/features/

final appPreferencesStorageProvider = Provider<AppPreferencesStorage>((ref) {
  return AppPreferencesStorage();
});

/// Manages the active UI language (English / Sinhala) with secure persistence.
class LanguageNotifier extends Notifier<AppLanguage> {
  @override
  AppLanguage build() {
    _restore();
    return AppLanguage.en;
  }

  Future<void> _restore() async {
    final code = await ref.read(appPreferencesStorageProvider).getLanguageCode();
    if (code == AppLanguage.si.code) {
      state = AppLanguage.si;
    }
  }

  Future<void> setLanguage(AppLanguage language) async {
    state = language;
    await ref
        .read(appPreferencesStorageProvider)
        .saveLanguageCode(language.code);
  }

  Future<void> toggle() async {
    final next =
        state == AppLanguage.en ? AppLanguage.si : AppLanguage.en;
    await setLanguage(next);
  }
}

final languageProvider = NotifierProvider<LanguageNotifier, AppLanguage>(
  LanguageNotifier.new,
);

/// Reactive bilingual string helper consumed across pages and validators.
final appStringsProvider = Provider<AppStrings>((ref) {
  final language = ref.watch(languageProvider);
  return AppStrings(language);
});

/// Manages light / dark / system theme mode with secure persistence.
class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    _restore();
    return ThemeMode.light;
  }

  Future<void> _restore() async {
    final saved = await ref.read(appPreferencesStorageProvider).getThemeMode();
    if (saved == null) return;
    final parsed = switch (saved) {
      'dark' => ThemeMode.dark,
      'system' => ThemeMode.system,
      _ => ThemeMode.light,
    };
    state = parsed;
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    final value = switch (mode) {
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
      ThemeMode.light => 'light',
    };
    await ref.read(appPreferencesStorageProvider).saveThemeMode(value);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

/// Configurable inactivity timeout duration (defaults to 30 minutes).
final inactivityTimeoutProvider = StateProvider<Duration>((ref) {
  return const Duration(minutes: 30);
});
