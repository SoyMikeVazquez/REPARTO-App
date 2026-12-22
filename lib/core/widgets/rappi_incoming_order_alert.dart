import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../models/order_model.dart';
import '../../core/theme/app_colors.dart';
import 'reparto_card.dart';

/// Alerta emergente interactiva estilo Rappi para pedidos entrantes cercanos (< 5 km)
class RappiIncomingOrderAlert extends StatefulWidget {
  final OrderModel order;
  final double courierLat;
  final double courierLng;
  final VoidCallback onAccept;
  final VoidCallback onDismiss;
  final int timeoutSeconds;

  const RappiIncomingOrderAlert({
    super.key,
    required this.order,
    required this.courierLat,
    required this.courierLng,
    required this.onAccept,
    required this.onDismiss,
    this.timeoutSeconds = 30,
  });

  @override
  State<RappiIncomingOrderAlert> createState() => _RappiIncomingOrderAlertState();
}

class _RappiIncomingOrderAlertState extends State<RappiIncomingOrderAlert>
    with TickerProviderStateMixin {
  late AnimationController _slideController;
  late Animation<Offset> _slideAnimation;
  late Animation<double> _fadeAnimation;

  late AnimationController _pulseController;
  late Animation<double> _pulseScale;
  late Animation<double> _pulseOpacity;

  late int _remainingSeconds;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    _remainingSeconds = widget.timeoutSeconds;

    // Animación de entrada suave
    _slideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0.0, 0.4),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _slideController, curve: Curves.easeOutCubic));

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _slideController, curve: Curves.easeOut),
    );

    // Animación de pulso radar
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();

    _pulseScale = Tween<double>(begin: 1.0, end: 1.6).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeOutQuad),
    );
    _pulseOpacity = Tween<double>(begin: 0.6, end: 0.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeOutQuad),
    );

    _slideController.forward();
    _startCountdown();
  }

  void _startCountdown() {
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_remainingSeconds > 1) {
        setState(() {
          _remainingSeconds--;
        });
      } else {
        timer.cancel();
        _handleDismiss();
      }
    });
  }

  void _handleDismiss() {
    _countdownTimer?.cancel();
    _pulseController.stop();
    widget.onDismiss();
  }

  void _handleAccept() {
    _countdownTimer?.cancel();
    _pulseController.stop();
    widget.onAccept();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _slideController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final distBranch = widget.order.distanceToBranch(widget.courierLat, widget.courierLng);
    final distCustomer = widget.order.distanceToCustomer(widget.courierLat, widget.courierLng);
    final progress = _remainingSeconds / widget.timeoutSeconds;

    return Material(
      color: Colors.black.withValues(alpha: 0.18),
      child: SafeArea(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: SlideTransition(
            position: _slideAnimation,
            child: FadeTransition(
              opacity: _fadeAnimation,
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: const Color(0xFFE5E5E5), width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.09),
                      blurRadius: 30,
                      offset: const Offset(0, 8),
                    ),
                    BoxShadow(
                      color: RepartoColors.primaryOrange.withValues(alpha: 0.08),
                      blurRadius: 16,
                      offset: const Offset(0, -2),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Barra de progreso de cuenta regresiva
                      LinearProgressIndicator(
                        value: progress,
                        minHeight: 4,
                        backgroundColor: const Color(0xFFFAFAFA),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          _remainingSeconds <= 8
                              ? RepartoColors.statusCanceled
                              : RepartoColors.primaryOrange,
                        ),
                      ),

                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // 1. Encabezado con radar parpadeante y contador
                            Row(
                              children: [
                                Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    AnimatedBuilder(
                                      animation: _pulseController,
                                      builder: (context, child) {
                                        return Transform.scale(
                                          scale: _pulseScale.value,
                                          child: Container(
                                            width: 42,
                                            height: 42,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: RepartoColors.primaryOrange
                                                  .withValues(alpha: _pulseOpacity.value),
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                    const AuraIconCircle(
                                      icon: Icons.electric_moped_outlined,
                                      size: 42,
                                      iconSize: 21,
                                    ),
                                  ],
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '¡NUEVO PEDIDO CERCANO!',
                                        style: GoogleFonts.outfit(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.8,
                                          color: RepartoColors.primaryOrange,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'A ${distBranch.toStringAsFixed(1)} km • ${widget.order.arrivalElapsedLabel} en tiempo real',
                                        style: GoogleFonts.inter(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w500,
                                          color: const Color(0xFF737373),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(9999),
                                    border: Border.all(
                                      color: _remainingSeconds <= 8
                                          ? const Color(0xFFFCA5A5)
                                          : const Color(0xFFE5E5E5),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.timer_outlined,
                                        size: 14,
                                        color: _remainingSeconds <= 8
                                            ? const Color(0xFFDC2626)
                                            : const Color(0xFF525252),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        '${_remainingSeconds}s',
                                        style: GoogleFonts.outfit(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w800,
                                          color: _remainingSeconds <= 8
                                              ? const Color(0xFFDC2626)
                                              : const Color(0xFF262626),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),

                            const SizedBox(height: 16),

                            // 2. Tarjeta destacada Sculpted Aura de ganancia del repartidor
                            AuraBlackBlurCard(
                              borderRadius: 20,
                              silhouette: AuraSilhouette.crown,
                              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'GANANCIA ESTIMADA',
                                        style: GoogleFonts.inter(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.6,
                                          color: const Color(0xFFFFE8DC).withValues(alpha: 0.85),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '+\$${widget.order.deliveryFee.toStringAsFixed(0)} MXN',
                                        style: GoogleFonts.outfit(
                                          fontSize: 26,
                                          fontWeight: FontWeight.w900,
                                          color: Colors.white,
                                          shadows: const [
                                            Shadow(
                                              color: Color(0x731C0602),
                                              blurRadius: 12,
                                              offset: Offset(0, 2),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      const AuraIconCircle(
                                        icon: Icons.bolt_outlined,
                                        size: 32,
                                        iconSize: 16,
                                        isDark: true,
                                      ),
                                      const SizedBox(height: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(alpha: 0.14),
                                          borderRadius: BorderRadius.circular(9999),
                                          border: Border.all(color: Colors.white.withValues(alpha: 0.24)),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              Icons.verified_outlined,
                                              size: 13,
                                              color: Color(0xFF6EE7B7),
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              'Garantizado',
                                              style: GoogleFonts.inter(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),

                            const SizedBox(height: 14),

                            // 3. Ruta: Punto de Recogida y Destino de Entrega (Fondo Blanco Limpio)
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: const Color(0xFFE5E5E5), width: 1.2),
                              ),
                              child: Column(
                                children: [
                                  // Punto de Recogida
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const AuraIconCircle(
                                        icon: Icons.storefront_outlined,
                                        size: 28,
                                        iconSize: 15,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Recoger en: ${widget.order.branchName}',
                                              style: GoogleFonts.inter(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                                color: const Color(0xFF111111),
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            Text(
                                              widget.order.branchAddress,
                                              style: GoogleFonts.inter(
                                                fontSize: 11,
                                                color: const Color(0xFF737373),
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                      Text(
                                        '${distBranch.toStringAsFixed(1)} km',
                                        style: GoogleFonts.outfit(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: const Color(0xFF262626),
                                        ),
                                      ),
                                    ],
                                  ),

                                  Padding(
                                    padding: const EdgeInsets.only(left: 11),
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Container(
                                        width: 2,
                                        height: 12,
                                        color: const Color(0xFFD4D4D4),
                                      ),
                                    ),
                                  ),

                                  // Punto de Entrega
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const AuraIconCircle(
                                        icon: Icons.location_on_outlined,
                                        size: 28,
                                        iconSize: 15,
                                        customColor: Color(0xFF10B981),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Entregar a: ${widget.order.customerName}',
                                              style: GoogleFonts.inter(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                                color: const Color(0xFF111111),
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            Text(
                                              widget.order.deliveryAddress,
                                              style: GoogleFonts.inter(
                                                fontSize: 11,
                                                color: const Color(0xFF737373),
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                      Text(
                                        '${distCustomer.toStringAsFixed(1)} km',
                                        style: GoogleFonts.outfit(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: const Color(0xFF262626),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),

                            const SizedBox(height: 12),

                            // Resumen de productos (Fondo Blanco Limpio)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                color: RepartoColors.lightBg,
                                borderRadius: BorderRadius.circular(9999),
                                border: Border.all(color: RepartoColors.lightBorder),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.shopping_bag_outlined, size: 14, color: Color(0xFF737373)),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      widget.order.itemsSummary,
                                      style: GoogleFonts.inter(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: const Color(0xFF525252),
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            const SizedBox(height: 18),

                            // 4. Botones de Acción: Rechazar y Aceptar Entrega
                            Row(
                              children: [
                                // Botón Rechazar / Ignorar
                                Expanded(
                                  flex: 2,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(9999),
                                    ),
                                    child: OutlinedButton(
                                      onPressed: _handleDismiss,
                                      style: OutlinedButton.styleFrom(
                                        backgroundColor: Colors.transparent,
                                        shadowColor: Colors.transparent,
                                        surfaceTintColor: Colors.transparent,
                                        padding: const EdgeInsets.symmetric(vertical: 14),
                                        side: const BorderSide(color: Color(0xFFD4D4D4)),
                                        shape: const StadiumBorder(),
                                      ),
                                      child: Text(
                                        'Rechazar',
                                        style: GoogleFonts.inter(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: const Color(0xFF737373),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                // Botón ACEPTAR ENTREGA
                                Expanded(
                                  flex: 4,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: RepartoColors.primaryOrange,
                                      borderRadius: BorderRadius.circular(9999),
                                      boxShadow: [
                                        BoxShadow(
                                          color: RepartoColors.primaryOrange.withValues(alpha: 0.35),
                                          blurRadius: 10,
                                          offset: const Offset(0, 3),
                                        ),
                                      ],
                                    ),
                                    child: ElevatedButton.icon(
                                      onPressed: _handleAccept,
                                      icon: const Icon(Icons.check_circle_outlined, color: Colors.white, size: 19),
                                      label: Text(
                                        'Aceptar Entrega',
                                        style: GoogleFonts.outfit(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.white,
                                        ),
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.transparent,
                                        shadowColor: Colors.transparent,
                                        surfaceTintColor: Colors.transparent,
                                        padding: const EdgeInsets.symmetric(vertical: 14),
                                        elevation: 0,
                                        shape: const StadiumBorder(),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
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
      ),
    );
  }
}
