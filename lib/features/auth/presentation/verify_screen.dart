import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/streamx_router.dart';
import '../../../app/theme/streamx_colors.dart';
import '../../../app/theme/streamx_typography.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/widgets/streamx_buttons.dart';
import '../../../core/widgets/streamx_card.dart';
import '../../../core/widgets/streamx_logo.dart';
import '../application/auth_controller.dart';

/// Where a new or gated account lands until its email is confirmed.
///
/// Deliberately quiet: one focal element (the mail glyph), plain sentence
/// case copy, and exactly two actions — resend, or go back to sign in.
/// All backend work stays in AuthSubmitController / AuthRepository.
class VerifyScreen extends ConsumerStatefulWidget {
  const VerifyScreen({super.key, this.email});

  /// Pre-fills the address from the route when available.
  final String? email;

  @override
  ConsumerState<VerifyScreen> createState() => _VerifyScreenState();
}

class _VerifyScreenState extends ConsumerState<VerifyScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(authSubmitStateProvider.notifier).reset();
    });
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AuthSubmitState submit = ref.watch(authSubmitStateProvider);
    final bool busy = submit is AuthSubmitting;
    final String? address =
        ref.watch(pendingVerificationEmailProvider) ?? widget.email;

    ref.listen<AuthSubmitState>(authSubmitStateProvider, (
      AuthSubmitState? previous,
      AuthSubmitState next,
    ) {
      if (!mounted) return;
      if (next is AuthSubmitSuccess && next.info != null) {
        _showSnack(next.info!);
      } else if (next is AuthSubmitFailure) {
        _showSnack(next.message);
      }
    });

    return Scaffold(
      backgroundColor: StreamXColors.canvas,
      appBar: AppBar(
        title: Text(
          'Verify your email',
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
              child: StreamXCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Center(
                      child: StreamXLogo(size: StreamXLogoSize.medium),
                    ),
                    const SizedBox(height: StreamXSpacing.lg),
                    const Icon(
                      Icons.mail_outline_rounded,
                      size: 48,
                      color: StreamXColors.primary,
                    ),
                    const SizedBox(height: StreamXSpacing.md),
                    Text(
                      'Check your inbox',
                      style: StreamXTypography.headlineMedium.copyWith(
                        color: StreamXColors.onSurface,
                      ),
                    ),
                    const SizedBox(height: StreamXSpacing.sm),
                    Text(
                      address == null
                          ? 'Open the verification link we sent you, then sign in.'
                          : 'We sent a verification link to $address. '
                              'Open it, then come back and sign in.',
                      style: StreamXTypography.bodyMedium.copyWith(
                        color: StreamXColors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: StreamXSpacing.xl),
                    StreamXPrimaryButton(
                      label: busy ? 'Sending…' : 'Resend verification link',
                      icon: Icons.send_outlined,
                      expand: true,
                      onPressed: (address == null || busy)
                          ? null
                          : () => ref
                              .read(authSubmitStateProvider.notifier)
                              .resendVerification(address),
                    ),
                    const SizedBox(height: StreamXSpacing.md),
                    StreamXSecondaryButton(
                      label: 'Back to sign in',
                      expand: true,
                      onPressed: () {
                        ref.read(authSubmitStateProvider.notifier).reset();
                        ref.read(pendingVerificationEmailProvider.notifier).set(
                          null,
                        );
                        context.go(StreamXRouter.authRoute);
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
