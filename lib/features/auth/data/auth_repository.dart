import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/l10n/app_strings.dart';
import '../domain/app_user.dart';

/// Machine-readable error categories mapped from Supabase / network exceptions.
enum AuthErrorCode {
  invalidCredentials,
  accountDisabled,
  noInternet,
  emailNotConfirmed,
  tooManyRequests,
  weakPassword,
  samePassword,
  wrongCurrentPassword,
  profileMissing,
  sessionExpired,
  serverError,
}

/// Domain exception for authentication and authorization errors.
class AuthFailure implements Exception {
  const AuthFailure(this.code, {this.detail});

  final AuthErrorCode code;

  /// Optional non-sensitive diagnostic detail (never passwords or tokens).
  final String? detail;

  String localizedMessage(AppStrings strings) => switch (code) {
        AuthErrorCode.invalidCredentials => strings.errInvalidCredentials,
        AuthErrorCode.accountDisabled => strings.errAccountDisabled,
        AuthErrorCode.noInternet => strings.errNoInternet,
        AuthErrorCode.emailNotConfirmed => strings.errEmailNotConfirmed,
        AuthErrorCode.tooManyRequests => strings.errTooManyRequests,
        AuthErrorCode.weakPassword => strings.passwordMinLength(6),
        AuthErrorCode.samePassword => strings.newPasswordMustDiffer,
        AuthErrorCode.wrongCurrentPassword => strings.errWrongCurrentPassword,
        AuthErrorCode.profileMissing => strings.errProfileMissing,
        AuthErrorCode.sessionExpired => strings.errSessionExpired,
        AuthErrorCode.serverError => strings.errServerError,
      };

  @override
  String toString() => 'AuthFailure(code: ${code.name})';
}

/// Contract for authentication operations, enabling easy mocking in unit tests.
abstract interface class AuthRepository {
  Stream<AuthState> get authStateChanges;

  Future<AppUser> signIn({
    required String email,
    required String password,
  });

  Future<void> signOut({String reason = 'MANUAL'});

  Future<AppUser?> getCurrentUser();

  Future<AppUser?> fetchProfile({String? userId});

  Future<void> resetPassword(String email);

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  });
}

/// Supabase-backed implementation of [AuthRepository].
class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client);

  final SupabaseClient _client;

  @override
  Stream<AuthState> get authStateChanges => _client.auth.onAuthStateChange;

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );

      final authUser = response.user;
      if (authUser == null) {
        throw const AuthFailure(AuthErrorCode.invalidCredentials);
      }

      final profile = await fetchProfile(userId: authUser.id);
      if (profile == null) {
        await _safeSignOut();
        throw const AuthFailure(AuthErrorCode.profileMissing);
      }

      // Enforce active status immediately after fetching public.users profile.
      if (!profile.isActive) {
        await _safeSignOut();
        throw const AuthFailure(AuthErrorCode.accountDisabled);
      }

      final now = DateTime.now().toUtc();
      await _client
          .from('users')
          .update({'last_login_at': now.toIso8601String()})
          .eq('id', profile.id);

      await _writeActivityLog(
        userId: profile.id,
        action: 'LOGIN',
        tableName: 'users',
        recordId: profile.id,
        details: {
          'email': profile.email,
          'role': profile.role.dbValue,
        },
      );

      return profile.copyWith(lastLoginAt: now);
    } on AuthFailure {
      rethrow;
    } catch (error) {
      throw _mapException(error);
    }
  }

  @override
  Future<void> signOut({String reason = 'MANUAL'}) async {
    final userId = _client.auth.currentUser?.id;
    try {
      if (userId != null) {
        await _writeActivityLog(
          userId: userId,
          action: 'LOGOUT',
          tableName: 'users',
          recordId: userId,
          details: {'reason': reason},
        );
      }
    } catch (error) {
      // Do not block sign-out if logging fails (e.g. offline or expired token).
      debugPrint('Activity log on signOut skipped: $error');
    }

    try {
      await _client.auth.signOut();
    } catch (error) {
      throw _mapException(error);
    }
  }

  @override
  Future<AppUser?> getCurrentUser() async {
    final session = _client.auth.currentSession;
    final authUser = _client.auth.currentUser;
    if (session == null || authUser == null) {
      return null;
    }

    try {
      final profile = await fetchProfile(userId: authUser.id);
      if (profile == null) {
        await _safeSignOut();
        return null;
      }

      if (!profile.isActive) {
        await _safeSignOut();
        throw const AuthFailure(AuthErrorCode.accountDisabled);
      }

      return profile;
    } on AuthFailure {
      rethrow;
    } catch (error) {
      throw _mapException(error);
    }
  }

  @override
  Future<AppUser?> fetchProfile({String? userId}) async {
    final targetId = userId ?? _client.auth.currentUser?.id;
    if (targetId == null) return null;

    try {
      final data = await _client
          .from('users')
          .select()
          .eq('id', targetId)
          .maybeSingle();

      if (data == null) return null;
      return AppUser.fromJson(data);
    } catch (error) {
      throw _mapException(error);
    }
  }

  @override
  Future<void> resetPassword(String email) async {
    try {
      await _client.auth.resetPasswordForEmail(email.trim());
    } catch (error) {
      throw _mapException(error);
    }
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final currentUser = _client.auth.currentUser;
    final email = currentUser?.email;
    if (currentUser == null || email == null) {
      throw const AuthFailure(AuthErrorCode.sessionExpired);
    }

    try {
      // Re-verify the user's current password before permitting password change.
      try {
        await _client.auth.signInWithPassword(
          email: email,
          password: currentPassword,
        );
      } on AuthException catch (e) {
        final code = (e.code ?? '').toLowerCase();
        final msg = e.message.toLowerCase();
        if (code == 'invalid_credentials' ||
            msg.contains('invalid login credentials')) {
          throw const AuthFailure(AuthErrorCode.wrongCurrentPassword);
        }
        rethrow;
      }

      await _client.auth.updateUser(
        UserAttributes(password: newPassword),
      );

      await _writeActivityLog(
        userId: currentUser.id,
        action: 'PASSWORD_CHANGED',
        tableName: 'users',
        recordId: currentUser.id,
      );
    } on AuthFailure {
      rethrow;
    } catch (error) {
      throw _mapException(error);
    }
  }

  Future<void> _writeActivityLog({
    required String userId,
    required String action,
    String? tableName,
    String? recordId,
    Map<String, dynamic> details = const {},
  }) async {
    await _client.from('activity_logs').insert({
      'user_id': userId,
      'action': action,
      'table_name': tableName,
      'record_id': recordId,
      'details': details,
    });
  }

  Future<void> _safeSignOut() async {
    try {
      await _client.auth.signOut();
    } catch (_) {
      // Ignore cleanup errors during forced sign-out.
    }
  }

  AuthFailure _mapException(Object error) {
    if (error is AuthFailure) return error;

    if (error is SocketException ||
        error is TimeoutException ||
        error is AuthRetryableFetchException ||
        error.runtimeType.toString().contains('ClientException')) {
      return const AuthFailure(AuthErrorCode.noInternet);
    }

    if (error is AuthException) {
      if (kDebugMode) {
        debugPrint(
          'Supabase AuthException '
          '(status: ${error.statusCode}, code: ${error.code}): '
          '${error.message}',
        );
      }

      final code = (error.code ?? '').toLowerCase();
      final msg = error.message.toLowerCase();

      if (code == 'invalid_credentials' ||
          msg.contains('invalid login credentials')) {
        return const AuthFailure(AuthErrorCode.invalidCredentials);
      }
      if (code == 'user_banned' || msg.contains('banned')) {
        return const AuthFailure(AuthErrorCode.accountDisabled);
      }
      if (code == 'email_not_confirmed' ||
          msg.contains('email not confirmed')) {
        return const AuthFailure(AuthErrorCode.emailNotConfirmed);
      }
      if (code == 'over_request_rate_limit' ||
          code == 'too_many_requests' ||
          error.statusCode == '429') {
        return const AuthFailure(AuthErrorCode.tooManyRequests);
      }
      if (code == 'weak_password') {
        return const AuthFailure(AuthErrorCode.weakPassword);
      }
      if (code == 'same_password') {
        return const AuthFailure(AuthErrorCode.samePassword);
      }
      if (msg.contains('socketexception') ||
          msg.contains('failed host lookup') ||
          msg.contains('network')) {
        return const AuthFailure(AuthErrorCode.noInternet);
      }
      return AuthFailure(AuthErrorCode.serverError, detail: error.code);
    }

    if (error is PostgrestException) {
      if (kDebugMode) {
        debugPrint(
          'Supabase PostgrestException '
          '(code: ${error.code}): ${error.message}',
        );
      }

      final msg = error.message.toLowerCase();
      if (msg.contains('socket') || msg.contains('network')) {
        return const AuthFailure(AuthErrorCode.noInternet);
      }
      return AuthFailure(AuthErrorCode.serverError, detail: error.code);
    }

    return const AuthFailure(AuthErrorCode.serverError);
  }
}
