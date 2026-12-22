import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/mapbox_delivery_map.dart';
import '../../core/widgets/reparto_card.dart';
import '../../core/widgets/reparto_button.dart';
import '../../core/widgets/reparto_badge.dart';
import '../../core/widgets/reparto_animations.dart';
import '../../models/order_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/orders_provider.dart';
import '../courier/proof_of_delivery_sheet.dart';

class OrderDetailScreen extends StatefulWidget {
  final OrderModel order;

  const OrderDetailScreen({super.key, required this.order});

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  final MapController _mapController = MapController();
  Timer? _autoRefreshTimer;

  @override
  void initState() {
    super.initState();
    // Auto-actualización periódica de ubicación y estatus cada 15 segundos (respaldo a Realtime)
    _autoRefreshTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) {
        Provider.of<OrdersProvider>(context, listen: false).fetchClientOrders(null, true);
      }
    });
  }

  @override
  void dispose() {
    _autoRefreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _makeCall(String phone) async {
    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  Future<void> _openWhatsApp(String phone, String customerName) async {
    final cleanPhone = phone.replaceAll(RegExp(r'[^0-9]'), '');
    final msg = Uri.encodeComponent(
      'Hola $customerName, te contacto respecto a tu pedido #${widget.order.id} de Reparto.mx.',
    );
    final uri = Uri.parse('https://wa.me/$cleanPhone?text=$msg');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _openExternalMap(double lat, double lng, String label) async {
    final googleMapsUrl =
        Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng');
    if (await canLaunchUrl(googleMapsUrl)) {
      await launchUrl(googleMapsUrl, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ordersProv = Provider.of<OrdersProvider>(context);
    final authProv = Provider.of<AuthProvider>(context);

    final pendingEvent = ordersProv.latestUnseenClientEvent;
    if (pendingEvent != null && pendingEvent.orderId == widget.order.id) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ordersProv.acknowledgeClientStatusEvent();
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 4),
            backgroundColor: pendingEvent.status == 'arrived' || pendingEvent.status == 'delivered'
                ? const Color(0xFF10B981)
                : const Color(0xFF171717),
            content: Text(
              pendingEvent.emailDispatched && pendingEvent.status == 'arrived'
                  ? '${pendingEvent.title}: ${pendingEvent.description} (Correo enviado)'
                  : '${pendingEvent.title}: ${pendingEvent.description}',
              style: GoogleFonts.inter(fontWeight: FontWeight.w600, color: Colors.white),
            ),
          ),
        );
      });
    }

    // Encuentra el estado más actualizado de este pedido en el provider
    final currentOrder = ordersProv.orders.firstWhere(
      (o) => o.id == widget.order.id,
      orElse: () => widget.order,
    );

    final bool isLiveOrder = currentOrder.isActive;
    
    // Coordenadas reales de entrega y origen (sucursal)
    final branchPos = LatLng(currentOrder.branchLat, currentOrder.branchLng);
    final destinationPos = LatLng(currentOrder.lat, currentOrder.lng);
    final courierLatLng = LatLng(
      (branchPos.latitude * 0.35) + (destinationPos.latitude * 0.65),
      (branchPos.longitude * 0.35) + (destinationPos.longitude * 0.65),
    );
    final focusPos = currentOrder.isInRoute
        ? courierLatLng
        : LatLng(
            (branchPos.latitude + destinationPos.latitude) / 2,
            (branchPos.longitude + destinationPos.longitude) / 2,
          );

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Pedido #${currentOrder.id.length > 8 ? currentOrder.id.substring(0, 8) : currentOrder.id}', // Mostramos ID corto de forma segura
          style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: RepartoBadge(status: currentOrder.status),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Vista de Tracking en vivo (Mapbox) si el pedido está activo / pendiente / en camino
            if (isLiveOrder) ...[
              RepartoCard(
                padding: const EdgeInsets.all(0),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                      decoration: BoxDecoration(
                        color: currentOrder.isInRoute
                            ? RepartoColors.statusInRouteBg
                            : (isDark ? RepartoColors.darkCard : const Color(0xFFF5F5F5)),
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: currentOrder.isInRoute
                                      ? RepartoColors.statusInRoute
                                      : const Color(0xFF10B981),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                currentOrder.statusDisplayTitle,
                                style: GoogleFonts.outfit(
                                  fontWeight: FontWeight.w700,
                                  color: currentOrder.isInRoute
                                      ? RepartoColors.statusInRoute
                                      : (isDark ? Colors.white : const Color(0xFF111111)),
                                ),
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              Text(
                                'En vivo',
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  color: isDark ? RepartoColors.darkTextMuted : const Color(0xFF737373),
                                ),
                              ),
                              const SizedBox(width: 4),
                              IconButton(
                                icon: const Icon(Icons.refresh_outlined),
                                iconSize: 18,
                                color: RepartoColors.primaryRed,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                tooltip: 'Actualizar Ubicación',
                                onPressed: () async {
                                  await ordersProv.fetchClientOrders(null, true);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Ubicación y estatus actualizados'),
                                        duration: Duration(seconds: 1),
                                      ),
                                    );
                                  }
                                },
                              ),
                            ],
                          )
                        ],
                      ),
                    ),
                    SizedBox(
                      height: 220,
                      child: ClipRRect(
                        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(12)),
                        child: Stack(
                          children: [
                            FlutterMap(
                              mapController: _mapController,
                              options: MapOptions(
                                initialCenter: focusPos,
                                initialZoom: 16.0,
                                minZoom: 11.0,
                                maxZoom: 19.0,
                                backgroundColor: isDark ? const Color(0xFF111111) : Colors.white,
                              ),
                              children: [
                                RepartoWhiteMapTileLayer(isDark: isDark),
                                PolylineLayer(
                                  polylines: [
                                    Polyline(
                                      points: [
                                        branchPos,
                                        if (currentOrder.isInRoute) courierLatLng,
                                        destinationPos
                                      ],
                                      strokeWidth: 4.5,
                                      color: RepartoColors.primaryRed,
                                    ),
                                  ],
                                ),
                                MarkerLayer(
                                  markers: [
                                    // Sucursal (Origen)
                                    Marker(
                                      point: branchPos,
                                      width: 40,
                                      height: 40,
                                      child: Container(
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF59E0B),
                                          shape: BoxShape.circle,
                                          border: Border.all(color: Colors.white, width: 2),
                                          boxShadow: const [
                                            BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 2)),
                                          ],
                                        ),
                                        child: const Icon(Icons.store_outlined, color: Colors.white, size: 18),
                                      ),
                                    ),
                                    // Destino (Cliente)
                                    Marker(
                                      point: destinationPos,
                                      width: 44,
                                      height: 44,
                                      child: Container(
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF10B981),
                                          shape: BoxShape.circle,
                                          border: Border.all(color: Colors.white, width: 2.2),
                                          boxShadow: const [
                                            BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 2)),
                                          ],
                                        ),
                                        child: const Icon(Icons.location_on_outlined, color: Colors.white, size: 22),
                                      ),
                                    ),
                                    // Repartidor en ruta
                                    if (currentOrder.isInRoute)
                                      Marker(
                                        point: courierLatLng,
                                        width: 44,
                                        height: 44,
                                        child: Container(
                                          decoration: BoxDecoration(
                                            color: RepartoColors.primaryRed,
                                            shape: BoxShape.circle,
                                            border: Border.all(color: Colors.white, width: 2.2),
                                            boxShadow: const [
                                              BoxShadow(color: Colors.black38, blurRadius: 6, offset: Offset(0, 2)),
                                            ],
                                          ),
                                          child: const Icon(Icons.two_wheeler_outlined, color: Colors.white, size: 20),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                            // Watermark y coordenadas en vivo
                            Positioned(
                              left: 8,
                              bottom: 8,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.9),
                                  borderRadius: BorderRadius.circular(4),
                                  boxShadow: const [
                                    BoxShadow(color: Colors.black12, blurRadius: 2),
                                  ],
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'mapbox',
                                      style: GoogleFonts.inter(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.5,
                                        color: const Color(0xFF171717),
                                      ),
                                    ),
                                    Text(
                                      ' • (${currentOrder.lat.toStringAsFixed(3)}, ${currentOrder.lng.toStringAsFixed(3)})',
                                      style: GoogleFonts.inter(
                                        fontSize: 8.5,
                                        color: const Color(0xFF737373),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            // Status Timeline Stepper
            RepartoCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Proceso del Pedido en Vivo',
                        style: GoogleFonts.outfit(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        currentOrder.statusDisplayTitle,
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: currentOrder.isArrived || currentOrder.status == 'delivered'
                              ? const Color(0xFF10B981)
                              : RepartoColors.primaryOrange,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    currentOrder.statusDescription,
                    style: GoogleFonts.inter(
                      fontSize: 12.5,
                      color: isDark
                          ? RepartoColors.darkTextSecondary
                          : RepartoColors.lightTextSecondary,
                    ),
                  ),
                  if (currentOrder.isArrived && currentOrder.customerEmail != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.35)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.mark_email_read_outlined, size: 17, color: Color(0xFF10B981)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Aviso de llegada enviado a ${currentOrder.customerEmail}',
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF047857),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  _buildStatusStepper(currentOrder, isDark),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Repartidor Asignado (con foto de perfil)
            if ((currentOrder.courierId != null && currentOrder.courierId!.isNotEmpty) ||
                currentOrder.courierPhotoUrl != null ||
                currentOrder.courierName != null) ...[
              RepartoCard(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    RepartoCourierAvatar(
                      name: currentOrder.courierName ?? 'Repartidor',
                      photoUrl: currentOrder.courierPhotoUrl,
                      size: 46,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Repartidor Asignado',
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? RepartoColors.darkTextMuted
                                  : RepartoColors.lightTextMuted,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            currentOrder.courierName ?? 'Repartidor Verificado',
                            style: GoogleFonts.outfit(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: RepartoColors.statusDeliveredBg,
                        borderRadius: BorderRadius.circular(9999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.verified_outlined, size: 13, color: RepartoColors.statusDelivered),
                          const SizedBox(width: 4),
                          Text(
                            'Verificado',
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: RepartoColors.statusDelivered,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            // Customer Contact & Delivery Address Card
            RepartoCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Datos del Cliente',
                        style: GoogleFonts.outfit(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: RepartoColors.statusInRouteBg,
                          borderRadius: BorderRadius.circular(9999),
                        ),
                        child: Text(
                          'PIN: ${currentOrder.deliveryPin}',
                          style: GoogleFonts.outfit(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: RepartoColors.statusInRoute,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    currentOrder.customerName,
                    style: GoogleFonts.outfit(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(
                        Icons.location_on_outlined,
                        size: 16,
                        color: RepartoColors.primaryRed,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          currentOrder.deliveryAddress,
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            color: isDark
                                ? RepartoColors.darkTextSecondary
                                : RepartoColors.lightTextSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (currentOrder.deliveryNotes != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: isDark
                            ? RepartoColors.darkBgSecondary
                            : RepartoColors.lightCardElevated,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.notes_outlined,
                            size: 16,
                            color: RepartoColors.statusPending,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Nota: ${currentOrder.deliveryNotes}',
                              style: GoogleFonts.inter(fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),

                  // Actions: Call, WhatsApp, Open Navigation
                  Row(
                    children: [
                      Expanded(
                        child: RepartoButton(
                          label: 'Llamar',
                          icon: Icons.phone_outlined,
                          type: RepartoButtonType.secondary,
                          onPressed: () =>
                              _makeCall(currentOrder.customerPhone),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: RepartoButton(
                          label: 'WhatsApp',
                          icon: Icons.chat_bubble_outline,
                          type: RepartoButtonType.secondary,
                          customColor: RepartoColors.statusDelivered,
                          onPressed: () => _openWhatsApp(
                            currentOrder.customerPhone,
                            currentOrder.customerName,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        decoration: BoxDecoration(
                          color: isDark
                              ? RepartoColors.darkCardElevated
                              : RepartoColors.lightCardElevated,
                          shape: BoxShape.circle,
                        ),
                        child: IconButton(
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            surfaceTintColor: Colors.transparent,
                            shape: const CircleBorder(),
                          ),
                          onPressed: () => _openExternalMap(
                            currentOrder.lat,
                            currentOrder.lng,
                            currentOrder.customerName,
                          ),
                          icon: const Icon(Icons.map_outlined, size: 20),
                          tooltip: 'Abrir en Google Maps / Waze',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Branch Details Card
            RepartoCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Sucursal de Origen',
                    style: GoogleFonts.outfit(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const AuraIconCircle(
                        icon: Icons.storefront_outlined,
                        size: 40,
                        iconSize: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              currentOrder.branchName,
                              style: GoogleFonts.outfit(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              currentOrder.branchAddress,
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                color: isDark
                                    ? RepartoColors.darkTextSecondary
                                    : RepartoColors.lightTextSecondary,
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
            const SizedBox(height: 16),

            // Items List Card
            RepartoCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Productos del Pedido (${currentOrder.items.length})',
                    style: GoogleFonts.outfit(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...currentOrder.items.map((item) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: isDark
                                  ? RepartoColors.darkCardElevated
                                  : RepartoColors.primaryRedLight,
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Text(
                                '${item.quantity}x',
                                style: GoogleFonts.outfit(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: RepartoColors.primaryRed,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.name,
                                  style: GoogleFonts.inter(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                if (item.notes != null)
                                  Text(
                                    item.notes!,
                                    style: GoogleFonts.inter(
                                      fontSize: 12,
                                      color: isDark
                                          ? RepartoColors.darkTextMuted
                                          : RepartoColors.lightTextMuted,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Text(
                            '\$${item.totalPrice.toStringAsFixed(2)}',
                            style: GoogleFonts.outfit(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Receipt Box — Sculpted Aura Container alineado a REPARTO-Dashboard
            AuraBlackBlurCard(
              borderRadius: 22,
              silhouette: AuraSilhouette.lotus,
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Resumen del Recibo',
                            style: GoogleFonts.outfit(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: Colors.white.withValues(alpha: 0.94),
                            ),
                          ),
                          Text(
                            'Detalle de cargos y forma de pago',
                            style: GoogleFonts.inter(
                              fontSize: 11.5,
                              color: const Color(0xFFFFE8DC).withValues(alpha: 0.76),
                            ),
                          ),
                        ],
                      ),
                      const AuraIconCircle(
                        icon: Icons.receipt_outlined,
                        size: 36,
                        iconSize: 18,
                        isDark: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _buildReceiptRow(
                    'Subtotal',
                    currentOrder.subtotal > 0
                        ? '\$${currentOrder.subtotal.toStringAsFixed(2)} MXN'
                        : 'Incluido',
                    onDark: true,
                  ),
                  const SizedBox(height: 6),
                  _buildReceiptRow(
                    'Costo de Envío',
                    currentOrder.deliveryFee > 0
                        ? '\$${currentOrder.deliveryFee.toStringAsFixed(2)} MXN'
                        : 'Sin costo adicional',
                    onDark: true,
                  ),
                  const SizedBox(height: 6),
                  _buildReceiptRow(
                    'Método de Pago',
                    currentOrder.paymentMethod == 'online'
                        ? 'Pagado en Línea'
                        : 'Efectivo contra entrega',
                    onDark: true,
                  ),
                  const SizedBox(height: 10),
                  Divider(
                    color: Colors.white.withValues(alpha: 0.16),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Total a Pagar',
                        style: GoogleFonts.outfit(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        currentOrder.total > 0
                            ? '\$${currentOrder.total.toStringAsFixed(2)} MXN'
                            : 'Servicio incluido',
                        style: GoogleFonts.outfit(
                          fontSize: currentOrder.total > 0 ? 22 : 17,
                          fontWeight: FontWeight.w900,
                          color: currentOrder.total > 0
                              ? Colors.white
                              : const Color(0xFF6EE7B7),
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
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Proof of Delivery info or Deliver action button
            if (currentOrder.status == 'delivered') ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: RepartoColors.statusDeliveredBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: RepartoColors.statusDelivered.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.check_circle_outlined,
                      color: RepartoColors.statusDelivered,
                      size: 24,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            currentOrder.deliveredTime != null && currentOrder.deliveredTime!.isNotEmpty
                                ? 'Entregado a las ${currentOrder.deliveredTime}'
                                : 'Entrega completada',
                            style: GoogleFonts.outfit(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: RepartoColors.statusDelivered,
                            ),
                          ),
                          Text(
                            currentOrder.proofReceivedBy ??
                                'Recibido y validado exitosamente.',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: RepartoColors.statusDelivered,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (authProv.isCourier) ...[
              RepartoButton(
                label: 'Completar Entrega / Prueba Digital',
                icon: Icons.check_circle_outline,
                onPressed: () {
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (_) => ProofOfDeliverySheet(
                      order: currentOrder,
                      onConfirm: (sig, rec, photo) {
                        ordersProv.registerProofOfDelivery(
                          orderId: currentOrder.id,
                          signature: sig,
                          receivedBy: rec,
                          photoUrl: photo,
                        );
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            backgroundColor: RepartoColors.statusDelivered,
                            content: Text(
                                '¡Pedido #${currentOrder.id} entregado con éxito!'),
                          ),
                        );
                      },
                    ),
                  );
                },
                width: double.infinity,
              ),
            ] else ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: isDark ? RepartoColors.darkCardElevated : const Color(0xFFFAFAFA),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark ? RepartoColors.darkBorder : const Color(0xFFE5E5E5),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.lock_outline, size: 17, color: RepartoColors.primaryOrange),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Tu pedido está protegido en curso y no puede ser cancelado.',
                        style: GoogleFonts.inter(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: isDark ? RepartoColors.darkTextSecondary : const Color(0xFF262626),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  Widget _buildReceiptRow(String label, String value, {bool onDark = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 13,
            color: onDark
                ? const Color(0xFFFFE8DC).withValues(alpha: 0.78)
                : RepartoColors.darkTextSecondary,
          ),
        ),
        Text(
          value,
          style: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: onDark ? Colors.white : null,
          ),
        ),
      ],
    );
  }

  Widget _buildStatusStepper(OrderModel order, bool isDark) {
    const labels = ['Asignado', 'En Tienda', 'En Camino', '¡Ya Llegué!', 'Entregado'];
    final activeIndex = order.courierStepIndex.clamp(0, labels.length - 1);

    return Row(
      children: List.generate(labels.length * 2 - 1, (index) {
        if (index.isOdd) {
          final stepIndex = index ~/ 2;
          final isPast = stepIndex < activeIndex;
          return Expanded(
            child: Container(
              height: 2,
              color: isPast
                  ? (activeIndex >= 3 ? const Color(0xFF10B981) : RepartoColors.primaryRed)
                  : (isDark
                      ? RepartoColors.darkBorder
                      : RepartoColors.lightBorder),
            ),
          );
        }

        final stepIndex = index ~/ 2;
        final isPassed = stepIndex <= activeIndex;
        final activeColor = activeIndex >= 3 && stepIndex >= 3
            ? const Color(0xFF10B981)
            : RepartoColors.primaryRed;

        return Column(
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isPassed
                    ? activeColor
                    : (isDark
                        ? RepartoColors.darkCardElevated
                        : RepartoColors.lightCardElevated),
                border: Border.all(
                  color: isPassed
                      ? activeColor
                      : (isDark
                          ? RepartoColors.darkBorder
                          : RepartoColors.lightBorder),
                  width: 2,
                ),
              ),
              child: Center(
                child: isPassed
                    ? const Icon(Icons.check_outlined, size: 14, color: Colors.white)
                    : Text(
                        '${stepIndex + 1}',
                        style: GoogleFonts.outfit(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              labels[stepIndex],
              style: GoogleFonts.inter(
                fontSize: 10,
                fontWeight: isPassed ? FontWeight.w700 : FontWeight.w500,
                color: isPassed
                    ? activeColor
                    : (isDark
                        ? RepartoColors.darkTextMuted
                        : RepartoColors.lightTextMuted),
              ),
            ),
          ],
        );
      }),
    );
  }
}
