import 'package:flutter/material.dart';

/// Supported application languages.
enum AppLanguage {
  en('en', 'EN', 'English'),
  si('si', 'සිං', 'සිංහල');

  const AppLanguage(this.code, this.shortLabel, this.displayName);

  final String code;
  final String shortLabel;
  final String displayName;

  Locale get locale => Locale(code);
}

/// Centralized bilingual (English & Sinhala) string catalog.
///
/// Using a lightweight immutable class keeps localization strongly typed,
/// works synchronously in Riverpod/GoRouter, and needs no codegen step.
class AppStrings {
  const AppStrings(this.language);

  final AppLanguage language;

  bool get isSinhala => language == AppLanguage.si;

  String _pick(String en, String si) => isSinhala ? si : en;

  // App identity
  String get appName => _pick('PharmaCare POS', 'ෆාමාකෙයාර් POS');
  String get appSubtitle => _pick(
        'Pharmacy POS & Inventory Management',
        'ෆාමසි POS සහ තොග කළමනාකරණ පද්ධතිය',
      );
  String get brandingTagline => _pick(
        'Fast dispensing, accurate batch control, and role-safe pharmacy operations.',
        'වේගවත් ඖෂධ නිකුත් කිරීම, නිවැරදි තොග පාලනය සහ ආරක්ෂිත කාර්යභාර පරිපාලනය.',
      );

  // Login screen
  String get welcomeBack => _pick('Welcome back', 'නැවත සාදරයෙන් පිළිගනිමු');
  String get loginSubtitle => _pick(
        'Sign in with your staff account to continue',
        'ඉදිරියට යාමට ඔබගේ කාර්ය මණ්ඩල ගිණුමෙන් පිවිසෙන්න',
      );
  String get emailLabel => _pick('Email address', 'විද්‍යුත් තැපැල් ලිපිනය');
  String get emailHint => _pick('staff@pharmacy.lk', 'staff@pharmacy.lk');
  String get passwordLabel => _pick('Password', 'මුරපදය');
  String get passwordHint => _pick('Enter your password', 'ඔබගේ මුරපදය ඇතුළත් කරන්න');
  String get rememberMe => _pick('Remember me', 'මාව මතක තබා ගන්න');
  String get forgotPassword => _pick('Forgot password?', 'මුරපදය අමතකද?');
  String get loginButton => _pick('Login', 'පිවිසෙන්න');
  String get signingIn => _pick('Signing in...', 'පිවිසෙමින් පවතී...');
  String get adminManagedNotice => _pick(
        'Staff accounts are provisioned by your Pharmacy Administrator.',
        'කාර්ය මණ්ඩල ගිණුම් නිර්මාණය කරනු ලබන්නේ පරිපාලක විසිනි.',
      );
  String lockoutMessage(int seconds) => _pick(
        'Too many failed attempts. Please wait ${seconds}s before trying again.',
        'අසාර්ථක උත්සාහයන් වැඩියි. නැවත උත්සාහ කිරීමට තත්පර $seconds ක් රැඳී සිටින්න.',
      );

  // Validators
  String get emailRequired => _pick(
        'Email address is required.',
        'විද්‍යුත් තැපැල් ලිපිනය අවශ්‍ය වේ.',
      );
  String get emailInvalid => _pick(
        'Enter a valid email address.',
        'වලංගු විද්‍යුත් තැපැල් ලිපිනයක් ඇතුළත් කරන්න.',
      );
  String get passwordRequired => _pick(
        'Password is required.',
        'මුරපදය අවශ්‍ය වේ.',
      );
  String passwordMinLength(int min) => _pick(
        'Password must be at least $min characters.',
        'මුරපදය අවම වශයෙන් අක්ෂර $min ක් විය යුතුය.',
      );
  String get confirmPasswordRequired => _pick(
        'Please confirm your new password.',
        'කරුණාකර නව මුරපදය තහවුරු කරන්න.',
      );
  String get passwordsDoNotMatch => _pick(
        'Passwords do not match.',
        'මුරපද නොගැලපේ.',
      );
  String get newPasswordMustDiffer => _pick(
        'New password must be different from current password.',
        'නව මුරපදය වත්මන් මුරපදයට වඩා වෙනස් විය යුතුය.',
      );
  String fieldRequired(String name) => _pick(
        '$name is required.',
        '$name අවශ්‍ය වේ.',
      );

  // Auth Errors (Bilingual friendly messages)
  String get errInvalidCredentials => _pick(
        'Invalid email or password. (වැරදි විද්‍යුත් තැපෑලක් හෝ මුරපදයකි)',
        'වැරදි විද්‍යුත් තැපැල් ලිපිනයක් හෝ මුරපදයකි. (Invalid email or password)',
      );
  String get errAccountDisabled => _pick(
        'Your account is disabled. Contact the administrator. (ඔබගේ ගිණුම අක්‍රිය කර ඇත)',
        'ඔබගේ ගිණුම අක්‍රිය කර ඇත. පරිපාලක අමතන්න. (Your account is disabled)',
      );
  String get errNoInternet => _pick(
        'No internet connection. Check your network and try again. (අන්තර්ජාල සම්බන්ධතාවය නොමැත)',
        'අන්තර්ජාල සම්බන්ධතාවය නොමැත. ජාලය පරීක්ෂා කර නැවත උත්සාහ කරන්න.',
      );
  String get errServerError => _pick(
        'Server error occurred. Please try again shortly. (සේවාදායක දෝෂයකි)',
        'සේවාදායක දෝෂයක් ඇති විය. මද වේලාවකින් නැවත උත්සාහ කරන්න.',
      );
  String get errEmailNotConfirmed => _pick(
        'Your email is not confirmed yet. Contact the administrator.',
        'ඔබගේ විද්‍යුත් තැපෑල තවමත් තහවුරු කර නොමැත. පරිපාලක අමතන්න.',
      );
  String get errTooManyRequests => _pick(
        'Too many requests. Please wait a moment and try again.',
        'ඉල්ලීම් ප්‍රමාණය වැඩියි. මදක් රැඳී සිට නැවත උත්සාහ කරන්න.',
      );
  String get errSessionExpired => _pick(
        'Your session has expired. Please sign in again.',
        'ඔබගේ සැසිය කල් ඉකුත් වී ඇත. කරුණාකර නැවත පිවිසෙන්න.',
      );
  String get errWrongCurrentPassword => _pick(
        'Current password is incorrect.',
        'වත්මන් මුරපදය වැරදිය.',
      );
  String get errProfileMissing => _pick(
        'Staff profile not found. Contact the administrator.',
        'කාර්ය මණ්ඩල පැතිකඩ හමු නොවීය. පරිපාලක අමතන්න.',
      );

  // Forgot Password
  String get resetPasswordTitle => _pick('Reset Password', 'මුරපදය යළි සකසන්න');
  String get resetPasswordSubtitle => _pick(
        'Enter your staff email address and we will send you a password reset link.',
        'ඔබගේ විද්‍යුත් තැපැල් ලිපිනය ඇතුළත් කරන්න. මුරපදය යළි සැකසීමේ සබැඳිය එවනු ලැබේ.',
      );
  String get sendResetLink => _pick('Send Reset Link', 'යළි සැකසීමේ සබැඳිය යවන්න');
  String get resetEmailSentTitle => _pick('Reset Email Sent', 'විද්‍යුත් තැපෑල යවන ලදී');
  String resetEmailSentBody(String email) => _pick(
        'If an account exists for $email, a password reset link has been sent. Please check your inbox.',
        '$email සඳහා ගිණුමක් ඇත්නම්, මුරපදය යළි සැකසීමේ සබැඳිය යවා ඇත. ඔබගේ එන ලිපි පරීක්ෂා කරන්න.',
      );
  String get backToLogin => _pick('Back to Login', 'පිවිසුම වෙත ආපසු');

  // Change Password
  String get changePasswordTitle => _pick('Change Password', 'මුරපදය වෙනස් කරන්න');
  String get currentPasswordLabel => _pick('Current Password', 'වත්මන් මුරපදය');
  String get newPasswordLabel => _pick('New Password', 'නව මුරපදය');
  String get confirmNewPasswordLabel => _pick('Confirm New Password', 'නව මුරපදය තහවුරු කරන්න');
  String get updatePassword => _pick('Update Password', 'මුරපදය යාවත්කාලීන කරන්න');
  String get passwordUpdatedSuccess => _pick(
        'Password updated successfully.',
        'මුරපදය සාර්ථකව යාවත්කාලීන කරන ලදී.',
      );
  String get strengthLabel => _pick('Password strength', 'මුරපද ශක්තිය');
  String get strengthWeak => _pick('Weak', 'දුර්වලයි');
  String get strengthFair => _pick('Fair', 'සාමාන්‍යයි');
  String get strengthGood => _pick('Good', 'හොඳයි');
  String get strengthStrong => _pick('Strong', 'ශක්තිමත්');

  // Profile & Settings
  String get profileTitle => _pick('Profile', 'පැතිකඩ');
  String get languageLabel => _pick('Language', 'භාෂාව');
  String get themeLabel => _pick('Appearance', 'පෙනුම');
  String get lightMode => _pick('Light', 'ආලෝක');
  String get darkMode => _pick('Dark', 'අඳුරු');
  String get systemMode => _pick('System', 'පද්ධති');
  String get securitySection => _pick('Security', 'ආරක්ෂාව');
  String get preferencesSection => _pick('Preferences', 'මනාපයන්');
  String get logoutButton => _pick('Logout', 'ඉවත් වන්න');
  String get logoutConfirmTitle => _pick('Confirm Logout', 'ඉවත් වීම තහවුරු කරන්න');
  String get logoutConfirmBody => _pick(
        'Are you sure you want to end your current session?',
        'ඔබගේ වත්මන් සැසිය අවසන් කිරීමට අවශ්‍ය බව විශ්වාසද?',
      );
  String get cancel => _pick('Cancel', 'අවලංගු කරන්න');
  String get confirm => _pick('Confirm', 'තහවුරු කරන්න');

  // Roles & Status
  String get roleAdmin => _pick('Administrator', 'පරිපාලක');
  String get roleSupervisor => _pick('Supervisor', 'අධීක්ෂක');
  String get roleCashier => _pick('Cashier', 'අයකැමි');
  String get statusActive => _pick('Active', 'සක්‍රියයි');
  String get statusDisabled => _pick('Disabled', 'අක්‍රියයි');

  // Access & Inactivity
  String get accessDenied => _pick(
        'Access denied: you do not have permission to open that section.',
        'ප්‍රවේශය ප්‍රතික්ෂේප විය: එම කොටසට ඔබට අවසර නොමැත.',
      );
  String get inactivityWarningTitle => _pick(
        'Session Timeout Warning',
        'සැසි කාලය අවසන් වීමේ අනතුරු ඇඟවීම',
      );
  String inactivityWarningBody(int seconds) => _pick(
        'You have been inactive. For pharmacy security, you will be signed out in $seconds seconds.',
        'ඔබ අක්‍රියව සිටියේය. ආරක්ෂාව සඳහා තත්පර $seconds කින් ඔබ ස්වයංක්‍රීයව ඉවත් වනු ඇත.',
      );
  String get staySignedIn => _pick('Stay Signed In', 'රැඳී සිටින්න');

  // Navigation items
  String get navPos => _pick('POS', 'විකුණුම්');
  String get navHistory => _pick('History', 'ඉතිහාසය');
  String get navSummary => _pick('Summary', 'සාරාංශය');
  String get navProfile => _pick('Profile', 'පැතිකඩ');
  String get navDashboard => _pick('Dashboard', 'පුවරුව');
  String get navInventory => _pick('Inventory', 'තොග');
  String get navReports => _pick('Reports', 'වාර්තා');
  String get navTransactions => _pick('Transactions', 'ගනුදෙනු');
  String get navUsers => _pick('Users', 'පරිශීලකයන්');
  String get navSettings => _pick('Settings', 'සැකසුම්');
}
