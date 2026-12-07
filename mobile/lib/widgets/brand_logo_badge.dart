import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Framed rounded application logo displaying `assets/images/icon.png`.
class BrandLogoBadge extends StatelessWidget {
  final double size;
  final double radius;

  const BrandLogoBadge({
    super.key,
    this.size = 88,
    this.radius = 24,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.08),
      decoration: BoxDecoration(
        color: AppTheme.surfaceLight,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: AppTheme.borderMedium, width: 1.2),
        boxShadow: AppTheme.cardShadow,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular((radius - 4).clamp(8, 24).toDouble()),
        child: Image.asset(
          'assets/images/icon.png',
          fit: BoxFit.contain,
        ),
      ),
    );
  }
}

