import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/core/l10n/app_strings.dart';
import 'package:pharmacy_pos/core/providers/app_settings_provider.dart';
import 'package:pharmacy_pos/features/auth/data/auth_repository.dart';
import 'package:pharmacy_pos/features/auth/data/secure_local_storage.dart';
import 'package:pharmacy_pos/features/auth/domain/app_user.dart';
import 'package:pharmacy_pos/features/auth/presentation/login_page.dart';
import 'package:pharmacy_pos/features/auth/domain/user_role.dart';
import 'package:pharmacy_pos/features/auth/providers/auth_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

class _FakeAuthRepository implements AuthRepository {
  final _controller = StreamController<sb.AuthState>.broadcast();

  AppUser? sessionUser;
  AuthFailure? nextSignInFailure;
  int signOutCalls = 0;
  String? lastSignOutReason;

  @override
  Stream<sb.AuthState> get authStateChanges => _controller.stream;

  @override
  Future<AppUser?> getCurrentUser() async {
    final user = sessionUser;
    if (user != null && !user.isActive) {
      await signOut(reason: 'ACCOUNT_DISABLED');
      throw const AuthFailure(AuthErrorCode.accountDisabled);
    }
    return user;
  }

  @override
  Future<AppUser?> fetchProfile({String? userId}) async => sessionUser;

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    if (nextSignInFailure != null) {
      if (nextSignInFailure!.code == AuthErrorCode.accountDisabled) {
        await signOut(reason: 'ACCOUNT_DISABLED');
      }
      throw nextSignInFailure!;
    }
    final user = sessionUser!;
    if (!user.isActive) {
      await signOut(reason: 'ACCOUNT_DISABLED');
      throw const AuthFailure(AuthErrorCode.accountDisabled);
    }
    return user;
  }

  @override
  Future<void> signOut({String reason = 'MANUAL'}) async {
    signOutCalls++;
    lastSignOutReason = reason;
    sessionUser = null;
  }

  @override
  Future<void> resetPassword(String email) async {}

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {}

  void dispose() {
    _controller.close();
  }
}

class _InMemoryPreferencesStorage extends AppPreferencesStorage {
  final Map<String, String> _store = {};

  @override
  Future<bool> getRememberMe() async => _store['remember_me'] == 'true';

  @override
  Future<String?> getRememberedEmail() async =>
      (await getRememberMe()) ? _store['remembered_email'] : null;

  @override
  Future<void> saveRememberMe({
    required bool rememberMe,
    required String email,
  }) async {
    _store['remember_me'] = rememberMe.toString();
    if (rememberMe) {
      _store['remembered_email'] = email.trim();
    } else {
      _store.remove('remembered_email');
    }
  }

  @override
  Future<String?> getLanguageCode() async => _store['lang'];

  @override
  Future<void> saveLanguageCode(String code) async => _store['lang'] = code;

  @override
  Future<String?> getThemeMode() async => _store['theme'];

  @override
  Future<void> saveThemeMode(String mode) async => _store['theme'] = mode;
}

void main() {
  final sampleCashier = AppUser(
    id: 'uid-cashier',
    fullName: 'Nimal Perera',
    email: 'nimal@pharmacy.lk',
    role: UserRole.cashier,
    isActive: true,
    createdAt: DateTime.utc(2026, 1, 1),
  );

  ProviderContainer createContainer({
    required _FakeAuthRepository repo,
    required _InMemoryPreferencesStorage prefs,
  }) {
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(repo),
        appPreferencesStorageProvider.overrideWithValue(prefs),
      ],
    );
    addTearDown(() {
      container.dispose();
      repo.dispose();
    });
    return container;
  }

  group('AuthNotifier state transitions', () {
    test('starts unauthenticated when no persisted session exists', () async {
      final repo = _FakeAuthRepository()..sessionUser = null;
      final container = createContainer(
        repo: repo,
        prefs: _InMemoryPreferencesStorage(),
      );

      final initial = await container.read(authProvider.future);
      expect(initial, isA<AuthUnauthenticated>());
      expect(container.read(currentUserProvider), isNull);
    });

    test('restores authenticated user when persisted session exists', () async {
      final repo = _FakeAuthRepository()..sessionUser = sampleCashier;
      final container = createContainer(
        repo: repo,
        prefs: _InMemoryPreferencesStorage(),
      );

      final restored = await container.read(authProvider.future);
      expect(restored, AuthAuthenticated(sampleCashier));
      expect(container.read(currentUserProvider), sampleCashier);
    });

    test('signs out an inactive restored session', () async {
      final repo = _FakeAuthRepository()
        ..sessionUser = sampleCashier.copyWith(isActive: false);
      final container = createContainer(
        repo: repo,
        prefs: _InMemoryPreferencesStorage(),
      );

      await expectLater(
        container.read(authProvider.future),
        throwsA(
          isA<AuthFailure>().having(
            (failure) => failure.code,
            'code',
            AuthErrorCode.accountDisabled,
          ),
        ),
      );

      expect(repo.sessionUser, isNull);
      expect(repo.signOutCalls, 1);
      expect(container.read(currentUserProvider), isNull);
    });

    test('blocks sign-in when the account is inactive and signs out', () async {
      final repo = _FakeAuthRepository()
        ..nextSignInFailure = const AuthFailure(AuthErrorCode.accountDisabled);
      final container = createContainer(
        repo: repo,
        prefs: _InMemoryPreferencesStorage(),
      );
      await container.read(authProvider.future);

      final accepted = await container
          .read(authProvider.notifier)
          .signIn(
            email: sampleCashier.email,
            password: 'password123',
            rememberMe: false,
          );

      expect(accepted, isFalse);
      expect(repo.signOutCalls, 1);
      expect(repo.lastSignOutReason, 'ACCOUNT_DISABLED');
      expect(container.read(currentUserProvider), isNull);
      expect(
        container.read(authProvider).error,
        isA<AuthFailure>().having(
          (failure) => failure.code,
          'code',
          AuthErrorCode.accountDisabled,
        ),
      );
    });

    test('forces out a session disabled while signed in', () async {
      final repo = _FakeAuthRepository()..sessionUser = sampleCashier;
      final container = createContainer(
        repo: repo,
        prefs: _InMemoryPreferencesStorage(),
      );
      await container.read(authProvider.future);

      repo.sessionUser = sampleCashier.copyWith(isActive: false);
      await container.read(authProvider.notifier).refreshSessionStatus();

      expect(repo.sessionUser, isNull);
      expect(repo.signOutCalls, greaterThan(0));
      expect(repo.lastSignOutReason, 'ACCOUNT_DISABLED');
      expect(container.read(currentUserProvider), isNull);
      expect(
        container.read(authProvider).error,
        isA<AuthFailure>().having(
          (failure) => failure.code,
          'code',
          AuthErrorCode.accountDisabled,
        ),
      );
    });

    testWidgets('login shows the disabled-account message', (tester) async {
      final repo = _FakeAuthRepository()
        ..nextSignInFailure = const AuthFailure(AuthErrorCode.accountDisabled);
      final prefs = _InMemoryPreferencesStorage();
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(repo.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(repo),
            appPreferencesStorageProvider.overrideWithValue(prefs),
            appStringsProvider.overrideWithValue(
              const AppStrings(AppLanguage.en),
            ),
          ],
          child: const MaterialApp(home: LoginPage()),
        ),
      );
      await tester.pumpAndSettle();

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.first, sampleCashier.email);
      await tester.enterText(fields.last, 'password123');
      await tester.tap(find.text('Login'));
      await tester.pumpAndSettle();

      expect(
        find.text(const AppStrings(AppLanguage.en).errAccountDisabled),
        findsOneWidget,
      );
      expect(repo.signOutCalls, 1);
    });

    test(
      'signIn transitions loading -> authenticated and signOut -> unauthenticated',
      () async {
      final repo = _FakeAuthRepository();
      final prefs = _InMemoryPreferencesStorage();
      final container = createContainer(repo: repo, prefs: prefs);

      await container.read(authProvider.future);
      final observed = <AsyncValue<AuthSessionState>>[];
      container.listen(
        authProvider,
        (_, next) => observed.add(next),
        fireImmediately: false,
      );

      repo.sessionUser = sampleCashier;
      final ok = await container.read(authProvider.notifier).signIn(
            email: sampleCashier.email,
            password: 'password123',
            rememberMe: true,
          );

      expect(ok, isTrue);
      expect(observed.first.isLoading, isTrue);
      expect(observed.last.valueOrNull, AuthAuthenticated(sampleCashier));
      expect(await prefs.getRememberedEmail(), sampleCashier.email);

      await container.read(authProvider.notifier).signOut();
      expect(
        container.read(authProvider).valueOrNull,
        isA<AuthUnauthenticated>(),
      );
    });

    test('signIn failure sets AuthFailure error and locks after 5 attempts', () async {
      final repo = _FakeAuthRepository()
        ..nextSignInFailure = const AuthFailure(AuthErrorCode.invalidCredentials);
      final container = createContainer(
        repo: repo,
        prefs: _InMemoryPreferencesStorage(),
      );

      await container.read(authProvider.future);

      for (var i = 0; i < 5; i++) {
        final ok = await container.read(authProvider.notifier).signIn(
              email: 'bad@pharmacy.lk',
              password: 'wrongpassword',
              rememberMe: false,
            );
        expect(ok, isFalse);
      }

      final state = container.read(authProvider);
      expect(state.hasError, isTrue);
      expect(
        state.error,
        isA<AuthFailure>().having(
          (f) => f.code,
          'code',
          AuthErrorCode.invalidCredentials,
        ),
      );

      final lockout = container.read(loginLockoutProvider);
      expect(lockout.isLocked, isTrue);
      expect(lockout.remainingSeconds, LoginLockoutState.lockoutDurationSeconds);
    });
  });
}
