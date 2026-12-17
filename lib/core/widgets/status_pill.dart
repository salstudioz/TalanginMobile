import 'package:flutter/material.dart';
import '../../theme/app_colors.dart';

enum StatusTone {
  neutral,
  positive, // Muted Blue: receiving / settled / accepted
  warning, // Terracotta: partial / pending / admin
  negative, // Dusty Rose: paying / declined / cancelled
}

class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.label,
    this.tone = StatusTone.neutral,
    this.compact = false,
  });

  final String label;
  final StatusTone tone;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (bg, fg) = switch (tone) {
      StatusTone.positive => (c.mutedBlueTint, c.mutedBlue),
      StatusTone.warning => (c.terracottaTint, c.terracotta),
      StatusTone.negative => (c.dustyRoseTint, c.dustyRose),
      StatusTone.neutral => (c.mutedGrayTint, c.mutedGray),
    };

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: fg,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.1,
            ),
      ),
    );
  }
}

