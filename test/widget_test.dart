import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/core/providers/app_settings_provider.dart';
import 'package:pharmacy_pos/core/theme/app_theme.dart';
import 'package:pharmacy_pos/features/auth/data/auth_repository.dart';
import 'package:pharmacy_pos/features/auth/data/secure_local_storage.dart';
import 'package:pharmacy_pos/features/auth/domain/app_user.dart';
import 'package:pharmacy_pos/features/auth/presentation/login_page.dart';
import 'package:pharmacy_pos/features/auth/providers/auth_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

class _StubAuthRepository implements AuthRepository {
  @override
  Stream<sb.AuthState> get authStateChanges => const Stream.empty();

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {}

  @override
  Future<AppUser?> fetchProfile({String? userId}) async => null;

  @override
  Future<AppUser?> getCurrentUser() async => null;

  @override
  Future<void> resetPassword(String email) async {}

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) =>
      throw const AuthFailure(AuthErrorCode.invalidCredentials);

  @override
  Future<void> signOut({String reason = 'MANUAL'}) async {}
}

class _StubPreferencesStorage extends AppPreferencesStorage {
  @override
  Future<bool> getRememberMe() async => false;

  @override
  Future<String?> getRememberedEmail() async => null;

  @override
  Future<String?> getLanguageCode() async => 'en';

  @override
  Future<String?> getThemeMode() async => 'light';

  @override
  Future<void> saveLanguageCode(String code) async {}
}

void main() {
  testWidgets('LoginPage renders welcome header, fields, and language toggle',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(_StubAuthRepository()),
          appPreferencesStorageProvider
              .overrideWithValue(_StubPreferencesStorage()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(useGoogleFonts: false),
          home: const LoginPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Login'), findsOneWidget);
    expect(find.text('Forgot password?'), findsOneWidget);

    // Toggle EN -> Sinhala
    await tester.tap(find.text('EN / සිං'));
    await tester.pumpAndSettle();

    expect(find.text('නැවත සාදරයෙන් පිළිගනිමු'), findsOneWidget);
    expect(find.text('පිවිසෙන්න'), findsOneWidget);
  });
}
