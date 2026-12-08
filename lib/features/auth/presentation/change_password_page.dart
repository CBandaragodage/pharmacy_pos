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

/// Authenticated screen allowing staff to change their password after verifying
/// their current password, complete with a live password strength meter.
class ChangePasswordPage extends ConsumerStatefulWidget {
  const ChangePasswordPage({super.key});

  @override
  ConsumerState<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends ConsumerState<ChangePasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final _currentController = TextEditingController();
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _isLoading = false;
  String? _errorMessage;
  PasswordStrength _strength = PasswordStrength.empty;

  @override
  void dispose() {
    _currentController.dispose();
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final strings = ref.read(appStringsProvider);

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await ref.read(authProvider.notifier).changePassword(
            currentPassword: _currentController.text,
            newPassword: _newController.text,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(strings.passwordUpdatedSuccess),
          backgroundColor: AppColors.success,
        ),
      );
      context.pop();
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.localizedMessage(strings);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = strings.errServerError;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(appStringsProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(strings.changePasswordTitle)),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_errorMessage != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.danger.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(
                              AppTheme.borderRadius,
                            ),
                            border: Border.all(
                              color: AppColors.danger.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Text(
                            _errorMessage!,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: AppColors.danger,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      AppTextField(
                        controller: _currentController,
                        label: strings.currentPasswordLabel,
                        prefixIcon: Icons.lock_outline_rounded,
                        isPassword: true,
                        textInputAction: TextInputAction.next,
                        enabled: !_isLoading,
                        validator: (v) => Validators.password(
                          v,
                          minLength: 6,
                          strings: strings,
                        ),
                      ),
                      const SizedBox(height: 16),
                      AppTextField(
                        controller: _newController,
                        label: strings.newPasswordLabel,
                        prefixIcon: Icons.vpn_key_outlined,
                        isPassword: true,
                        textInputAction: TextInputAction.next,
                        enabled: !_isLoading,
                        onChanged: (value) {
                          setState(() {
                            _strength = Validators.passwordStrength(value);
                          });
                        },
                        validator: (v) {
                          final baseError = Validators.password(
                            v,
                            minLength: 6,
                            strings: strings,
                          );
                          if (baseError != null) return baseError;
                          if (v == _currentController.text) {
                            return strings.newPasswordMustDiffer;
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 10),
                      _PasswordStrengthMeter(
                        strength: _strength,
                        strings: strings,
                      ),
                      const SizedBox(height: 16),
                      AppTextField(
                        controller: _confirmController,
                        label: strings.confirmNewPasswordLabel,
                        prefixIcon: Icons.check_circle_outline_rounded,
                        isPassword: true,
                        textInputAction: TextInputAction.done,
                        enabled: !_isLoading,
                        validator: (v) => Validators.confirmPassword(
                          v,
                          _newController.text,
                          strings: strings,
                        ),
                        onFieldSubmitted: (_) => _submit(),
                      ),
                      const SizedBox(height: 24),
                      AppButton(
                        label: strings.updatePassword,
                        isLoading: _isLoading,
                        icon: Icons.save_outlined,
                        onPressed: _submit,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PasswordStrengthMeter extends StatelessWidget {
  const _PasswordStrengthMeter({
    required this.strength,
    required this.strings,
  });

  final PasswordStrength strength;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (strength) {
      PasswordStrength.empty => ('', Theme.of(context).colorScheme.outline),
      PasswordStrength.weak => (strings.strengthWeak, AppColors.danger),
      PasswordStrength.fair => (strings.strengthFair, AppColors.warning),
      PasswordStrength.good => (strings.strengthGood, AppColors.info),
      PasswordStrength.strong => (strings.strengthStrong, AppColors.success),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: List.generate(4, (index) {
            final active = strength.score > index;
            return Expanded(
              child: Container(
                height: 6,
                margin: EdgeInsets.only(right: index < 3 ? 6 : 0),
                decoration: BoxDecoration(
                  color: active
                      ? color
                      : Theme.of(context)
                          .colorScheme
                          .outline
                          .withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            );
          }),
        ),
        if (strength != PasswordStrength.empty) ...[
          const SizedBox(height: 6),
          Text(
            '${strings.strengthLabel}: $label',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ],
    );
  }
}
