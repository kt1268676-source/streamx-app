import 'package:flutter/animation.dart';

/// v5.7 Motion + SFX + Haptics layer — every duration, curve and delay
/// used by the motion system lives here as a constant. Screens never
/// hardcode timings; changing the feel of the app is a one-file edit.
///
/// Budgets (master rules):
///  - micro-interactions 150–250ms
///  - screen transitions 300–400ms
///  - never above 600ms except hero/intro effects
class StreamXMotion {
  const StreamXMotion._();

  // ------------------------------------------------------------------
  // Micro-interactions (150–250ms)
  // ------------------------------------------------------------------

  /// Button/icon tap feedback (scale bounce, color pulse).
  static const Duration tap = Duration(milliseconds: 160);

  /// Chip/filter/toggle state changes.
  static const Duration toggle = Duration(milliseconds: 180);

  /// Tab indicator + icon swaps.
  static const Duration tabSwitch = Duration(milliseconds: 220);

  /// Small content reveals (badges, toasts, hints).
  static const Duration reveal = Duration(milliseconds: 240);

  // ------------------------------------------------------------------
  // Screen transitions (300–400ms)
  // ------------------------------------------------------------------

  /// Push/pop page transitions (shared-axis style).
  static const Duration pageTransition = Duration(milliseconds: 340);

  /// Bottom-tab fade-through.
  static const Duration fadeThrough = Duration(milliseconds: 300);

  /// Sheets/dialogs entering.
  static const Duration sheetEnter = Duration(milliseconds: 360);

  // ------------------------------------------------------------------
  // Feature moments (≤600ms)
  // ------------------------------------------------------------------

  /// Coin claim pulse, premium unlock burst.
  static const Duration reward = Duration(milliseconds: 480);

  /// Success checkmark draw-in.
  static const Duration success = Duration(milliseconds: 420);

  /// Error shake.
  static const Duration error = Duration(milliseconds: 220);

  /// Hero poster flight (hero/intro exception bucket — may exceed 600ms).
  static const Duration heroFlight = Duration(milliseconds: 550);

  // ------------------------------------------------------------------
  // Delays
  // ------------------------------------------------------------------

  /// Stagger between list item entrances.
  static const Duration stagger = Duration(milliseconds: 40);

  /// Delay before a toast auto-dismisses (paired with its slide-out).
  static const Duration toastHold = Duration(milliseconds: 2600);

  // ------------------------------------------------------------------
  // Curves
  // ------------------------------------------------------------------

  /// Entrances (things appearing) — decelerate, settle gently.
  static const Curve enter = Curves.easeOutCubic;

  /// Transitions (things moving between states).
  static const Curve transition = Curves.easeInOut;

  /// Micro pop for taps — quick attack, soft landing.
  static const Curve tapPop = Curves.easeOutBack;

  /// Exits — accelerate away.
  static const Curve exit = Curves.easeInCubic;
}
