import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../../core/providers/app_settings_provider.dart';
import '../data/auth_repository.dart';
import '../domain/app_user.dart';
import '../domain/user_role.dart';

/// Provides the active [AuthRepository] implementation.
/// Override this provider in unit/widget tests to inject a fake repository.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return SupabaseAuthRepository(sb.Supabase.instance.client);
});

/// Represents the resolved session state of the application.
sealed class AuthSessionState {
  const AuthSessionState();
}

final class AuthUnauthenticated extends AuthSessionState {
  const AuthUnauthenticated();
}

final class AuthAuthenticated extends AuthSessionState {
  const AuthAuthenticated(this.user);

  final AppUser user;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AuthAuthenticated && user == other.user;

  @override
  int get hashCode => user.hashCode;
}

/// Manages authentication lifecycle: session restore, sign-in, sign-out,
/// password reset, and password updates.
class AuthNotifier extends AsyncNotifier<AuthSessionState> {
  StreamSubscription<sb.AuthState>? _authSub;
  Timer? _activeSessionTimer;
  bool _activeSessionCheckRunning = false;
  int _sessionGeneration = 0;

  static const _activeSessionCheckInterval = Duration(seconds: 30);

  @override
  Future<AuthSessionState> build() async {
    final repo = ref.watch(authRepositoryProvider);

    _stopActiveSessionChecks();
    _authSub?.cancel();
    _authSub = repo.authStateChanges.listen((event) {
      if (event.event == sb.AuthChangeEvent.signedOut) {
        if (_activeSessionCheckRunning) return;
        _stopActiveSessionChecks();
        // Only reset if we are currently authenticated (avoid overwriting an
        // explicit AuthFailure like accountDisabled during sign-in).
        final current = state.valueOrNull;
        if (current is AuthAuthenticated) {
          state = const AsyncValue.data(AuthUnauthenticated());
        }
      }
    });
    ref.onDispose(() {
      _authSub?.cancel();
      _stopActiveSessionChecks();
    });

    final user = await repo.getCurrentUser();
    if (user == null) {
      return const AuthUnauthenticated();
    }
    _startActiveSessionChecks();
    return AuthAuthenticated(user);
  }

  /// Signs in with [email] and [password], enforcing `is_active == true`.
  Future<bool> signIn({
    required String email,
    required String password,
    required bool rememberMe,
  }) async {
    final repo = ref.read(authRepositoryProvider);
    final prefs = ref.read(appPreferencesStorageProvider);

    _stopActiveSessionChecks();
    state = const AsyncValue.loading();
    try {
      final user = await repo.signIn(email: email, password: password);
      await prefs.saveRememberMe(rememberMe: rememberMe, email: email);
      ref.read(loginLockoutProvider.notifier).reset();
      state = AsyncValue.data(AuthAuthenticated(user));
      _startActiveSessionChecks();
      return true;
    } on AuthFailure catch (failure, st) {
      ref.read(loginLockoutProvider.notifier).recordFailure();
      state = AsyncValue.error(failure, st);
      return false;
    } catch (error, st) {
      if (kDebugMode) {
        debugPrint('Unexpected sign-in error: $error\n$st');
      }
      ref.read(loginLockoutProvider.notifier).recordFailure();
      state = AsyncValue.error(
        const AuthFailure(AuthErrorCode.serverError),
        st,
      );
      return false;
    }
  }

  /// Signs out the current user and logs the event.
  Future<void> signOut({String reason = 'MANUAL'}) async {
    final repo = ref.read(authRepositoryProvider);
    _stopActiveSessionChecks();
    state = const AsyncValue.loading();
    try {
      await repo.signOut(reason: reason);
    } finally {
      state = const AsyncValue.data(AuthUnauthenticated());
    }
  }

  /// Triggers Supabase password reset email.
  Future<void> resetPassword(String email) async {
    final repo = ref.read(authRepositoryProvider);
    await repo.resetPassword(email);
  }

  /// Verifies [currentPassword] and updates to [newPassword].
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final repo = ref.read(authRepositoryProvider);
    await repo.changePassword(
      currentPassword: currentPassword,
      newPassword: newPassword,
    );
  }

  /// Clears a displayed auth error back to [AuthUnauthenticated].
  void clearError() {
    if (state.hasError) {
      state = const AsyncValue.data(AuthUnauthenticated());
    }
  }

  /// Revalidates the profile behind an established Supabase session.
  ///
  /// Also exposed so the app can recheck on resume and tests can exercise
  /// mid-session deactivation without waiting for the periodic check.
  Future<void> refreshSessionStatus() =>
      _checkActiveSession(_sessionGeneration);

  void _startActiveSessionChecks() {
    _stopActiveSessionChecks();
    final generation = _sessionGeneration;
    _activeSessionTimer = Timer.periodic(
      _activeSessionCheckInterval,
      (_) => unawaited(_checkActiveSession(generation)),
    );
  }

  void _stopActiveSessionChecks() {
    _sessionGeneration++;
    _activeSessionTimer?.cancel();
    _activeSessionTimer = null;
  }

  Future<void> _checkActiveSession(int generation) async {
    if (_activeSessionCheckRunning) return;
    final current = state.valueOrNull;
    if (current is! AuthAuthenticated) return;

    _activeSessionCheckRunning = true;
    try {
      final repo = ref.read(authRepositoryProvider);
      final user = await repo.getCurrentUser();
      if (generation != _sessionGeneration) return;

      if (user == null) {
        _stopActiveSessionChecks();
        state = const AsyncValue.data(AuthUnauthenticated());
      } else if (!user.isActive) {
        await _endDisabledSession(repo, generation, StackTrace.current);
      } else if (user != current.user) {
        state = AsyncValue.data(AuthAuthenticated(user));
      }
    } on AuthFailure catch (failure, stackTrace) {
      if (generation != _sessionGeneration) return;
      if (failure.code == AuthErrorCode.accountDisabled) {
        await _endDisabledSession(
          ref.read(authRepositoryProvider),
          generation,
          stackTrace,
        );
      } else if (kDebugMode) {
        debugPrint('Active session check failed: $failure');
      }
    } catch (error, stackTrace) {
      if (kDebugMode) {
        debugPrint('Active session check failed: $error\n$stackTrace');
      }
    } finally {
      _activeSessionCheckRunning = false;
    }
  }

  Future<void> _endDisabledSession(
    AuthRepository repo,
    int generation,
    StackTrace stackTrace,
  ) async {
    try {
      await repo.signOut(reason: 'ACCOUNT_DISABLED');
    } catch (error, signOutStackTrace) {
      if (kDebugMode) {
        debugPrint(
          'Sign-out after account deactivation failed: '
          '$error\n$signOutStackTrace',
        );
      }
    }

    if (generation != _sessionGeneration) return;
    _stopActiveSessionChecks();
    state = AsyncValue.error(
      const AuthFailure(AuthErrorCode.accountDisabled),
      stackTrace,
    );
  }
}

final authProvider = AsyncNotifierProvider<AuthNotifier, AuthSessionState>(
  AuthNotifier.new,
);

/// Convenience provider for the currently authenticated [AppUser], or `null`.
final currentUserProvider = Provider<AppUser?>((ref) {
  final authState = ref.watch(authProvider);
  if (authState.isLoading || authState.hasError) return null;
  final value = authState.valueOrNull;
  if (value is AuthAuthenticated) {
    return value.user;
  }
  return null;
});

/// Permission helper provider: `ref.watch(canProvider(Permission.voidSale))`.
final canProvider = Provider.family<bool, Permission>((ref, permission) {
  final user = ref.watch(currentUserProvider);
  if (user == null) return false;
  return user.can(permission);
});

/// Brute-force protection state for the login screen:
/// locks login for 30 seconds after 5 consecutive failed attempts.
class LoginLockoutState {
  const LoginLockoutState({
    this.failedAttempts = 0,
    this.remainingSeconds = 0,
  });

  static const int maxAttempts = 5;
  static const int lockoutDurationSeconds = 30;

  final int failedAttempts;
  final int remainingSeconds;

  bool get isLocked => remainingSeconds > 0;
}

class LoginLockoutNotifier extends Notifier<LoginLockoutState> {
  Timer? _timer;

  @override
  LoginLockoutState build() {
    ref.onDispose(() => _timer?.cancel());
    return const LoginLockoutState();
  }

  void recordFailure() {
    if (state.isLocked) return;
    final nextAttempts = state.failedAttempts + 1;
    if (nextAttempts >= LoginLockoutState.maxAttempts) {
      _startLockout();
    } else {
      state = LoginLockoutState(failedAttempts: nextAttempts);
    }
  }

  void _startLockout() {
    _timer?.cancel();
    var remaining = LoginLockoutState.lockoutDurationSeconds;
    state = LoginLockoutState(
      failedAttempts: LoginLockoutState.maxAttempts,
      remainingSeconds: remaining,
    );

    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      remaining--;
      if (remaining <= 0) {
        timer.cancel();
        state = const LoginLockoutState();
      } else {
        state = LoginLockoutState(
          failedAttempts: LoginLockoutState.maxAttempts,
          remainingSeconds: remaining,
        );
      }
    });
  }

  void reset() {
    _timer?.cancel();
    state = const LoginLockoutState();
  }
}

final loginLockoutProvider =
    NotifierProvider<LoginLockoutNotifier, LoginLockoutState>(
  LoginLockoutNotifier.new,
);
