import 'package:flutter/material.dart';

import '../../app/theme/streamx_colors.dart';
import '../../app/theme/streamx_typography.dart';
import '../constants/app_constants.dart';

enum StreamXLogoSize { small, medium, large }

/// StreamX wordmark with the gradient play glyph from the Stitch design.
class StreamXLogo extends StatelessWidget {
  const StreamXLogo({
    super.key,
    this.size = StreamXLogoSize.medium,
  });

  final StreamXLogoSize size;

  double get _iconSize {
    switch (size) {
      case StreamXLogoSize.small:
        return 22;
      case StreamXLogoSize.medium:
        return 30;
      case StreamXLogoSize.large:
        return 56;
    }
  }

  double get _fontSize {
    switch (size) {
      case StreamXLogoSize.small:
        return 15;
      case StreamXLogoSize.medium:
        return 20;
      case StreamXLogoSize.large:
        return 38;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: _iconSize,
          height: _iconSize,
          decoration: const BoxDecoration(
            gradient: StreamXColors.primaryGradient,
            borderRadius: BorderRadius.all(
              Radius.circular(StreamXRadius.logo),
            ),
          ),
          child: Icon(
            Icons.play_arrow_rounded,
            size: _iconSize * 0.72,
            color: StreamXColors.onPrimary,
          ),
        ),
        SizedBox(width: _iconSize * 0.28),
        RichText(
          text: TextSpan(
            children: [
              TextSpan(
                text: 'Stream',
                style: StreamXTypography.titleLarge.copyWith(
                  fontFamily: StreamXTypography.displayFamily,
                  fontSize: _fontSize,
                  fontWeight: FontWeight.w800,
                  color: StreamXColors.onSurface,
                ),
              ),
              TextSpan(
                text: 'X',
                style: StreamXTypography.titleLarge.copyWith(
                  fontFamily: StreamXTypography.displayFamily,
                  fontSize: _fontSize,
                  fontWeight: FontWeight.w800,
                  color: StreamXColors.primaryBright,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
