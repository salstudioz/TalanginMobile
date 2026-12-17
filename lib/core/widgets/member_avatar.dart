import 'package:flutter/material.dart';
import '../../shared/extensions/talangin_extensions.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';

/// Monochrome editorial avatar following Blueprint Section 02:
/// intentionally avoids per-member rainbow colors.
class MemberAvatar extends StatelessWidget {
  const MemberAvatar({
    super.key,
    required this.displayName,
    this.avatarUrl,
    this.size = 38,
    this.highlightSelf = false,
  });

  final String displayName;
  final String? avatarUrl;
  final double size;
  final bool highlightSelf;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: highlightSelf ? c.terracottaTint : c.paper,
        shape: BoxShape.circle,
        border: Border.all(
          color: highlightSelf ? c.terracotta : c.line,
          width: 1,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        displayName.initials,
        style: TextStyle(
          fontFamily: AppTypography.headingFamily,
          fontSize: size * 0.36,
          fontWeight: FontWeight.w700,
          color: highlightSelf ? c.terracotta : c.ink,
          height: 1.0,
        ),
      ),
    );
  }
}

