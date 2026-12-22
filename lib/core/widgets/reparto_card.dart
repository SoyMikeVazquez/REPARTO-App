import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import '../theme/app_colors.dart';

class RepartoCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final bool isActive;
  final Color? customBg;
  final double borderRadius;
  final bool isGlass;

  const RepartoCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16.0),
    this.isActive = false,
    this.customBg,
    this.borderRadius = 22.0,
    this.isGlass = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final defaultBg = isDark
        ? (isActive ? RepartoColors.darkCardElevated : RepartoColors.darkCard)
        : Colors.white;

    final borderColor = isActive
        ? RepartoColors.primaryRed.withValues(alpha: 0.6)
        : (isDark ? RepartoColors.darkBorder : const Color(0xFFE5E5E5));

    Widget content;
    if (isGlass) {
      content = Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(borderRadius),
          border: Border.all(color: borderColor, width: isActive ? 1.5 : 1.0),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: GlassContainer(
          useOwnLayer: true,
          padding: padding,
          shape: LiquidRoundedSuperellipse(borderRadius: borderRadius),
          glowIntensity: isActive ? 0.35 : 0.0,
          settings: LiquidGlassSettings(
            thickness: 20,
            blur: 14,
            glassColor: isDark
                ? const Color(0x20FFFFFF)
                : const Color(0x90FFFFFF),
          ),
          child: child,
        ),
      );
    } else {
      content = Container(
        padding: padding,
        decoration: BoxDecoration(
          color: customBg ?? defaultBg,
          borderRadius: BorderRadius.circular(borderRadius),
          border: Border.all(color: borderColor, width: isActive ? 1.5 : 1.0),
          boxShadow: isActive
              ? [
                  BoxShadow(
                    color: RepartoColors.primaryRed.withValues(alpha: 0.12),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ]
              : (isDark
                  ? null
                  : const [
                      BoxShadow(
                        color: Color(0x08000000),
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ]),
        ),
        child: child,
      );
    }

    if (onTap != null) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(borderRadius),
          child: content,
        ),
      );
    }

    return content;
  }
}

/// Variantes orgánicas de silueta Aura idénticas a `.aura-finance-card` en REPARTO-Dashboard
enum AuraSilhouette { crescent, crown, kite, lotus }

/// Contenedor Sculpted Aura Dark Blur ("container blur con negro" + resplandor orgánico)
/// Réplica visual de las tarjetas KPI de REPARTO-Dashboard
class AuraBlackBlurCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final VoidCallback? onTap;
  final double blurSigma;
  final AuraSilhouette silhouette;

  const AuraBlackBlurCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.borderRadius = 22.0,
    this.onTap,
    this.blurSigma = 18.0,
    this.silhouette = AuraSilhouette.crescent,
  });

  @override
  Widget build(BuildContext context) {
    final Widget card = ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(borderRadius),
            gradient: const LinearGradient(
              begin: Alignment(-0.2, -1.0),
              end: Alignment(0.2, 1.0),
              stops: [0.0, 0.54, 1.0],
              colors: [
                Color(0xF5270B03),
                Color(0xF23D1204),
                Color(0xF0571B06),
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: RepartoColors.primaryOrange.withValues(alpha: 0.30),
                blurRadius: 34,
                offset: const Offset(0, 14),
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.22),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(borderRadius),
            border: Border.all(
              color: const Color(0xFFFFD6BE).withValues(alpha: 0.16),
              width: 1,
            ),
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Resplandor inferior ambiente
              Positioned(
                left: -24,
                right: -24,
                bottom: -32,
                height: 118,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(0.08, 0.45),
                        radius: 0.92,
                        colors: [
                          const Color(0xFFFFB27A).withValues(alpha: 0.56),
                          const Color(0xFFFF7234).withValues(alpha: 0.32),
                          RepartoColors.primaryOrange.withValues(alpha: 0.10),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              // Silueta orgánica esculpida estilo REPARTO-Dashboard
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _AuraSilhouettePainter(silhouette),
                  ),
                ),
              ),
              Padding(
                padding: padding,
                child: child,
              ),
            ],
          ),
        ),
      ),
    );

    if (onTap != null) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(borderRadius),
          child: card,
        ),
      );
    }

    return card;
  }
}

class _AuraSilhouettePainter extends CustomPainter {
  final AuraSilhouette silhouette;

  const _AuraSilhouettePainter(this.silhouette);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final double auraH = h * 0.92;
    final double aspectScale = (w / 320.0).clamp(0.75, 1.35);
    final double drawW = 320.0 * (auraH / 220.0);
    final double dx = (w - drawW) * 0.54;
    final double dy = h - auraH + 2.0;

    canvas.save();
    canvas.translate(dx, dy);
    canvas.scale(drawW / 320.0, auraH / 220.0);

    final Path path = _buildPath(silhouette);
    final Rect bounds = const Rect.fromLTWH(30, 28, 260, 202);

    const Gradient bodyGrad = RadialGradient(
      center: Alignment(0.0, 0.52),
      radius: 0.72,
      colors: [
        Color(0xFFFFD8B4),
        Color(0xFFFFAA70),
        Color(0xFFF56B2E),
        Color(0xB38C2B0A),
      ],
      stops: [0.0, 0.42, 0.78, 1.0],
    );

    // Capa 1: halo amplio suave
    final Paint widePaint = Paint()
      ..shader = bodyGrad.createShader(bounds)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 18.0 * aspectScale);
    canvas.drawPath(path, widePaint);

    // Capa 2: cuerpo luminoso definido
    final Paint medPaint = Paint()
      ..shader = bodyGrad.createShader(bounds)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 8.5 * aspectScale);
    canvas.drawPath(path, medPaint);

    // Capa 3: cresta superior luminosa
    final Paint crestPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0xCCFFD2A8),
          Color(0x66FF9452),
          Color(0x008C2B0A),
        ],
      ).createShader(bounds)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.4);
    canvas.drawPath(path, crestPaint);

    // Capa 4: sombreado oscuro central (característico "dimple" de Dashboard)
    final Offset dimpleCenter = switch (silhouette) {
      AuraSilhouette.crescent => const Offset(176, 114),
      AuraSilhouette.crown => const Offset(160, 124),
      AuraSilhouette.kite => const Offset(162, 128),
      AuraSilhouette.lotus => const Offset(146, 120),
    };
    final Paint dimplePaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0x945B1B05),
          const Color(0x4799330C),
          const Color(0x00FF9452),
        ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(Rect.fromCenter(center: dimpleCenter, width: 120, height: 96))
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10.0);
    canvas.drawOval(
      Rect.fromCenter(center: dimpleCenter, width: 112, height: 90),
      dimplePaint,
    );

    canvas.restore();
  }

  Path _buildPath(AuraSilhouette kind) {
    final p = Path();
    switch (kind) {
      case AuraSilhouette.crescent:
        p.moveTo(44, 230);
        p.cubicTo(30, 174, 52, 114, 96, 74);
        p.cubicTo(128, 44, 166, 30, 182, 36);
        p.cubicTo(188, 39, 180, 58, 192, 70);
        p.cubicTo(206, 84, 242, 74, 268, 94);
        p.cubicTo(296, 116, 300, 178, 274, 230);
        p.close();
        break;
      case AuraSilhouette.crown:
        p.moveTo(64, 230);
        p.cubicTo(44, 186, 44, 140, 62, 108);
        p.lineTo(84, 74);
        p.lineTo(122, 86);
        p.lineTo(160, 30);
        p.lineTo(198, 86);
        p.lineTo(236, 74);
        p.lineTo(258, 108);
        p.cubicTo(276, 140, 276, 186, 256, 230);
        p.close();
        break;
      case AuraSilhouette.kite:
        p.moveTo(86, 230);
        p.cubicTo(56, 196, 46, 154, 64, 116);
        p.lineTo(160, 30);
        p.lineTo(258, 118);
        p.cubicTo(276, 156, 266, 198, 232, 230);
        p.close();
        break;
      case AuraSilhouette.lotus:
        p.moveTo(46, 230);
        p.cubicTo(30, 170, 46, 102, 82, 82);
        p.cubicTo(102, 70, 116, 86, 124, 70);
        p.cubicTo(132, 52, 128, 34, 140, 34);
        p.cubicTo(166, 34, 206, 54, 238, 88);
        p.cubicTo(276, 128, 286, 182, 264, 230);
        p.close();
        break;
    }
    return p;
  }

  @override
  bool shouldRepaint(covariant _AuraSilhouettePainter oldDelegate) =>
      oldDelegate.silhouette != silhouette;
}

/// Chip circular con efecto blur translúcido alineado a REPARTO-Dashboard (estética oficial sin relleno)
class AuraIconCircle extends StatelessWidget {
  final IconData icon;
  final double size;
  final double iconSize;
  final bool isDark;
  final bool isActive;
  final Color? customColor;

  const AuraIconCircle({
    super.key,
    required this.icon,
    this.size = 40.0,
    this.iconSize = 20.0,
    this.isDark = false,
    this.isActive = false,
    this.customColor,
  });

  @override
  Widget build(BuildContext context) {
    final Color tint = customColor ?? RepartoColors.primaryOrange;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: tint.withValues(alpha: isActive ? 0.18 : 0.12),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: ClipOval(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: ColoredBox(
            color: Colors.white,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    tint.withValues(alpha: 0.14),
                    Colors.white.withValues(alpha: 0.0),
                  ],
                ),
                border: Border.all(
                  color: Colors.black.withValues(alpha: 0.08),
                  width: 1.0,
                ),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: iconSize, color: tint),
            ),
          ),
        ),
      ),
    );
  }
}
