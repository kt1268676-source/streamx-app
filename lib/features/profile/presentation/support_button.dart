import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/widgets/streamx_buttons.dart';
import '../../community/application/community_providers.dart';

class SupportButton extends ConsumerWidget {
  const SupportButton({super.key});

  /// Hardcoded fallback when the DB `telegram_support_url` is unavailable.
  static const String _fallbackUrl = 'https://t.me/+xymrE5VQRgA5YTY1';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final url = ref.watch(supportUrlProvider);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: StreamXSpacing.screenMargin),
      child: StreamXSecondaryButton(
        label: 'Help & Support on Telegram',
        icon: Icons.telegram,
        expand: true,
        onPressed: () async {
          final value = url.value ?? _fallbackUrl;
          await launchUrl(Uri.parse(value), mode: LaunchMode.externalApplication);
        },
      ),
    );
  }
}
