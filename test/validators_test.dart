import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/core/l10n/app_strings.dart';
import 'package:pharmacy_pos/core/utils/validators.dart';

void main() {
  group('Validators', () {
    const en = AppStrings(AppLanguage.en);
    const si = AppStrings(AppLanguage.si);

    test('email rejects empty and malformed addresses and accepts valid ones', () {
      expect(Validators.email('', strings: en), en.emailRequired);
      expect(Validators.email('   ', strings: en), en.emailRequired);
      expect(Validators.email('not-an-email', strings: en), en.emailInvalid);
      expect(Validators.email('user@domain', strings: en), en.emailInvalid);
      expect(Validators.email('cashier@pharmacy.lk', strings: en), isNull);
    });

    test('password enforces minimum length and Sinhala localization', () {
      expect(Validators.password('', strings: si), si.passwordRequired);
      expect(
        Validators.password('12345', minLength: 6, strings: si),
        si.passwordMinLength(6),
      );
      expect(Validators.password('secret12', minLength: 6, strings: si), isNull);
    });

    test('confirmPassword checks equality against original password', () {
      expect(
        Validators.confirmPassword('', 'abc123', strings: en),
        en.confirmPasswordRequired,
      );
      expect(
        Validators.confirmPassword('abc124', 'abc123', strings: en),
        en.passwordsDoNotMatch,
      );
      expect(
        Validators.confirmPassword('abc123', 'abc123', strings: en),
        isNull,
      );
    });

    test('passwordStrength classifies weak, fair, good, and strong', () {
      expect(Validators.passwordStrength(''), PasswordStrength.empty);
      expect(Validators.passwordStrength('abc123'), PasswordStrength.weak);
      expect(Validators.passwordStrength('abcdefghij'), PasswordStrength.fair);
      expect(Validators.passwordStrength('Abcdefghij'), PasswordStrength.good);
      expect(
        Validators.passwordStrength('Pharma@2026!'),
        PasswordStrength.strong,
      );
    });
  });
}
