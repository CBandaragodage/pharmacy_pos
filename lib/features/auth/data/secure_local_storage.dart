import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Encrypted Supabase session storage backed by `flutter_secure_storage`.
///
/// Ensures refresh tokens and session payloads are stored in Android Encrypted
/// SharedPreferences / iOS Keychain / Windows Credential Manager rather than
/// plain SharedPreferences.
class SecureLocalStorage extends LocalStorage {
  SecureLocalStorage({
    FlutterSecureStorage? storage,
    this.sessionKey = supabasePersistSessionKey,
  }) : _storage = storage ?? defaultSecureStorage;

  static const FlutterSecureStorage defaultSecureStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
  );

  final FlutterSecureStorage _storage;
  final String sessionKey;

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async {
    final value = await _storage.read(key: sessionKey);
    return value != null && value.isNotEmpty;
  }

  @override
  Future<String?> accessToken() async {
    return _storage.read(key: sessionKey);
  }

  @override
  Future<void> removePersistedSession() async {
    await _storage.delete(key: sessionKey);
  }

  @override
  Future<void> persistSession(String persistSessionString) async {
    await _storage.write(key: sessionKey, value: persistSessionString);
  }
}

/// Secure storage wrapper for non-token app preferences (remembered email,
/// language, and theme mode). Never stores passwords.
class AppPreferencesStorage {
  AppPreferencesStorage({FlutterSecureStorage? storage})
      : _storage = storage ?? SecureLocalStorage.defaultSecureStorage;

  static const _rememberMeKey = 'pref_remember_me';
  static const _rememberedEmailKey = 'pref_remembered_email';
  static const _languageKey = 'pref_language';
  static const _themeModeKey = 'pref_theme_mode';

  final FlutterSecureStorage _storage;

  Future<bool> getRememberMe() async {
    final raw = await _storage.read(key: _rememberMeKey);
    return raw == 'true';
  }

  Future<String?> getRememberedEmail() async {
    final remember = await getRememberMe();
    if (!remember) return null;
    return _storage.read(key: _rememberedEmailKey);
  }

  Future<void> saveRememberMe({
    required bool rememberMe,
    required String email,
  }) async {
    await _storage.write(key: _rememberMeKey, value: rememberMe.toString());
    if (rememberMe && email.trim().isNotEmpty) {
      await _storage.write(
        key: _rememberedEmailKey,
        value: email.trim(),
      );
    } else {
      await _storage.delete(key: _rememberedEmailKey);
    }
  }

  Future<String?> getLanguageCode() => _storage.read(key: _languageKey);

  Future<void> saveLanguageCode(String code) =>
      _storage.write(key: _languageKey, value: code);

  Future<String?> getThemeMode() => _storage.read(key: _themeModeKey);

  Future<void> saveThemeMode(String mode) =>
      _storage.write(key: _themeModeKey, value: mode);
}
