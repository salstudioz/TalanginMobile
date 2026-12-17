import 'package:flutter/material.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';

class TalanginWordmark extends StatelessWidget {
  const TalanginWordmark({
    super.key,
    this.fontSize = 26,
  });

  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: 'talangin',
            style: TextStyle(
              fontFamily: AppTypography.headingFamily,
              fontSize: fontSize,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.9,
              color: c.ink,
              height: 1.0,
            ),
          ),
          TextSpan(
            text: '.',
            style: TextStyle(
              fontFamily: AppTypography.headingFamily,
              fontSize: fontSize,
              fontWeight: FontWeight.w800,
              color: c.terracotta,
              height: 1.0,
            ),
          ),
        ],
      ),
    );
  }
}

