import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/streamx_router.dart';
import '../../../app/theme/streamx_colors.dart';
import '../../../app/theme/streamx_typography.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/widgets/streamx_buttons.dart';
import '../../../core/widgets/streamx_logo.dart';
import '../application/auth_controller.dart';
import 'auth_validators.dart';

/// Sign-up screen (email + password only — no third-party sign-in, per the
/// project rules). Logic-free UI on top of [AuthSubmitController].
class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({super.key});

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _displayName = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _confirmPassword = TextEditingController();

  bool _obscurePassword = true;
  bool _acceptedTerms = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(authSubmitStateProvider.notifier).reset();
    });
  }

  @override
  void dispose() {
    _displayName.dispose();
    _email.dispose();
    _password.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    
    if (!_acceptedTerms) {
      _showSnack('You must accept the Terms of Service and Privacy Policy to continue.');
      return;
    }
    
    await ref.read(authSubmitStateProvider.notifier).signUp(
          email: _email.text.trim(),
          password: _password.text,
          displayName: _displayName.text.trim(),
        );
    // Email-confirmation flow: success info shown as a snackbar.
    // Immediate-session flow: router redirect exits this screen.
  }

  @override
  Widget build(BuildContext context) {
    final AuthSubmitState submit = ref.watch(authSubmitStateProvider);
    final bool busy = submit is AuthSubmitting;
    final String? errorMessage =
        submit is AuthSubmitFailure ? submit.message : null;

    ref.listen<AuthSubmitState>(authSubmitStateProvider, (
      AuthSubmitState? previous,
      AuthSubmitState next,
    ) {
      if (next is AuthSubmitSuccess && mounted) {
        final String? info = next.info;
        if (info != null && info.isNotEmpty) _showSnack(info);
      }
    });

    return Scaffold(
      backgroundColor: StreamXColors.canvas,
      appBar: AppBar(
        title: Text(
          'Create account',
          style: StreamXTypography.headlineSmall.copyWith(
            color: StreamXColors.onSurface,
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(StreamXSpacing.screenMargin),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Form(
                key: _formKey,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(
                        child: StreamXLogo(size: StreamXLogoSize.medium),
                      ),
                      const SizedBox(height: StreamXSpacing.lg),
                      Text(
                        'Join the night lounge',
                        textAlign: TextAlign.center,
                        style: StreamXTypography.headlineMedium.copyWith(
                          color: StreamXColors.onSurface,
                        ),
                      ),
                      const SizedBox(height: StreamXSpacing.xs),
                      Text(
                        'One account for anime and movies. No credit card.',
                        textAlign: TextAlign.center,
                        style: StreamXTypography.bodyMedium.copyWith(
                          color: StreamXColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: StreamXSpacing.lg),
                      TextFormField(
                        controller: _displayName,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        style: StreamXTypography.bodyMedium.copyWith(
                          color: StreamXColors.onSurface,
                        ),
                        decoration: const InputDecoration(
                          hintText: 'Display name (optional)',
                          prefixIcon: Icon(
                            Icons.person_outline_rounded,
                            size: 20,
                          ),
                        ),
                      ),
                      const SizedBox(height: StreamXSpacing.sm),
                      TextFormField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        textInputAction: TextInputAction.next,
                        style: StreamXTypography.bodyMedium.copyWith(
                          color: StreamXColors.onSurface,
                        ),
                        decoration: const InputDecoration(
                          hintText: 'you@example.com',
                          prefixIcon: Icon(
                            Icons.mail_outline_rounded,
                            size: 20,
                          ),
                        ),
                        validator: validateEmail,
                      ),
                      const SizedBox(height: StreamXSpacing.sm),
                      TextFormField(
                        controller: _password,
                        obscureText: _obscurePassword,
                        autofillHints: const [AutofillHints.newPassword],
                        textInputAction: TextInputAction.next,
                        style: StreamXTypography.bodyMedium.copyWith(
                          color: StreamXColors.onSurface,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Password',
                          prefixIcon: const Icon(
                            Icons.lock_outline_rounded,
                            size: 20,
                          ),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              size: 20,
                            ),
                            color: StreamXColors.textMuted,
                            onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                          ),
                        ),
                        validator: validatePassword,
                      ),
                      const SizedBox(height: StreamXSpacing.sm),
                      TextFormField(
                        controller: _confirmPassword,
                        obscureText: _obscurePassword,
                        autofillHints: const [AutofillHints.newPassword],
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => busy ? null : _submit(),
                        style: StreamXTypography.bodyMedium.copyWith(
                          color: StreamXColors.onSurface,
                        ),
                        decoration: const InputDecoration(
                          hintText: 'Confirm password',
                          prefixIcon: Icon(
                            Icons.lock_outline_rounded,
                            size: 20,
                          ),
                        ),
                        validator: (String? value) =>
                            validatePasswordConfirmation(
                          value,
                          _password.text,
                        ),
                      ),
                      if (errorMessage != null) ...[
                        const SizedBox(height: StreamXSpacing.sm),
                        Text(
                          errorMessage,
                          style: StreamXTypography.bodySmall.copyWith(
                            color: StreamXColors.error,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                      const SizedBox(height: StreamXSpacing.md),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 24,
                            height: 24,
                            child: Checkbox(
                              value: _acceptedTerms,
                              onChanged: (bool? value) {
                                setState(() => _acceptedTerms = value ?? false);
                              },
                              activeColor: StreamXColors.primaryBright,
                              side: const BorderSide(color: StreamXColors.textMuted),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Wrap(
                              children: [
                                Text(
                                  'I agree to the ',
                                  style: StreamXTypography.bodySmall.copyWith(
                                    color: StreamXColors.textMuted,
                                  ),
                                ),
                                GestureDetector(
                                  onTap: () => context.push(StreamXRouter.terms),
                                  child: Text(
                                    'Terms of Service',
                                    style: StreamXTypography.bodySmall.copyWith(
                                      color: StreamXColors.primaryBright,
                                      decoration: TextDecoration.underline,
                                    ),
                                  ),
                                ),
                                Text(
                                  ' and ',
                                  style: StreamXTypography.bodySmall.copyWith(
                                    color: StreamXColors.textMuted,
                                  ),
                                ),
                                GestureDetector(
                                  onTap: () => context.push(StreamXRouter.privacy),
                                  child: Text(
                                    'Privacy Policy',
                                    style: StreamXTypography.bodySmall.copyWith(
                                      color: StreamXColors.primaryBright,
                                      decoration: TextDecoration.underline,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: StreamXSpacing.lg),
                      StreamXPrimaryButton(
                        label: 'Create Account',
                        expand: true,
                        onPressed: busy ? null : _submit,
                        childOverride: busy
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.4,
                                  color: StreamXColors.onPrimary,
                                ),
                              )
                            : null,
                      ),
                      const SizedBox(height: StreamXSpacing.sm),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Already have an account?',
                            style: StreamXTypography.bodyMedium.copyWith(
                              color: StreamXColors.textMuted,
                            ),
                          ),
                          TextButton(
                            onPressed: () => context.go(StreamXRouter.authRoute),
                            child: Text(
                              'Sign In',
                              style: StreamXTypography.labelMedium.copyWith(
                                color: StreamXColors.primaryBright,
                              ),
                            ),
                          ),
                        ],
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
