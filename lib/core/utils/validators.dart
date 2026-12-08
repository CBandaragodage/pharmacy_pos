import '../l10n/app_strings.dart';

/// Password strength tiers used for the Change Password meter.
enum PasswordStrength {
  empty(0),
  weak(1),
  fair(2),
  good(3),
  strong(4);

  const PasswordStrength(this.score);
  final int score;
}

/// Centralized form validation and password strength utilities.
abstract final class Validators {
  static final RegExp _emailRegex = RegExp(
    r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$',
  );

  /// Validates an email address.
  static String? email(String? value, {AppStrings? strings}) {
    final l10n = strings ?? const AppStrings(AppLanguage.en);
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return l10n.emailRequired;
    }
    if (!_emailRegex.hasMatch(trimmed)) {
      return l10n.emailInvalid;
    }
    return null;
  }

  /// Validates a password against emptiness and minimum length.
  static String? password(
    String? value, {
    int minLength = 6,
    AppStrings? strings,
  }) {
    final l10n = strings ?? const AppStrings(AppLanguage.en);
    final raw = value ?? '';
    if (raw.isEmpty) {
      return l10n.passwordRequired;
    }
    if (raw.length < minLength) {
      return l10n.passwordMinLength(minLength);
    }
    return null;
  }

  /// Validates that [value] matches [originalPassword].
  static String? confirmPassword(
    String? value,
    String originalPassword, {
    AppStrings? strings,
  }) {
    final l10n = strings ?? const AppStrings(AppLanguage.en);
    final raw = value ?? '';
    if (raw.isEmpty) {
      return l10n.confirmPasswordRequired;
    }
    if (raw != originalPassword) {
      return l10n.passwordsDoNotMatch;
    }
    return null;
  }

  /// Generic non-empty validator.
  static String? requiredField(
    String? value, {
    required String fieldName,
    AppStrings? strings,
  }) {
    final l10n = strings ?? const AppStrings(AppLanguage.en);
    if (value == null || value.trim().isEmpty) {
      return l10n.fieldRequired(fieldName);
    }
    return null;
  }

  /// Evaluates password strength across length and character diversity.
  static PasswordStrength passwordStrength(String password) {
    if (password.isEmpty) return PasswordStrength.empty;

    var points = 0;
    if (password.length >= 6) points++;
    if (password.length >= 10) points++;
    if (RegExp(r'[A-Z]').hasMatch(password) &&
        RegExp(r'[a-z]').hasMatch(password)) {
      points++;
    }
    if (RegExp(r'[0-9]').hasMatch(password) &&
        RegExp(r'[^A-Za-z0-9]').hasMatch(password)) {
      points++;
    }

    return switch (points) {
      <= 1 => PasswordStrength.weak,
      2 => PasswordStrength.fair,
      3 => PasswordStrength.good,
      _ => PasswordStrength.strong,
    };
  }
}
