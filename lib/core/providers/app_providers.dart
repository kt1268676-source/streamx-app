import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Riverpod setup for StreamX (app-scope providers only).
///
/// Backend providers live in `backend_providers.dart`; features declare
/// their own providers next to their data layer.

/// App theme mode. StreamX ships dark-first (Stitch nocturnal aesthetic);
/// the controller exists so a future settings screen can toggle it safely.
class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.dark;

  void set(ThemeMode mode) => state = mode;
}

final NotifierProvider<ThemeModeController, ThemeMode> themeModeProvider =
    NotifierProvider<ThemeModeController, ThemeMode>(
  ThemeModeController.new,
);
