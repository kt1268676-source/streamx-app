import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/streamx_router.dart';
import '../../../app/theme/streamx_colors.dart';
import '../../../app/theme/streamx_typography.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/providers/backend_providers.dart';
import '../../../core/widgets/streamx_buttons.dart';
import '../../../core/widgets/streamx_card.dart';
import '../../../core/widgets/streamx_logo.dart';
import '../application/auth_controller.dart';
import 'auth_validators.dart';

/// Sign-in screen. Pure UI: validation + submit state rendering only —
/// all auth logic lives in `AuthSubmitController` / `AuthRepository` (rule 2).
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();

  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
    // Landing on this screen clears any submit state left over from the
    // sign-up screen (state hygiene is a UI concern; logic stays in prod).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(authSubmitStateProvider.notifier).reset();
    });
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    await ref.read(authSubmitStateProvider.notifier).signIn(
          email: _email.text.trim(),
          password: _password.text,
        );
    // On success the auth stream flips the user in and the router
    // redirect navigates away from this screen automatically.
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  /// Forgot-password needs the email; asks the user to fill it in above
  /// if it's not a valid address yet.
  Future<void> _forgotPassword() async {
    final String email = _email.text.trim();
    if (validateEmail(email) != null) {
      _showSnack('Type your email above first, then tap reset.');
      return;
    }
    // Result feedback (error inline, info in snackbar) is fully handled
    // by the submit state below — no extra handling needed here.
    await ref.read(authSubmitStateProvider.notifier).sendPasswordReset(email);
  }

  @override
  Widget build(BuildContext context) {
    final AuthSubmitState submit = ref.watch(authSubmitStateProvider);
    final bool backendReady = ref.watch(backendReadyProvider);
    final bool busy = submit is AuthSubmitting;
    final String? errorMessage =
        submit is AuthSubmitFailure ? submit.message : null;

    // Surface one-shot results (e.g. sign-up confirmation info) as
    // snackbars; failures render inline next to the form instead.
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
                        child: StreamXLogo(size: StreamXLogoSize.large),
                      ),
                      const SizedBox(height: StreamXSpacing.lg),
                      Text(
                        'Welcome back',
                        textAlign: TextAlign.center,
                        style: StreamXTypography.headlineMedium.copyWith(
                          color: StreamXColors.onSurface,
                        ),
                      ),
                      const SizedBox(height: StreamXSpacing.xs),
                      Text(
                        'Sign in to sync your watchlist, coins and rewards.',
                        textAlign: TextAlign.center,
                        style: StreamXTypography.bodyMedium.copyWith(
                          color: StreamXColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: StreamXSpacing.lg),
                      if (!backendReady) ...[
                        StreamXCard(
                          padding: const EdgeInsets.all(StreamXSpacing.md),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.info_outline_rounded,
                                color: StreamXColors.primaryBright,
                                size: 20,
                              ),
                              const SizedBox(width: StreamXSpacing.sm),
                              Expanded(
                                child: Text(
                                  'Backend not configured: add SUPABASE_URL '
                                  'and SUPABASE_ANON_KEY to .env.',
                                  style: StreamXTypography.bodySmall.copyWith(
                                    color: StreamXColors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: StreamXSpacing.md),
                      ],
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
                        autofillHints: const [AutofillHints.password],
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => busy ? null : _submit(),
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
                      const SizedBox(height: StreamXSpacing.lg),
                      StreamXPrimaryButton(
                        label: 'Sign In',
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
                      // Social login buttons removed: no OAuth providers are
                      // enabled in Supabase Auth, so showing them only led to
                      // an "Unsupported provider" browser error. Email
                      // sign-in is the supported path.
                      TextButton(
                        onPressed: busy ? null : _forgotPassword,
                        child: Text(
                          'Forgot password?',
                          style: StreamXTypography.labelMedium.copyWith(
                            color: StreamXColors.primaryBright,
                          ),
                        ),
                      ),
                      const SizedBox(height: StreamXSpacing.md),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'New to ${AppConstants.appName}?',
                            style: StreamXTypography.bodyMedium.copyWith(
                              color: StreamXColors.textMuted,
                            ),
                          ),
                          TextButton(
                            onPressed: () =>
                                context.push(StreamXRouter.signUpRoute),
                            child: Text(
                              'Create account',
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
