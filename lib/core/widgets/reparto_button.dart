import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_colors.dart';

enum RepartoButtonType { primary, secondary, outline, text }

class RepartoButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final RepartoButtonType type;
  final bool isLoading;
  final double? width;
  final double height;
  final Color? customColor;

  const RepartoButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.type = RepartoButtonType.primary,
    this.isLoading = false,
    this.width,
    this.height = 48.0,
    this.customColor,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Widget childContent = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: width == null ? MainAxisSize.min : MainAxisSize.max,
      children: [
        if (isLoading)
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
            ),
          )
        else ...[
          if (icon != null) ...[
            Icon(icon, size: 18),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Text(
              label,
              style: GoogleFonts.outfit(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.2,
              ),
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
          ),
        ],
      ],
    );

    Widget button;

    switch (type) {
      case RepartoButtonType.primary:
        final bool enabled = !isLoading && onPressed != null;
        final Color baseColor = customColor ?? RepartoColors.primaryRed;
        button = Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9999),
            gradient: enabled
                ? (customColor != null
                    ? LinearGradient(
                        colors: [baseColor, baseColor],
                      )
                    : const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          RepartoColors.primaryOrangeGradientStart,
                          RepartoColors.primaryOrange,
                          RepartoColors.primaryOrangeGradientEnd,
                        ],
                      ))
                : null,
            color: enabled ? null : RepartoColors.lightTextMuted.withValues(alpha: 0.35),
            boxShadow: enabled
                ? [
                    BoxShadow(
                      color: baseColor.withValues(alpha: 0.38),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: ElevatedButton(
            onPressed: isLoading ? null : onPressed,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.transparent,
              disabledBackgroundColor: Colors.transparent,
              shadowColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              foregroundColor: Colors.white,
              disabledForegroundColor: Colors.white70,
              minimumSize: Size(width ?? 0, height),
              shape: const StadiumBorder(),
              elevation: 0,
            ),
            child: childContent,
          ),
        );
        break;

      case RepartoButtonType.secondary:
        button = Container(
          decoration: BoxDecoration(
            color: isDark
                ? RepartoColors.darkCardElevated
                : RepartoColors.lightCardElevated,
            borderRadius: BorderRadius.circular(9999),
            border: Border.all(
              color: isDark ? RepartoColors.darkBorder : RepartoColors.lightBorder,
            ),
          ),
          child: ElevatedButton(
            onPressed: isLoading ? null : onPressed,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.transparent,
              disabledBackgroundColor: Colors.transparent,
              shadowColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              foregroundColor: isDark
                  ? RepartoColors.darkTextPrimary
                  : RepartoColors.lightTextPrimary,
              minimumSize: Size(width ?? 0, height),
              shape: const StadiumBorder(),
              elevation: 0,
            ),
            child: childContent,
          ),
        );
        break;

      case RepartoButtonType.outline:
        button = OutlinedButton(
          onPressed: isLoading ? null : onPressed,
          style: OutlinedButton.styleFrom(
            backgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            foregroundColor: customColor ??
                (isDark
                    ? RepartoColors.darkTextPrimary
                    : RepartoColors.lightTextPrimary),
            side: BorderSide(
              color: customColor ??
                  (isDark ? RepartoColors.darkBorder : RepartoColors.lightBorder),
            ),
            minimumSize: Size(width ?? 0, height),
            shape: const StadiumBorder(),
          ),
          child: childContent,
        );
        break;

      case RepartoButtonType.text:
        button = TextButton(
          onPressed: isLoading ? null : onPressed,
          style: TextButton.styleFrom(
            backgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            foregroundColor: customColor ?? RepartoColors.primaryRed,
            minimumSize: Size(width ?? 0, height),
            shape: const StadiumBorder(),
          ),
          child: childContent,
        );
        break;
    }

    if (width != null) {
      return SizedBox(width: width, child: button);
    }
    return button;
  }
}
