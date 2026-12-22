import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// ============================================================================
/// 1. ANIMATED CURRENCY TEXT (Contador numérico animado para montos y ganancias)
/// ============================================================================
class AnimatedCurrencyText extends StatelessWidget {
  final double value;
  final TextStyle? style;
  final String prefix;
  final int decimalDigits;
  final Duration duration;
  final Curve curve;

  const AnimatedCurrencyText({
    super.key,
    required this.value,
    this.style,
    this.prefix = r'$',
    this.decimalDigits = 2,
    this.duration = const Duration(milliseconds: 900),
    this.curve = Curves.easeOutCubic,
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      key: ValueKey(value),
      tween: Tween<double>(begin: 0.0, end: value),
      duration: duration,
      curve: curve,
      builder: (context, animatedValue, child) {
        return Text(
          '$prefix${animatedValue.toStringAsFixed(decimalDigits)}',
          style: style,
        );
      },
    );
  }
}

/// ============================================================================
/// 2. ANIMATED INT COUNTER (Contador animado para número de viajes y pedidos)
/// ============================================================================
class AnimatedIntCounter extends StatelessWidget {
  final int value;
  final TextStyle? style;
  final String prefix;
  final String suffix;
  final Duration duration;
  final Curve curve;

  const AnimatedIntCounter({
    super.key,
    required this.value,
    this.style,
    this.prefix = '',
    this.suffix = '',
    this.duration = const Duration(milliseconds: 700),
    this.curve = Curves.easeOutCubic,
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      key: ValueKey(value),
      tween: Tween<double>(begin: 0.0, end: value.toDouble()),
      duration: duration,
      curve: curve,
      builder: (context, animatedValue, child) {
        final count = animatedValue.round();
        return Text(
          '$prefix$count$suffix',
          style: style,
        );
      },
    );
  }
}

/// ============================================================================
/// 3. FADE & SLIDE ENTRANCE (Entrada escalonada fluida para tarjetas y listas)
/// ============================================================================
class FadeSlideEntrance extends StatefulWidget {
  final Widget child;
  final Duration delay;
  final Duration duration;
  final Offset offset;
  final Curve curve;

  const FadeSlideEntrance({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 550),
    this.offset = const Offset(0.0, 0.12),
    this.curve = Curves.easeOutCubic,
  });

  @override
  State<FadeSlideEntrance> createState() => _FadeSlideEntranceState();
}

class _FadeSlideEntranceState extends State<FadeSlideEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fadeAnimation;
  late final Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );

    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: widget.curve,
    );

    _slideAnimation = Tween<Offset>(
      begin: widget.offset,
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: widget.curve,
    ));

    if (widget.delay == Duration.zero) {
      _controller.forward();
    } else {
      Future.delayed(widget.delay, () {
        if (mounted) {
          _controller.forward();
        }
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fadeAnimation,
      child: SlideTransition(
        position: _slideAnimation,
        child: widget.child,
      ),
    );
  }
}

/// ============================================================================
/// 4. BOUNCING TAP (Micro-interacción táctil con física de rebote elástica)
/// ============================================================================
class BouncingTap extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scaleDown;
  final Duration duration;

  const BouncingTap({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scaleDown = 0.965,
    this.duration = const Duration(milliseconds: 130),
  });

  @override
  State<BouncingTap> createState() => _BouncingTapState();
}

class _BouncingTapState extends State<BouncingTap>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
      lowerBound: 0.0,
      upperBound: 1.0,
    );

    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: widget.scaleDown,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOut,
    ));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onTapDown(TapDownDetails details) {
    if (widget.onTap != null) {
      _controller.forward();
    }
  }

  void _onTapUp(TapUpDetails details) {
    if (widget.onTap != null) {
      _controller.reverse();
    }
  }

  void _onTapCancel() {
    if (widget.onTap != null) {
      _controller.reverse();
    }
  }

  void _handleTap() {
    if (widget.onTap != null) {
      _controller.forward().then((_) {
        if (mounted) _controller.reverse();
      });
      widget.onTap!();
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: _onTapDown,
      onTapUp: _onTapUp,
      onTapCancel: _onTapCancel,
      onTap: widget.onTap != null ? _handleTap : null,
      onLongPress: widget.onLongPress,
      behavior: HitTestBehavior.opaque,
      child: AnimatedBuilder(
        animation: _scaleAnimation,
        builder: (context, child) {
          return Transform.scale(
            scale: _scaleAnimation.value,
            child: widget.child,
          );
        },
      ),
    );
  }
}

/// ============================================================================
/// 5. PULSE GLOW (Halo o resplandor continuo para estatus activos y en vivo)
/// ============================================================================
class PulseGlow extends StatefulWidget {
  final Widget child;
  final Color glowColor;
  final double maxRadius;
  final Duration duration;

  const PulseGlow({
    super.key,
    required this.child,
    this.glowColor = const Color(0xFF10B981),
    this.maxRadius = 8.0,
    this.duration = const Duration(milliseconds: 1500),
  });

  @override
  State<PulseGlow> createState() => _PulseGlowState();
}

class _PulseGlowState extends State<PulseGlow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: widget.glowColor.withValues(
                  alpha: 0.25 + (_controller.value * 0.45),
                ),
                blurRadius: 4.0 + (_controller.value * widget.maxRadius),
                spreadRadius: 1.0 + (_controller.value * 2.0),
              ),
            ],
          ),
          child: widget.child,
        );
      },
    );
  }
}

/// ============================================================================
/// 6. AVATAR PROFILE SHINE (Avatar animado con aro degradado y reflejo vivo)
/// ============================================================================
/// Helper para renderizar foto de perfil (soporta Data URI Base64 o URL HTTP/HTTPS)
Widget _buildAvatarPhotoContent({
  required String name,
  required String? photoUrl,
  required double size,
  Color fallbackBg = const Color(0xFF171717),
}) {
  final initials = name.trim().isNotEmpty
      ? name.trim().split(' ').map((e) => e.isNotEmpty ? e[0] : '').take(2).join().toUpperCase()
      : 'PS';

  Widget fallback() => Container(
        width: size,
        height: size,
        color: fallbackBg,
        alignment: Alignment.center,
        child: Text(
          initials,
          style: GoogleFonts.outfit(
            fontSize: size * 0.38,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      );

  final raw = photoUrl?.trim() ?? '';
  if (raw.isEmpty) {
    return ClipOval(child: fallback());
  }

  if (raw.startsWith('data:image/')) {
    try {
      final commaIdx = raw.indexOf(',');
      final base64Part = commaIdx != -1 ? raw.substring(commaIdx + 1) : raw;
      final Uint8List bytes = base64Decode(base64Part);
      return ClipOval(
        child: Image.memory(
          bytes,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback(),
        ),
      );
    } catch (_) {
      return ClipOval(child: fallback());
    }
  }

  if (raw.startsWith('http://') || raw.startsWith('https://')) {
    return ClipOval(
      child: Image.network(
        raw,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback(),
      ),
    );
  }

  return ClipOval(child: fallback());
}

/// Avatar circular compacto de repartidor para mostrar en pedidos y detalles
class RepartoCourierAvatar extends StatelessWidget {
  final String name;
  final String? photoUrl;
  final double size;

  const RepartoCourierAvatar({
    super.key,
    required this.name,
    this.photoUrl,
    this.size = 38,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size + 4,
      height: size + 4,
      padding: const EdgeInsets.all(1.5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          colors: [Color(0xFFFF542E), Color(0xFFF7340C)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFF7340C).withValues(alpha: 0.22),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
        ),
        padding: const EdgeInsets.all(1),
        child: _buildAvatarPhotoContent(
          name: name,
          photoUrl: photoUrl,
          size: size,
        ),
      ),
    );
  }
}

class AnimatedProfileAvatar extends StatelessWidget {
  final String name;
  final String? photoUrl;
  final double size;
  final bool isOnline;

  const AnimatedProfileAvatar({
    super.key,
    required this.name,
    this.photoUrl,
    this.size = 80,
    this.isOnline = true,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        // Aro exterior con gradiente de marca
        Container(
          width: size + 8,
          height: size + 8,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              colors: [Color(0xFFFF542E), Color(0xFFF7340C), Color(0xFFFF9452)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFF7340C).withValues(alpha: 0.35),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
        ),
        // Círculo interior blanco de separación
        Container(
          width: size + 2,
          height: size + 2,
          decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
          ),
        ),
        // Imagen o iniciales (soporta Data URI Base64 y URL remota)
        _buildAvatarPhotoContent(
          name: name,
          photoUrl: photoUrl,
          size: size,
        ),
        // Badge de estado en línea
        Positioned(
          right: 2,
          bottom: 2,
          child: PulseGlow(
            glowColor: isOnline ? const Color(0xFF10B981) : const Color(0xFFA3A3A3),
            maxRadius: 6,
            child: Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: isOnline ? const Color(0xFF10B981) : const Color(0xFFA3A3A3),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2.5),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// ============================================================================
/// 7. ANIMATED ORDER TOAST (Notificación flotante idéntica al video de referencia)
/// ============================================================================
class AnimatedOrderToast extends StatefulWidget {
  final String productName;
  final String subtitle;
  final VoidCallback? onDismissed;
  final Duration displayDuration;

  const AnimatedOrderToast({
    super.key,
    required this.productName,
    this.subtitle = 'Agregado a tu pedido',
    this.onDismissed,
    this.displayDuration = const Duration(milliseconds: 2200),
  });

  @override
  State<AnimatedOrderToast> createState() => _AnimatedOrderToastState();
}

class _AnimatedOrderToastState extends State<AnimatedOrderToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<Offset> _slideAnimation;
  late final Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, -0.6),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutBack,
      reverseCurve: Curves.easeInCubic,
    ));

    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
      reverseCurve: Curves.easeIn,
    );

    _controller.forward();

    Future.delayed(widget.displayDuration, () async {
      if (mounted) {
        await _controller.reverse();
        widget.onDismissed?.call();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fadeAnimation,
      child: SlideTransition(
        position: _slideAnimation,
        child: Material(
          color: Colors.transparent,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(9999),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 24),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xED121212), Color(0xE8270B03)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(9999),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.16),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.24),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Color(0xFFFF542E), Color(0xFFF7340C)],
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: Icon(Icons.check_outlined, color: Colors.white, size: 18),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.productName,
                            style: GoogleFonts.outfit(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            widget.subtitle,
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: const Color(0xFFD4D4D4),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
