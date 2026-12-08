import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/providers/app_settings_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_text_field.dart';
import '../data/auth_repository.dart';
import '../providers/auth_provider.dart';

/// Responsive staff login screen supporting mobile single-column card layout
/// and tablet/web split-screen layout with bilingual (EN/SI) inline errors.
class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _rememberMe = false;
  bool _hasSubmitted = false;

  @override
  void initState() {
    super.initState();
    _loadRememberedEmail();
  }

  Future<void> _loadRememberedEmail() async {
    final prefs = ref.read(appPreferencesStorageProvider);
    final remember = await prefs.getRememberMe();
    final savedEmail = await prefs.getRememberedEmail();
    if (!mounted) return;
    setState(() {
      _rememberMe = remember;
      if (savedEmail != null && savedEmail.isNotEmpty) {
        _emailController.text = savedEmail;
      }
    });
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _hasSubmitted = true);
    final lockout = ref.read(loginLockoutProvider);
    final authState = ref.read(authProvider);
    if (lockout.isLocked || authState.isLoading) return;

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    FocusScope.of(context).unfocus();
    await ref.read(authProvider.notifier).signIn(
          email: _emailController.text.trim(),
          password: _passwordController.text,
          rememberMe: _rememberMe,
        );
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(appStringsProvider);
    final language = ref.watch(languageProvider);
    final authState = ref.watch(authProvider);
    final lockout = ref.watch(loginLockoutProvider);

    final isLoading = authState.isLoading;
    final errorMessage = _resolveErrorMessage(authState, strings);

    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 840;

          if (isWide) {
            return Row(
              children: [
                Expanded(
                  flex: 5,
                  child: _BrandingPanel(strings: strings),
                ),
                Expanded(
                  flex: 6,
                  child: Stack(
                    children: [
                      Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(32),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 440),
                            child: _buildFormCard(
                              context: context,
                              strings: strings,
                              isLoading: isLoading,
                              lockout: lockout,
                              errorMessage: errorMessage,
                              showTopLogo: false,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        top: 20,
                        right: 24,
                        child: _LanguageToggleButton(
                          language: language,
                          onToggle: () =>
                              ref.read(languageProvider.notifier).toggle(),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          }

          return SafeArea(
            child: Stack(
              children: [
                Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 32,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: _buildFormCard(
                        context: context,
                        strings: strings,
                        isLoading: isLoading,
                        lockout: lockout,
                        errorMessage: errorMessage,
                        showTopLogo: true,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 12,
                  right: 16,
                  child: _LanguageToggleButton(
                    language: language,
                    onToggle: () =>
                        ref.read(languageProvider.notifier).toggle(),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  String? _resolveErrorMessage(
    AsyncValue<AuthSessionState> authState,
    AppStrings strings,
  ) {
    if (!authState.hasError) return null;
    final err = authState.error;
    if (err is AuthFailure) {
      return err.localizedMessage(strings);
    }
    return strings.errServerError;
  }

  Widget _buildFormCard({
    required BuildContext context,
    required AppStrings strings,
    required bool isLoading,
    required LoginLockoutState lockout,
    required String? errorMessage,
    required bool showTopLogo,
  }) {
    final theme = Theme.of(context);
    final isDisabled = isLoading || lockout.isLocked;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: AutofillGroup(
          child: Form(
            key: _formKey,
            autovalidateMode: _hasSubmitted
                ? AutovalidateMode.onUserInteraction
                : AutovalidateMode.disabled,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (showTopLogo) ...[
                  Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.local_pharmacy_rounded,
                          color: Colors.white,
                          size: 28,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              strings.appName,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              strings.appSubtitle,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                ],
                Text(
                  strings.welcomeBack,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  strings.loginSubtitle,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),

                if (errorMessage != null) ...[
                  _InlineBanner(
                    message: errorMessage,
                    icon: Icons.error_outline_rounded,
                    isWarning: false,
                  ),
                  const SizedBox(height: 16),
                ],

                if (lockout.isLocked) ...[
                  _InlineBanner(
                    message: strings.lockoutMessage(lockout.remainingSeconds),
                    icon: Icons.lock_clock_outlined,
                    isWarning: true,
                  ),
                  const SizedBox(height: 16),
                ],

                AppTextField(
                  controller: _emailController,
                  label: strings.emailLabel,
                  hint: strings.emailHint,
                  prefixIcon: Icons.email_outlined,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.email],
                  enabled: !isDisabled,
                  validator: (v) => Validators.email(v, strings: strings),
                  onChanged: (_) =>
                      ref.read(authProvider.notifier).clearError(),
                ),
                const SizedBox(height: 16),
                AppTextField(
                  controller: _passwordController,
                  label: strings.passwordLabel,
                  hint: strings.passwordHint,
                  prefixIcon: Icons.lock_outline_rounded,
                  isPassword: true,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.password],
                  enabled: !isDisabled,
                  validator: (v) =>
                      Validators.password(v, minLength: 6, strings: strings),
                  onChanged: (_) =>
                      ref.read(authProvider.notifier).clearError(),
                  onFieldSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 12),

                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: isDisabled
                          ? null
                          : () => setState(() => _rememberMe = !_rememberMe),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Checkbox(
                            value: _rememberMe,
                            onChanged: isDisabled
                                ? null
                                : (val) => setState(
                                      () => _rememberMe = val ?? false,
                                    ),
                          ),
                          Text(
                            strings.rememberMe,
                            style: theme.textTheme.bodyMedium,
                          ),
                          const SizedBox(width: 8),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: isLoading
                          ? null
                          : () => context.push('/forgot-password'),
                      child: Text(strings.forgotPassword),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                AppButton(
                  label: lockout.isLocked
                      ? '${strings.loginButton} (${lockout.remainingSeconds}s)'
                      : (isLoading ? strings.signingIn : strings.loginButton),
                  isLoading: isLoading,
                  icon: lockout.isLocked ? Icons.lock_clock : Icons.login_rounded,
                  onPressed: isDisabled ? null : _submit,
                ),
                const SizedBox(height: 20),

                // No public sign-up button: staff accounts are admin-managed.
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(AppTheme.borderRadius),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.verified_user_outlined,
                        size: 18,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          strings.adminManagedNotice,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BrandingPanel extends StatelessWidget {
  const _BrandingPanel({required this.strings});

  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primary, AppColors.primaryDark],
        ),
      ),
      padding: const EdgeInsets.all(48),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.local_pharmacy_rounded,
                  color: Colors.white,
                  size: 30,
                ),
              ),
              const SizedBox(width: 14),
              Text(
                strings.appName,
                style: textTheme.headlineSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 180,
                  height: 180,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.25),
                      width: 2,
                    ),
                  ),
                  child: const Stack(
                    alignment: Alignment.center,
                    children: [
                      Icon(
                        Icons.medication_rounded,
                        size: 86,
                        color: Colors.white,
                      ),
                      Positioned(
                        right: 34,
                        bottom: 36,
                        child: CircleAvatar(
                          radius: 20,
                          backgroundColor: Colors.white,
                          child: Icon(
                            Icons.point_of_sale_rounded,
                            color: AppColors.primaryDark,
                            size: 22,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 32),
                Text(
                  strings.appSubtitle,
                  textAlign: TextAlign.center,
                  style: textTheme.headlineSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Text(
                    strings.brandingTagline,
                    textAlign: TextAlign.center,
                    style: textTheme.bodyLarge?.copyWith(
                      color: Colors.white.withValues(alpha: 0.88),
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Row(
            children: [
              const Icon(Icons.shield_outlined, color: Colors.white70, size: 18),
              const SizedBox(width: 8),
              Text(
                'Role-Based Access Control • Audit Logged',
                style: textTheme.bodySmall?.copyWith(color: Colors.white70),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LanguageToggleButton extends StatelessWidget {
  const _LanguageToggleButton({
    required this.language,
    required this.onToggle,
  });

  final AppLanguage language;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final isSinhala = language == AppLanguage.si;

    return Material(
      color: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Theme.of(context).colorScheme.outline),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onToggle,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.translate_rounded, size: 18, color: AppColors.primary),
              const SizedBox(width: 6),
              Text(
                isSinhala ? 'සිං / EN' : 'EN / සිං',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InlineBanner extends StatelessWidget {
  const _InlineBanner({
    required this.message,
    required this.icon,
    required this.isWarning,
  });

  final String message;
  final IconData icon;
  final bool isWarning;

  @override
  Widget build(BuildContext context) {
    final fg = isWarning ? AppColors.warning : AppColors.danger;
    final bg = isWarning
        ? AppColors.warning.withValues(alpha: 0.12)
        : AppColors.danger.withValues(alpha: 0.1);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppTheme.borderRadius),
        border: Border.all(color: fg.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: fg, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w500,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
