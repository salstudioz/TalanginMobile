import 'package:flutter/material.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';

class TalanginButton extends StatelessWidget {
  const TalanginButton.primary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.expand = true,
  }) : _isPrimary = true;

  const TalanginButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.expand = true,
  }) : _isPrimary = false;

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool isLoading;
  final bool expand;
  final bool _isPrimary;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final effectiveOnPressed = isLoading ? null : onPressed;

    final content = isLoading
        ? SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(
                _isPrimary ? Colors.white : c.ink,
              ),
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          );

    final button = _isPrimary
        ? FilledButton(
            onPressed: effectiveOnPressed,
            child: content,
          )
        : OutlinedButton(
            onPressed: effectiveOnPressed,
            child: content,
          );

    if (!expand) return button;
    return SizedBox(
      width: double.infinity,
      height: AppTheme.buttonHeight,
      child: button,
    );
  }
}

