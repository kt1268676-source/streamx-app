import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/streamx_colors.dart';
import '../../../app/theme/streamx_typography.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/providers/ads_providers.dart';
import '../../ads/presentation/ad_presentation.dart';
import '../application/economy_providers.dart';

/// V4.2 economy entry points. Each sheet is self-contained (uses its own
/// [Consumer]) so any screen can open them with just a [BuildContext].

/// Redeem-code pop-up with an explicit Cancel button. Server-side
/// validation grants 3 Days Premium (99%) or Lifetime Access (1%).
Future<void> showRedeemSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: StreamXColors.surface,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius:
          BorderRadius.vertical(top: Radius.circular(StreamXRadius.sheet)),
    ),
    builder: (_) => const _RedeemSheet(),
  );
}

/// Smart Spin Wheel (max 5 spins/day, server-side matrix).
Future<void> showSpinWheelSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: StreamXColors.surface,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius:
          BorderRadius.vertical(top: Radius.circular(StreamXRadius.sheet)),
    ),
    builder: (_) => const _SpinWheelSheet(),
  );
}

/// 7-day check-in calendar (Day 1: 5 … Day 7: 100 KuroCoins).
Future<void> showCheckInSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: StreamXColors.surface,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius:
          BorderRadius.vertical(top: Radius.circular(StreamXRadius.sheet)),
    ),
    builder: (_) => const _CheckInSheet(),
  );
}

// ---------------------------------------------------------------------------
// Redeem
// ---------------------------------------------------------------------------

class _RedeemSheet extends ConsumerStatefulWidget {
  const _RedeemSheet();

  @override
  ConsumerState<_RedeemSheet> createState() => _RedeemSheetState();
}

class _RedeemSheetState extends ConsumerState<_RedeemSheet> {
  final TextEditingController _controller = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _granted;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final String code = _controller.text.trim();
    if (code.isEmpty) {
      setState(() => _error = 'Enter a code first.');
      return;
    }
    final Map<String, dynamic>? result = await showInterstitialAdFlow<
        Map<String, dynamic>>(
      context: context,
      service: ref.read(adLinkServiceProvider),
      onContinue: () async {
        setState(() {
          _busy = true;
          _error = null;
        });
        return ref.read(economyRepositoryProvider).redeemCode(code);
      },
    );
    if (result == null) return;
    try {
      if (!mounted) return;
      if (result['error'] != null) {
        setState(() {
          _busy = false;
          _error = switch (result['error'] as String) {
            'invalid' => 'Invalid or inactive code.',
            'exhausted' => 'This code has no uses left.',
            'already_used' => 'You already used this code.',
            _ => 'Sign in required.',
          };
        });
        return;
      }
      setState(() {
        _busy = false;
        _granted = result['granted'] as String;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Redeem failed. Try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: StreamXSpacing.lg,
        right: StreamXSpacing.lg,
        top: StreamXSpacing.lg,
        bottom: MediaQuery.of(context).viewInsets.bottom + StreamXSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Redeem Code', style: StreamXTypography.headlineSmall),
          const SizedBox(height: StreamXSpacing.xs),
          Text(
            '99% chance → 3 Days Premium · 1% chance → Lifetime Access',
            style: StreamXTypography.bodySmall.copyWith(
              color: StreamXColors.textMuted,
            ),
          ),
          const SizedBox(height: StreamXSpacing.md),
          TextField(
            controller: _controller,
            enabled: _granted == null,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              hintText: 'STREAMX-XXXX-XXXX',
              border: const OutlineInputBorder(),
              errorText: _error,
            ),
          ),
          const SizedBox(height: StreamXSpacing.md),
          if (_granted != null)
            Text(
              _granted == 'lifetime'
                  ? '🎉 LIFETIME ACCESS unlocked!'
                  : '✅ 3 Days Premium unlocked!',
              style: StreamXTypography.titleMedium.copyWith(
                color: StreamXColors.primaryBright,
              ),
            ),
          const SizedBox(height: StreamXSpacing.md),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: StreamXSpacing.md),
              Expanded(
                child: FilledButton(
                  onPressed: (_busy || _granted != null) ? null : _submit,
                  child: _busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Redeem'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Spin wheel
// ---------------------------------------------------------------------------

/// (tier, label) — server tiers map 1:1 onto wheel slices.
const List<(String, String)> _kSpinSlices = <(String, String)>[
  ('c500', '+500'),
  ('none', '✗'),
  ('c100', '+100'),
  ('c5', '+5'),
  ('c50', '+50'),
  ('c10', '+10'),
  ('c20', '+20'),
];

class _SpinWheelSheet extends ConsumerStatefulWidget {
  const _SpinWheelSheet();

  @override
  ConsumerState<_SpinWheelSheet> createState() => _SpinWheelSheetState();
}

class _SpinWheelSheetState extends ConsumerState<_SpinWheelSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _wheel = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );
  late final CurvedAnimation _curve =
      CurvedAnimation(parent: _wheel, curve: Curves.easeOutCubic);
  Animation<double>? _currentSpin;
  int _usedToday = 0;
  bool _busy = false;
  String? _error;
  String? _message;

  @override
  void initState() {
    super.initState();
    _refreshCount();
  }

  @override
  void dispose() {
    _wheel.dispose();
    super.dispose();
  }

  Future<void> _refreshCount() async {
    try {
      final int used = await ref.read(economyRepositoryProvider).spinsToday();
      if (mounted) setState(() => _usedToday = used);
    } catch (_) {}
  }

  Future<void> _doSpin(String costMode) async {
    if (_busy) return;
    final Map<String, dynamic>? result = await showInterstitialAdFlow<
        Map<String, dynamic>>(
      context: context,
      service: ref.read(adLinkServiceProvider),
      onContinue: () async {
        setState(() {
          _busy = true;
          _error = null;
          _message = null;
        });
        return ref.read(economyRepositoryProvider).spinWheel(costMode);
      },
    );
    if (result == null) return;
    try {
      if (!mounted) return;
      final Object? error = result['error'];
      if (error != null) {
        setState(() {
          _busy = false;
          _error = switch (error as String) {
            'daily_limit' => 'Daily spin limit (5) reached.',
            'no_coins' => 'Not enough KuroCoins (need 20).',
            'no_ad_proof' => 'Watch a rewarded ad first, then spin.',
            'rpc_unavailable' => 'Spins are unavailable right now.',
            _ => 'Spin failed.',
          };
        });
        return;
      }
      final String tier = result['tier'] as String;
      final int coins = (result['coins'] as num).toInt();
      // Land the wheel on the slice the SERVER picked (pointer at top).
      final int index =
          _kSpinSlices.indexWhere(((String, String) s) => s.$1 == tier);
      const double sliceAngle =
          2 * math.pi / _WheelPainter.kSliceCount;
      final double target =
          5 * 2 * math.pi + (-math.pi / 2 - (index + 0.5) * sliceAngle);
      final Animation<double> anim =
          Tween<double>(begin: 0, end: target).animate(_curve);
      setState(() => _currentSpin = anim);
      try {
        await _wheel.forward(from: 0).orCancel;
      } on TickerCanceled {
        // Sheet dismissed mid-spin — the result is already credited.
      }
      if (!mounted) return;
      setState(() {
        _busy = false;
        _message = coins == 0 ? 'No luck this time — try again!' : '+$coins KuroCoins!';
        _usedToday += 1;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Spin failed. Try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(StreamXSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text('Smart Spin Wheel', style: StreamXTypography.headlineSmall),
          const SizedBox(height: StreamXSpacing.xs),
          Text(
            'Spins used today: $_usedToday / 5 · rare rewards < 2%',
            style: StreamXTypography.bodySmall.copyWith(
              color: StreamXColors.textMuted,
            ),
          ),
          const SizedBox(height: StreamXSpacing.md),
          AnimatedBuilder(
            animation: _currentSpin ?? _curve,
            builder: (BuildContext context, Widget? child) {
              return CustomPaint(
                size: const Size(220, 220),
                painter: _WheelPainter(rotation: _currentSpin?.value ?? 0),
                child: SizedBox(
                  width: 220,
                  height: 220,
                  child: Center(
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: const BoxDecoration(
                        color: StreamXColors.surface,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'SPIN',
                        style: StreamXTypography.labelMedium.copyWith(
                          color: StreamXColors.primaryBright,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: StreamXSpacing.md),
          if (_error != null)
            Text(
              _error!,
              style: StreamXTypography.bodySmall.copyWith(
                color: Colors.redAccent,
              ),
            ),
          if (_message != null)
            Text(
              _message!,
              style: StreamXTypography.titleMedium.copyWith(
                color: StreamXColors.primaryBright,
              ),
            ),
          const SizedBox(height: StreamXSpacing.md),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _busy ? null : () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: StreamXSpacing.md),
              Expanded(
                child: FilledButton(
                  onPressed: _busy ? null : () => _doSpin('ad'),
                  child: const Text('Spin · Ad'),
                ),
              ),
              const SizedBox(width: StreamXSpacing.md),
              Expanded(
                child: FilledButton.tonal(
                  onPressed: _busy ? null : () => _doSpin('coins'),
                  child: const Text('Spin · 20🪙'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WheelPainter extends CustomPainter {
  const _WheelPainter({required this.rotation});

  final double rotation;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = size.center(Offset.zero);
    final double radius = size.shortestSide / 2;
    const double sliceAngle = 2 * math.pi / kSliceCount;
    final Paint paint = Paint()..style = PaintingStyle.fill;
    for (int i = 0; i < kSliceCount; i++) {
      paint.color = i.isEven
          ? StreamXColors.primaryBright.withValues(alpha: 0.85)
          : StreamXColors.glassSurfaceHigh;
      final double start = rotation + i * sliceAngle;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        start,
        sliceAngle,
        true,
        paint,
      );
      final TextPainter tp = TextPainter(
        text: TextSpan(
          text: _kSpinSlices[i].$2,
          style: const TextStyle(color: Colors.white, fontSize: 13),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final double mid = start + sliceAngle / 2;
      tp.paint(
        canvas,
        center +
            Offset(math.cos(mid), math.sin(mid)) * (radius * 0.68) -
            Offset(tp.width / 2, tp.height / 2),
      );
    }
  }

  static const int kSliceCount = 7;

  @override
  bool shouldRepaint(covariant _WheelPainter oldDelegate) =>
      oldDelegate.rotation != rotation;
}

// ---------------------------------------------------------------------------
// Daily check-in
// ---------------------------------------------------------------------------

const List<int> _kCheckInRewards = <int>[5, 10, 15, 20, 30, 50, 100];

class _CheckInSheet extends ConsumerStatefulWidget {
  const _CheckInSheet();

  @override
  ConsumerState<_CheckInSheet> createState() => _CheckInSheetState();
}

class _CheckInSheetState extends ConsumerState<_CheckInSheet> {
  bool _busy = false;
  int? _streak;
  String? _error;
  String? _message;

  @override
  void initState() {
    super.initState();
    _loadToday();
  }

  Future<void> _loadToday() async {
    try {
      final Map<String, dynamic>? today =
          await ref.read(economyRepositoryProvider).todayCheckin();
      if (mounted && today != null) {
        setState(() => _streak = (today['streak_day'] as num).toInt());
      }
    } catch (_) {}
  }

  Future<void> _checkIn() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final Map<String, dynamic> result =
          await ref.read(economyRepositoryProvider).dailyCheckin();
      if (!mounted) return;
      if (result['error'] != null) {
        setState(() {
          _busy = false;
          _error = 'Already checked in today. Come back tomorrow!';
        });
        return;
      }
      setState(() {
        _busy = false;
        _streak = (result['streak_day'] as num).toInt();
        _message = 'Day $_streak claimed: +${result['coins']} KuroCoins!';
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Check-in failed. Try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(StreamXSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Daily Check-In Streak', style: StreamXTypography.headlineSmall),
          const SizedBox(height: StreamXSpacing.xs),
          Text(
            '7-day calendar · Day 7 grand milestone: 100 KuroCoins',
            style: StreamXTypography.bodySmall.copyWith(
              color: StreamXColors.textMuted,
            ),
          ),
          const SizedBox(height: StreamXSpacing.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (int day = 1; day <= 7; day++)
                Column(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: (_streak != null && day <= _streak!)
                            ? StreamXColors.primaryBright
                            : StreamXColors.glassSurfaceHigh,
                      ),
                      child: Text(
                        '${_kCheckInRewards[day - 1]}',
                        style: StreamXTypography.labelSmall.copyWith(
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(height: StreamXSpacing.xs),
                    Text('D$day', style: StreamXTypography.labelSmall),
                  ],
                ),
            ],
          ),
          const SizedBox(height: StreamXSpacing.md),
          if (_error != null)
            Text(
              _error!,
              style: StreamXTypography.bodySmall.copyWith(
                color: Colors.redAccent,
              ),
            ),
          if (_message != null)
            Text(
              _message!,
              style: StreamXTypography.titleMedium.copyWith(
                color: StreamXColors.primaryBright,
              ),
            ),
          const SizedBox(height: StreamXSpacing.md),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _busy ? null : () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: StreamXSpacing.md),
              Expanded(
                child: FilledButton(
                  onPressed: (_busy || _streak != null) ? null : _checkIn,
                  child: Text(_streak != null ? 'Checked In ✓' : 'Check In'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
