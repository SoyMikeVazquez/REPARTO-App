import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_colors.dart';
import '../../core/services/location_service.dart';
import '../../core/services/notification_service.dart';
import '../../core/services/storage_service.dart';
import '../../core/widgets/reparto_card.dart';
import '../../core/widgets/reparto_photo_thumbnail.dart';
import '../../models/courier_model.dart';
import '../../models/order_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/orders_provider.dart';
import '../../providers/route_provider.dart';
import '../../core/widgets/mapbox_delivery_map.dart';
import '../../core/widgets/rappi_incoming_order_alert.dart';
import '../../core/widgets/reparto_animations.dart';
import 'proof_of_delivery_sheet.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

/// Pantalla Principal del Repartidor
/// Réplica exacta de la interfaz minimalista moderna solicitada:
/// - Tab 0: Mapa en vivo con estado en línea/desconectado y radar de pedidos
/// - Tab 1: Tus Finanzas con resumen hero oscuro e historial de viajes
/// - Tab 2: Mi Perfil con información del conductor, vehículo y datos bancarios
/// - Tab 3: Botón de Cerrar Sesión
class CourierSingleScreen extends StatefulWidget {
  const CourierSingleScreen({super.key});

  @override
  State<CourierSingleScreen> createState() => _CourierSingleScreenState();
}

class _CourierSingleScreenState extends State<CourierSingleScreen> {
  int _currentTabIndex = 0; // 0: Mapa, 1: Finanzas, 2: Perfil
  String _selectedPeriod = 'Todo el tiempo';
  DateTimeRange? _customDateRange;
  Timer? _radarTimer;
  final Set<String> _collectedOrderIds = <String>{};
  int _recenterTrigger = 0;
  bool _isLocating = false;
  StreamSubscription<Position>? _positionSub;
  StreamSubscription<String?>? _notifTapSub;
  String? _cachedBrokerName;
  bool? _lastSyncedOnline;
  String? _lastSyncedBrokerId;
  String? _lastSyncedCourierId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final ordersProv = Provider.of<OrdersProvider>(context, listen: false);
      final routeProv = Provider.of<RouteProvider>(context, listen: false);

      final courierId = auth.courier.id.isNotEmpty
          ? auth.courier.id
          : (auth.user?.id ?? 'cb2242b7-d735-4d3f-9a9f-d1d07548799c');
      final cLat = auth.courier.currentLat;
      final cLng = auth.courier.currentLng;

      routeProv.setCourierPosition(cLat, cLng);
      ordersProv.updateCourierLocation(cLat, cLng, courierId: courierId);
      ordersProv.cacheCourierProfile(
        courierId: courierId,
        name: auth.courier.name,
        photoUrl: auth.courier.profilePhotoUrl,
      );
      await NotificationService.instance.init();
      await ordersProv.updateCourierSessionContext(
        isOnline: auth.isOnline,
        courierId: courierId,
        brokerId: auth.courier.brokerId,
      );
      _lastSyncedOnline = auth.isOnline;
      _lastSyncedBrokerId = auth.courier.brokerId;
      _lastSyncedCourierId = courierId;

      _notifTapSub?.cancel();
      _notifTapSub = NotificationService.instance.onNotificationTap.listen((payload) {
        if (!mounted) return;
        setState(() {
          _currentTabIndex = 0;
          _recenterTrigger++;
        });
      });

      ordersProv.fetchOrders(courierLat: cLat, courierLng: cLng, courierId: courierId);

      final alreadyExplained = StorageService.getLocationPermissionExplained();
      if (!alreadyExplained) {
        await _showLocationExplanationIfNeeded(onAccepted: () {
          _fetchAndSyncRealGps(recenter: true, showMessage: false);
          if (auth.isOnline) _startLocationTracking();
        });
      } else {
        await _fetchAndSyncRealGps(recenter: true, showMessage: false);
        if (auth.isOnline) _startLocationTracking();
      }
    });

    // Auto-detección en tiempo real de pedidos disponibles cada 5 segundos
    _radarTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) {
        final auth = Provider.of<AuthProvider>(context, listen: false);
        final ordersProv = Provider.of<OrdersProvider>(context, listen: false);
        final routeProv = Provider.of<RouteProvider>(context, listen: false);
        if (auth.isOnline) {
          ordersProv.fetchOrders(
            courierLat: routeProv.courierLat,
            courierLng: routeProv.courierLng,
            courierId: auth.courier.id,
            silent: true,
          );
        }
      }
    });
  }

  @override
  void dispose() {
    _radarTimer?.cancel();
    _positionSub?.cancel();
    _notifTapSub?.cancel();
    super.dispose();
  }

  Future<void> _fetchAndSyncRealGps({bool recenter = false, bool showMessage = false}) async {
    if (_isLocating) return;
    setState(() => _isLocating = true);

    try {
      final pos = await LocationService.getCurrentLocation();
      if (!mounted) return;

      if (pos != null) {
        final auth = Provider.of<AuthProvider>(context, listen: false);
        final ordersProv = Provider.of<OrdersProvider>(context, listen: false);
        final routeProv = Provider.of<RouteProvider>(context, listen: false);

        auth.updateCourierCoordinates(pos.latitude, pos.longitude);
        routeProv.setCourierPosition(pos.latitude, pos.longitude);

        final courierId = auth.courier.id.isNotEmpty
            ? auth.courier.id
            : (auth.user?.id ?? 'cb2242b7-d735-4d3f-9a9f-d1d07548799c');

        ordersProv.updateCourierLocation(pos.latitude, pos.longitude, courierId: courierId);
        await ordersProv.fetchOrders(
          courierLat: pos.latitude,
          courierLng: pos.longitude,
          courierId: courierId,
          silent: !showMessage,
        );

        if (recenter && mounted) {
          setState(() {
            _recenterTrigger++;
          });
        }

        if (showMessage && mounted) {
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              duration: const Duration(seconds: 2),
              backgroundColor: const Color(0xFF111111),
              content: Row(
                children: [
                  const Icon(Icons.gps_fixed_outlined, color: RepartoColors.primaryOrange, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Ubicación GPS real sincronizada (${pos.latitude.toStringAsFixed(4)}, ${pos.longitude.toStringAsFixed(4)})',
                      style: GoogleFonts.inter(fontSize: 13, color: Colors.white, fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
            ),
          );
        }
      } else {
        if (showMessage && mounted) {
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              duration: const Duration(seconds: 3),
              backgroundColor: const Color(0xFF111111),
              content: Row(
                children: [
                  const Icon(Icons.location_off_outlined, color: Color(0xFFEF4444), size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'No se pudo obtener la señal GPS real. Revisa los permisos de ubicación del dispositivo.',
                      style: GoogleFonts.inter(fontSize: 13, color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Error en _fetchAndSyncRealGps: $e');
    } finally {
      if (mounted) {
        setState(() => _isLocating = false);
      }
    }
  }

  void _startLocationTracking() {
    _positionSub?.cancel();
    try {
      _positionSub = LocationService.getPositionStream().listen((pos) {
        if (!mounted) return;
        final auth = Provider.of<AuthProvider>(context, listen: false);
        if (!auth.isOnline) return;

        final ordersProv = Provider.of<OrdersProvider>(context, listen: false);
        final routeProv = Provider.of<RouteProvider>(context, listen: false);

        auth.updateCourierCoordinates(pos.latitude, pos.longitude);
        routeProv.setCourierPosition(pos.latitude, pos.longitude);

        final courierId = auth.courier.id.isNotEmpty
            ? auth.courier.id
            : (auth.user?.id ?? 'cb2242b7-d735-4d3f-9a9f-d1d07548799c');

        ordersProv.updateCourierLocation(pos.latitude, pos.longitude, courierId: courierId);
      }, onError: (err) {
        debugPrint('Error en stream de ubicación GPS: $err');
      });
    } catch (e) {
      debugPrint('Error iniciando tracking GPS: $e');
    }
  }

  void _stopLocationTracking() {
    _positionSub?.cancel();
    _positionSub = null;
  }

  void _onTabTapped(int index) {
    if (index == 3) {
      _showLogoutDialog();
      return;
    }
    setState(() {
      _currentTabIndex = index;
    });
  }

  void _showLogoutDialog() {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          '¿Cerrar sesión?',
          style: GoogleFonts.outfit(fontWeight: FontWeight.w700),
        ),
        content: Text(
          '¿Estás seguro de que deseas salir de tu cuenta de repartidor?',
          style: GoogleFonts.inter(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Cancelar',
              style: GoogleFonts.inter(color: Colors.grey[600], fontWeight: FontWeight.w600),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFFDC2626),
              borderRadius: BorderRadius.circular(9999),
            ),
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
              ),
              onPressed: () async {
                Navigator.pop(ctx);
                await auth.logout();
              },
              child: Text(
                'Cerrar Sesión',
                style: GoogleFonts.inter(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showDeleteAccountDialog() {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.warning_amber_outlined, color: Color(0xFFDC2626), size: 26),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '¿Eliminar tu cuenta?',
                style: GoogleFonts.outfit(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        content: Text(
          'Esta acción es definitiva. Se eliminará tu registro de repartidor, se revocarán tus accesos y se borrarán tus datos conforme a las directrices de privacidad de Apple.',
          style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF525252)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Cancelar',
              style: GoogleFonts.inter(color: Colors.grey[600], fontWeight: FontWeight.w600),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFFDC2626),
              borderRadius: BorderRadius.circular(9999),
            ),
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
              ),
              onPressed: () async {
                Navigator.pop(ctx);
                await auth.deleteAccount();
              },
              child: Text(
                'Eliminar Cuenta',
                style: GoogleFonts.inter(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showLocationExplanationIfNeeded({VoidCallback? onAccepted}) async {
    final alreadyExplained = StorageService.getLocationPermissionExplained();
    if (alreadyExplained) {
      onAccepted?.call();
      return;
    }

    if (!mounted) return;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: RepartoColors.primaryRed.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.location_on_outlined, color: RepartoColors.primaryRed, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Uso de tu Ubicación',
                style: GoogleFonts.outfit(fontWeight: FontWeight.w800, fontSize: 18),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Para asignarte pedidos disponibles en un radio de hasta 5 km, trazar rutas directas y permitir al cliente dar seguimiento en vivo a su entrega, la aplicación necesita acceder a tu ubicación geográfica.',
              style: GoogleFonts.inter(fontSize: 14, height: 1.4, color: const Color(0xFF525252)),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF5F5F5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.security_outlined, size: 18, color: Color(0xFF16A34A)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Tus datos de ubicación únicamente se consultan y comparten mientras te mantengas en línea y en servicio activo.',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: const Color(0xFF262626),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          Container(
            decoration: BoxDecoration(
              color: RepartoColors.primaryRed,
              borderRadius: BorderRadius.circular(9999),
            ),
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
              onPressed: () async {
                Navigator.pop(ctx);
                await StorageService.saveLocationPermissionExplained(true);
                onAccepted?.call();
              },
              child: Text(
                'Entendido y Aceptar',
                style: GoogleFonts.inter(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _attemptCancelOrder(OrderModel order) {
    // Política de Negocio: Ningún pedido puede ser cancelado una vez generado o asignado
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.lock_outline, color: RepartoColors.primaryOrange, size: 24),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Pedido No Cancelable',
                style: GoogleFonts.outfit(fontWeight: FontWeight.w800, fontSize: 17),
              ),
            ),
          ],
        ),
        content: Text(
          'Por políticas de seguridad y garantía del servicio en Pídelo Seguro, ningún pedido puede ser cancelado una vez emitido o asignado.\n\nContinúa con los pasos de recolección y entrega, o comunícate con Soporte en caso de emergencia.',
          style: GoogleFonts.inter(fontSize: 14, height: 1.4, color: const Color(0xFF262626)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Entendido',
              style: GoogleFonts.inter(fontWeight: FontWeight.w600, color: const Color(0xFF737373)),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: RepartoColors.primaryOrange,
              borderRadius: BorderRadius.circular(9999),
            ),
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
              ),
              icon: const Icon(Icons.support_agent_outlined, size: 18),
              label: Text(
                'Contactar Soporte',
                style: GoogleFonts.inter(fontWeight: FontWeight.w700),
              ),
              onPressed: () {
                Navigator.pop(ctx);
                _makeCall('5519553555');
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showPeriodPicker() async {
    final options = [
      'Hoy',
      'Esta Semana',
      'Este Mes',
      'Todo el tiempo',
      'Personalizado',
    ];

    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Filtrar Finanzas e Historial',
              style: GoogleFonts.outfit(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF111111),
              ),
            ),
            const SizedBox(height: 8),
            ...options.map((opt) {
              final isCurrent = _selectedPeriod == opt;
              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  opt == 'Personalizado'
                      ? Icons.date_range_outlined
                      : Icons.calendar_today_outlined,
                  size: 18,
                  color: isCurrent ? RepartoColors.primaryRed : const Color(0xFF737373),
                ),
                title: Text(
                  opt,
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
                    color: isCurrent ? RepartoColors.primaryRed : const Color(0xFF171717),
                  ),
                ),
                trailing: isCurrent
                    ? const Icon(Icons.check_outlined, color: RepartoColors.primaryRed, size: 20)
                    : null,
                onTap: () => Navigator.pop(ctx, opt),
              );
            }),
          ],
        ),
      ),
    );

    if (selected != null) {
      if (selected == 'Personalizado') {
        if (!mounted) return;
        final now = DateTime.now();
        final pickedRange = await showDateRangePicker(
          context: context,
          firstDate: DateTime(now.year - 1),
          lastDate: DateTime(now.year + 1),
          initialDateRange: _customDateRange ??
              DateTimeRange(
                start: now.subtract(const Duration(days: 7)),
                end: now,
              ),
        );
        if (pickedRange != null) {
          setState(() {
            _selectedPeriod = 'Personalizado';
            _customDateRange = pickedRange;
          });
        }
      } else {
        setState(() {
          _selectedPeriod = selected;
        });
      }
    }
  }

  Future<void> _claimOrder(OrderModel order) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final ordersProv = Provider.of<OrdersProvider>(context, listen: false);
    final courierId = auth.courier.id.isNotEmpty
        ? auth.courier.id
        : (auth.user?.id ?? 'cb2242b7-d735-4d3f-9a9f-d1d07548799c');

    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        backgroundColor: const Color(0xFF1F1F1F),
        content: Text(
          'Reclamando pedido #${order.id}...',
          style: GoogleFonts.inter(fontWeight: FontWeight.w600, color: Colors.white),
        ),
      ),
    );

    final success = await ordersProv.claimOrder(
      orderId: order.id,
      courierId: courierId,
    );

    if (mounted) {
      messenger.hideCurrentSnackBar();
      if (success) {
        messenger.showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF10B981),
            content: Text(
              '¡Pedido #${order.id} reclamado! En ruta hacia ${order.branchName}.',
              style: GoogleFonts.inter(fontWeight: FontWeight.w600),
            ),
          ),
        );
      } else {
        messenger.showSnackBar(
          const SnackBar(
            backgroundColor: Color(0xFFEF4444),
            content: Text('No fue posible reclamar el pedido. Intenta nuevamente.'),
          ),
        );
      }
    }
  }

  void _openProofOfDelivery(OrderModel order) {
    final ordersProv = Provider.of<OrdersProvider>(context, listen: false);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ProofOfDeliverySheet(
        order: order,
        onConfirm: (signature, receivedBy, photoUrl) async {
          final success = await ordersProv.registerProofOfDelivery(
            orderId: order.id,
            signature: signature,
            receivedBy: receivedBy,
            photoUrl: photoUrl,
          );
          if (mounted && success) {
            setState(() {
              _collectedOrderIds.remove(order.id);
            });
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                backgroundColor: Color(0xFF10B981),
                content: Text('¡Entrega completada exitosamente!'),
              ),
            );
          }
        },
      ),
    );
  }

  Future<void> _makeCall(String phone) async {
    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  Future<void> _openWhatsApp(String phone) async {
    final cleanDigits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    final fullNumber = cleanDigits.length == 10 ? '52$cleanDigits' : cleanDigits;
    final uri = Uri.parse('https://wa.me/$fullNumber');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _openExternalMap(double lat, double lng, {String? title}) async {
    _showNavigationChooser(
      lat: lat,
      lng: lng,
      destinationName: title ?? 'Ubicación seleccionada',
    );
  }

  Future<void> _launchNavigationApp(String app, double lat, double lng) async {
    Uri primaryUri;
    Uri fallbackUri;

    if (app == 'waze') {
      primaryUri = Uri.parse('waze://?ll=$lat,$lng&navigate=yes');
      fallbackUri = Uri.parse('https://waze.com/ul?ll=$lat,$lng&navigate=yes');
    } else if (app == 'apple') {
      primaryUri = Uri.parse('maps://?daddr=$lat,$lng&dirflg=d');
      fallbackUri = Uri.parse('https://maps.apple.com/?daddr=$lat,$lng&dirflg=d');
    } else {
      // Google Maps
      primaryUri = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=driving');
      fallbackUri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng');
    }

    try {
      if (await canLaunchUrl(primaryUri)) {
        await launchUrl(primaryUri, mode: LaunchMode.externalApplication);
        return;
      }
    } catch (_) {}

    try {
      if (await canLaunchUrl(fallbackUri)) {
        await launchUrl(fallbackUri, mode: LaunchMode.externalApplication);
        return;
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No fue posible abrir la app de mapas: $e')),
        );
      }
    }
  }

  void _showNavigationChooser({
    required double lat,
    required double lng,
    required String destinationName,
  }) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Pill handle
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFD4D4D4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const AuraIconCircle(
                    icon: Icons.navigation_outlined,
                    size: 40,
                    iconSize: 20,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Abrir ruta de navegación',
                          style: GoogleFonts.outfit(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF111111),
                          ),
                        ),
                        Text(
                          destinationName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            color: const Color(0xFF737373),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // 1. Google Maps
              _buildNavAppOption(
                icon: Icons.map_outlined,
                iconColor: const Color(0xFFF7340C),
                badgeColor: const Color(0x1AF7340C),
                title: 'Google Maps',
                subtitle: 'Ruta con tráfico en vivo y vista satélite',
                onTap: () {
                  Navigator.pop(ctx);
                  _launchNavigationApp('google', lat, lng);
                },
              ),
              const SizedBox(height: 10),

              // 2. Waze
              _buildNavAppOption(
                icon: Icons.near_me_outlined,
                iconColor: const Color(0xFF10B981),
                badgeColor: const Color(0x1A10B981),
                title: 'Waze',
                subtitle: 'Alertas viales comunitarias y atajos en tiempo real',
                onTap: () {
                  Navigator.pop(ctx);
                  _launchNavigationApp('waze', lat, lng);
                },
              ),
              const SizedBox(height: 10),

              // 3. Apple Maps
              _buildNavAppOption(
                icon: Icons.apple_outlined,
                iconColor: const Color(0xFF111111),
                badgeColor: const Color(0xFFF5F5F5),
                title: 'Apple Maps',
                subtitle: 'Navegación guiada en dispositivos Apple',
                onTap: () {
                  Navigator.pop(ctx);
                  _launchNavigationApp('apple', lat, lng);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildNavAppOption({
    required IconData icon,
    required Color iconColor,
    required Color badgeColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE5E5E5), width: 1.2),
        ),
        child: Row(
          children: [
            AuraIconCircle(
              icon: icon,
              size: 42,
              iconSize: 20,
              customColor: iconColor,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF111111),
                    ),
                  ),
                  Text(
                    subtitle,
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      color: const Color(0xFF737373),
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_outlined,
              color: Color(0xFFA3A3A3),
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    final ordersProv = Provider.of<OrdersProvider>(context);
    final routeProv = Provider.of<RouteProvider>(context);
    final isOnline = auth.isOnline;
    final incomingOrder = ordersProv.incomingAlertOrder;
    final activeOrder = ordersProv.activeOrder;
    final showIncomingAlert = isOnline &&
        incomingOrder != null &&
        activeOrder == null;

    final effectiveCourierId = auth.courier.id.isNotEmpty
        ? auth.courier.id
        : (auth.user?.id ?? 'cb2242b7-d735-4d3f-9a9f-d1d07548799c');

    if (_lastSyncedOnline != isOnline ||
        _lastSyncedBrokerId != auth.courier.brokerId ||
        _lastSyncedCourierId != effectiveCourierId) {
      _lastSyncedOnline = isOnline;
      _lastSyncedBrokerId = auth.courier.brokerId;
      _lastSyncedCourierId = effectiveCourierId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ordersProv.updateCourierSessionContext(
          isOnline: isOnline,
          courierId: effectiveCourierId,
          brokerId: auth.courier.brokerId,
        );
      });
    }

    // Detener tracking de GPS si el estado está desconectado
    if (!isOnline && _positionSub != null) {
      _stopLocationTracking();
    }

    // Notificar al repartidor si fue desactivado automáticamente tras 15 minutos fuera de la app
    if (auth.wasAutoDeactivated) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        auth.acknowledgeAutoDeactivation();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.timer_off_outlined, color: Colors.white, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Te has desactivado automáticamente tras 15 minutos fuera de la aplicación.',
                    style: GoogleFonts.outfit(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
            backgroundColor: const Color(0xFF171717),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            duration: const Duration(seconds: 5),
          ),
        );
      });
    }

    return Scaffold(
      backgroundColor: RepartoColors.lightBg,
      body: Stack(
        children: [
          // ==========================================
          // CONTENIDO DE LA PESTAÑA ACTIVA
          // ==========================================
          IndexedStack(
            index: _currentTabIndex,
            children: [
              _buildMapScreen(),
              _buildFinancesScreen(),
              _buildProfileScreen(),
            ],
          ),

          // ==========================================
          // NOTIFICACIÓN PERMANENTE DE PEDIDO ACTIVO
          // ==========================================
          if (activeOrder != null)
            _buildPermanentOrderNotificationBanner(
              activeOrder,
              topPadding: MediaQuery.of(context).padding.top,
            ),

          // ==========================================
          // BARRA DE NAVEGACIÓN FLOTANTE (CÁPSULA)
          // ==========================================
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _buildFloatingBottomBar(),
          ),

          // ==========================================
          // ALERTA EMERGENTE INTERACTIVA ESTILO RAPPI
          // ==========================================
          if (showIncomingAlert)
            Positioned.fill(
              child: RappiIncomingOrderAlert(
                order: incomingOrder,
                courierLat: routeProv.courierLat,
                courierLng: routeProv.courierLng,
                onAccept: () {
                  setState(() {
                    _currentTabIndex = 0; // Regresar inmediatamente al mapa
                  });
                  _claimOrder(incomingOrder);
                },
                onDismiss: () {
                  ordersProv.dismissIncomingAlert(permanently: true);
                },
              ),
            ),
        ],
      ),
    );
  }

  // =========================================================================
  // 1. PANTALLA DE MAPA (Moderna minimalista)
  // =========================================================================
  Widget _buildMapScreen() {
    final auth = Provider.of<AuthProvider>(context);
    final routeProv = Provider.of<RouteProvider>(context);
    final ordersProv = Provider.of<OrdersProvider>(context);
    final isOnline = auth.isOnline;
    final topPadding = MediaQuery.of(context).padding.top;
    final activeOrder = ordersProv.activeOrder;
    final nearbyOrders = ordersProv.nearbyPendingOrders;

    final showHorizontalList = isOnline && activeOrder == null && nearbyOrders.isNotEmpty;

    return Stack(
      children: [
        // Mapa Mapbox Fullscreen en Modo Oscuro con Marcador Repartidor
        Positioned.fill(
          child: MapboxDeliveryMap(
            courierLat: routeProv.courierLat,
            courierLng: routeProv.courierLng,
            activeOrder: activeOrder,
            nearbyOrders: isOnline ? nearbyOrders : const [],
            isPackageReceived: activeOrder != null &&
                (_collectedOrderIds.contains(activeOrder.id) ||
                    activeOrder.courierStepIndex >= 2),
            isFullScreen: true,
            showOverlays: false,
            forceDark: true,
            recenterTrigger: _recenterTrigger,
            onSelectOrder: (ord) => _claimOrder(ord),
          ),
        ),

        // Barra Flotante Superior: [Desconectado / En línea] [Switch] — Dark Obsidian Blur
        Positioned(
          top: topPadding + 10,
          left: 16,
          right: 16,
          child: GlassContainer(
            useOwnLayer: true,
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            shape: const LiquidRoundedSuperellipse(borderRadius: 9999),
            settings: const LiquidGlassSettings(
              thickness: 22,
              blur: 18,
              glassColor: Color(0xD4121212),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    AuraIconCircle(
                      icon: isOnline ? Icons.sensors_outlined : Icons.wifi_off_outlined,
                      size: 32,
                      iconSize: 17,
                      isDark: true,
                      isActive: isOnline,
                    ),
                    const SizedBox(width: 12),
                    Text(
                      isOnline ? 'En línea' : 'Desconectado',
                      style: GoogleFonts.outfit(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
                CupertinoSwitch(
                  value: isOnline,
                  activeTrackColor: RepartoColors.primaryOrange,
                  onChanged: (val) {
                    final cid = auth.courier.id.isNotEmpty
                        ? auth.courier.id
                        : (auth.user?.id ?? 'cb2242b7-d735-4d3f-9a9f-d1d07548799c');
                    if (val) {
                      _showLocationExplanationIfNeeded(onAccepted: () {
                        auth.setOnlineStatus(true);
                        ordersProv.updateCourierSessionContext(
                          isOnline: true,
                          courierId: cid,
                          brokerId: auth.courier.brokerId,
                        );
                        _fetchAndSyncRealGps(showMessage: true);
                        _startLocationTracking();
                      });
                    } else {
                      auth.setOnlineStatus(false);
                      ordersProv.updateCourierSessionContext(
                        isOnline: false,
                        courierId: cid,
                        brokerId: auth.courier.brokerId,
                      );
                      _stopLocationTracking();
                    }
                  },
                ),
              ],
            ),
          ),
        ),

        // Botón Circular Flotante de Recargar Pedidos (Top Right)
        Positioned(
          top: topPadding + 74,
          right: 16,
          child: GlassContainer(
            useOwnLayer: true,
            width: 46,
            height: 46,
            shape: const LiquidOval(),
            settings: const LiquidGlassSettings(
              thickness: 20,
              blur: 16,
              glassColor: Color(0xD4121212),
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () {
                  _fetchAndSyncRealGps(recenter: false, showMessage: true);
                },
                child: const Center(
                  child: Icon(
                    Icons.refresh_outlined,
                    size: 22,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ),

        // Botón Circular Flotante de Mi Ubicación GPS (Top Right, debajo de Recargar)
        Positioned(
          top: topPadding + 128,
          right: 16,
          child: GlassContainer(
            useOwnLayer: true,
            width: 46,
            height: 46,
            shape: const LiquidOval(),
            settings: const LiquidGlassSettings(
              thickness: 20,
              blur: 16,
              glassColor: Color(0xD4121212),
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () {
                  _fetchAndSyncRealGps(recenter: true, showMessage: true);
                },
                child: Center(
                  child: _isLocating
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(
                          Icons.my_location_outlined,
                          size: 22,
                          color: Colors.white,
                        ),
                ),
              ),
            ),
          ),
        ),

        // Tarjeta o Carrusel Horizontal Inferior sobre el mapa
        if (showHorizontalList)
          Positioned(
            left: 0,
            right: 0,
            bottom: 96,
            child: _buildHorizontalPendingOrders(
              nearbyOrders,
              routeProv.courierLat,
              routeProv.courierLng,
            ),
          )
        else
          Positioned(
            left: 16,
            right: 16,
            bottom: 104,
            child: _buildBottomMapCard(
              isOnline: isOnline,
              activeOrder: activeOrder,
              courierLat: routeProv.courierLat,
              courierLng: routeProv.courierLng,
            ),
          ),
      ],
    );
  }

  Widget _buildBottomMapCard({
    required bool isOnline,
    required OrderModel? activeOrder,
    required double courierLat,
    required double courierLng,
  }) {
    // CASO 1: Desconectado — Container Blur con Negro
    if (!isOnline) {
      return GlassContainer(
        useOwnLayer: true,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
        shape: const LiquidRoundedSuperellipse(borderRadius: 24),
        settings: const LiquidGlassSettings(
          thickness: 24,
          blur: 18,
          glassColor: Color(0xD8121212),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AuraIconCircle(
              icon: Icons.nightlight_outlined,
              size: 54,
              iconSize: 28,
              isDark: true,
              customColor: RepartoColors.primaryOrange,
            ),
            const SizedBox(height: 14),
            Text(
              'Estás desconectado',
              style: GoogleFonts.outfit(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Ponte en línea para recibir solicitudes de viaje cercanas.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 13,
                color: const Color(0xFFD4D4D4),
              ),
            ),
          ],
        ),
      );
    }

    // CASO 2: En línea con Entrega en Curso
    if (activeOrder != null) {
      return _buildActiveOrderCard(activeOrder, courierLat, courierLng);
    }

    // CASO 3: En línea pero buscando pedidos (Radar activo) — Container Blur con Negro
    return GlassContainer(
      useOwnLayer: true,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
      shape: const LiquidRoundedSuperellipse(borderRadius: 24),
      settings: const LiquidGlassSettings(
        thickness: 24,
        blur: 18,
        glassColor: Color(0xD8121212),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AuraIconCircle(
            icon: Icons.radar_outlined,
            size: 54,
            iconSize: 28,
            isDark: true,
            isActive: true,
          ),
          const SizedBox(height: 14),
          Text(
            'Estás en línea • Radar en Vivo',
            style: GoogleFonts.outfit(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Escuchando en tiempo real nuevos servicios de tiendas afiliadas...',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 13,
              color: const Color(0xFFD4D4D4),
            ),
          ),
        ],
      ),
    );
  }

  /// Horizontal ListView con scroll lateral para pedidos pendientes dentro de 5 km
  Widget _buildHorizontalPendingOrders(
    List<OrderModel> orders,
    double courierLat,
    double courierLng,
  ) {
    final screenWidth = MediaQuery.of(context).size.width;
    final cardWidth = (screenWidth * 0.85).clamp(300.0, 360.0);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xDD121212),
                  borderRadius: BorderRadius.circular(9999),
                  border: Border.all(color: Colors.white24, width: 0.8),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.sensors_outlined, size: 14, color: RepartoColors.primaryOrange),
                    const SizedBox(width: 6),
                    Text(
                      'EN TIEMPO REAL • ${orders.length} servicio${orders.length > 1 ? 's' : ''} nuevo${orders.length > 1 ? 's' : ''}',
                      style: GoogleFonts.outfit(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xBA121212),
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.swipe_outlined, size: 12, color: Colors.white70),
                    const SizedBox(width: 4),
                    Text(
                      'Desliza',
                      style: GoogleFonts.inter(fontSize: 11, color: Colors.white70, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 196,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: orders.length,
            itemBuilder: (context, index) {
              final order = orders[index];
              final distKm = order.distanceToBranch(courierLat, courierLng);
              final isRealtimeNew = Provider.of<OrdersProvider>(context, listen: false).isLiveArrival(order.id) ||
                  order.isRecentArrival;

              return Container(
                width: cardWidth,
                margin: EdgeInsets.only(right: index == orders.length - 1 ? 0 : 12),
                child: GlassContainer(
                  useOwnLayer: true,
                  padding: const EdgeInsets.all(16),
                  shape: const LiquidRoundedSuperellipse(borderRadius: 24),
                  settings: const LiquidGlassSettings(
                    thickness: 24,
                    blur: 18,
                    glassColor: Color(0xDE121212),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Encabezado: Sucursal, En Vivo y Comisión
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                const AuraIconCircle(
                                  icon: Icons.storefront_outlined,
                                  size: 32,
                                  iconSize: 16,
                                  isDark: true,
                                  isActive: true,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        order.branchName,
                                        style: GoogleFonts.outfit(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.white,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Text(
                                        isRealtimeNew
                                            ? '● En vivo • ${order.arrivalElapsedLabel}'
                                            : order.arrivalElapsedLabel,
                                        style: GoogleFonts.inter(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: isRealtimeNew
                                              ? RepartoColors.primaryOrange
                                              : const Color(0xFFA3A3A3),
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981).withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(9999),
                              border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.4)),
                            ),
                            child: Text(
                              '+\$${order.deliveryFee.toStringAsFixed(0)} comisión',
                              style: GoogleFonts.outfit(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: const Color(0xFF34D399),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),

                      // Distancia y Domicilio de Entrega
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(9999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.near_me_outlined, size: 11, color: RepartoColors.primaryRed),
                                const SizedBox(width: 3),
                                Text(
                                  '${distKm.toStringAsFixed(1)} km',
                                  style: GoogleFonts.inter(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Entrega: ${order.deliveryAddress}',
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                color: const Color(0xFFD4D4D4),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),

                      // Resumen de artículos
                      Text(
                        order.itemsSummary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          color: const Color(0xFFA3A3A3),
                        ),
                      ),
                      const Spacer(),

                      // Botón Aceptar Entrega
                      Container(
                        width: double.infinity,
                        height: 42,
                        decoration: BoxDecoration(
                          color: RepartoColors.primaryRed,
                          borderRadius: BorderRadius.circular(9999),
                          boxShadow: [
                            BoxShadow(
                              color: RepartoColors.primaryRed.withValues(alpha: 0.28),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            surfaceTintColor: Colors.transparent,
                            foregroundColor: Colors.white,
                            shape: const StadiumBorder(),
                            elevation: 0,
                          ),
                          icon: const Icon(Icons.check_circle_outline, size: 17),
                          label: Text(
                            'Aceptar Entrega',
                            style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 13),
                          ),
                          onPressed: () => _claimOrder(order),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  /// Tarjeta de pedido en curso con pasos manuales del repartidor visibles en vivo al cliente
  Widget _buildActiveOrderCard(
    OrderModel activeOrder,
    double courierLat,
    double courierLng,
  ) {
    final courier = Provider.of<AuthProvider>(context).courier;
    final stepIdx = activeOrder.courierStepIndex;
    final isPackageReceived = _collectedOrderIds.contains(activeOrder.id) || stepIdx >= 2;
    final distToCustomer = activeOrder.distanceToCustomer(courierLat, courierLng);
    final distToBranch = activeOrder.distanceToBranch(courierLat, courierLng);

    final String stepBadgeLabel;
    final IconData stepIcon;
    if (stepIdx >= 3) {
      stepBadgeLabel = 'PASO 4: ¡YA LLEGASTE AL CLIENTE!';
      stepIcon = Icons.location_on_outlined;
    } else if (stepIdx == 2 || _collectedOrderIds.contains(activeOrder.id)) {
      stepBadgeLabel = 'PASO 3: EN CAMINO AL CLIENTE';
      stepIcon = Icons.local_shipping_outlined;
    } else if (stepIdx == 1) {
      stepBadgeLabel = 'PASO 2: RECOLECTANDO EN TIENDA';
      stepIcon = Icons.inventory_2_outlined;
    } else {
      stepBadgeLabel = 'PASO 1: DIRÍGETE A LA TIENDA';
      stepIcon = Icons.store_outlined;
    }

    return GlassContainer(
      useOwnLayer: true,
      padding: const EdgeInsets.all(18),
      shape: const LiquidRoundedSuperellipse(borderRadius: 24),
      settings: const LiquidGlassSettings(
        thickness: 24,
        blur: 18,
        glassColor: Color(0xE0121212),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Encabezado con Avatar, Paso y Distancia
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RepartoCourierAvatar(
                      name: courier.name.isNotEmpty ? courier.name : 'Repartidor',
                      photoUrl: courier.profilePhotoUrl,
                      size: 26,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(9999),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.16),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              stepIcon,
                              size: 14,
                              color: RepartoColors.primaryOrange,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                stepBadgeLabel,
                                style: GoogleFonts.outfit(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.near_me_outlined, size: 12, color: Colors.white70),
                    const SizedBox(width: 3),
                    Text(
                      isPackageReceived
                          ? '${distToCustomer.toStringAsFixed(1)} km restante'
                          : '${distToBranch.toStringAsFixed(1)} km a tienda',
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
          const SizedBox(height: 12),

          // 2. Destino inmediato: Nombre y Dirección
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AuraIconCircle(
                icon: isPackageReceived ? Icons.person_pin_circle_outlined : Icons.storefront_outlined,
                size: 36,
                iconSize: 18,
                isDark: true,
                isActive: true,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isPackageReceived
                          ? 'Cliente: ${activeOrder.customerName}'
                          : 'Sucursal: ${activeOrder.branchName}',
                      style: GoogleFonts.outfit(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isPackageReceived ? activeOrder.deliveryAddress : activeOrder.branchAddress,
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: const Color(0xFFD4D4D4),
                        height: 1.3,
                      ),
                    ),
                    if (isPackageReceived &&
                        activeOrder.deliveryNotes != null &&
                        activeOrder.deliveryNotes!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Notas: ${activeOrder.deliveryNotes}',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontStyle: FontStyle.italic,
                          color: const Color(0xFFFBBF24),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // 3. Indicador de Cobro y Artículos
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(9999),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.12),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(
                      activeOrder.isPaid ? Icons.check_circle_outlined : Icons.payments_outlined,
                      size: 16,
                      color: activeOrder.isPaid ? const Color(0xFF34D399) : RepartoColors.primaryOrange,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      activeOrder.isPaid
                          ? 'Pagado en Línea (No cobrar)'
                          : 'Cobrar: \$${activeOrder.total.toStringAsFixed(2)} MXN',
                      style: GoogleFonts.outfit(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
                Text(
                  '+\$${activeOrder.deliveryFee.toStringAsFixed(0)} Ganancia',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF34D399),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),

          // Resumen de artículos
          Text(
            'Artículos: ${activeOrder.itemsSummary}',
            style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFFD4D4D4)),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 12),

          // 4. Botones de Navegación GPS, Llamada y WhatsApp
          Row(
            children: [
              // Botón GPS Navegación
              Expanded(
                flex: 3,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(9999),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
                  ),
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      surfaceTintColor: Colors.transparent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: const StadiumBorder(),
                      elevation: 0,
                    ),
                    icon: const Icon(Icons.navigation_outlined, size: 15),
                    label: Text(
                      isPackageReceived ? 'GPS Cliente' : 'GPS Sucursal',
                      style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 12),
                    ),
                    onPressed: () {
                      final destLat = isPackageReceived ? activeOrder.lat : activeOrder.branchLat;
                      final destLng = isPackageReceived ? activeOrder.lng : activeOrder.branchLng;
                      final destTitle = isPackageReceived
                          ? 'Cliente: ${activeOrder.deliveryAddress}'
                          : 'Sucursal: ${activeOrder.branchAddress}';
                      _openExternalMap(
                        destLat,
                        destLng,
                        title: destTitle,
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // Botón Teléfono
              Container(
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: IconButton(
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    surfaceTintColor: Colors.transparent,
                    shape: const CircleBorder(),
                    padding: const EdgeInsets.all(10),
                  ),
                  icon: const Icon(Icons.phone_outlined, size: 18, color: Colors.white),
                  tooltip: 'Llamar',
                  onPressed: () => _makeCall(activeOrder.customerPhone),
                ),
              ),
              const SizedBox(width: 8),

              // Botón WhatsApp
              Container(
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: IconButton(
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    surfaceTintColor: Colors.transparent,
                    shape: const CircleBorder(),
                    padding: const EdgeInsets.all(10),
                  ),
                  icon: const Icon(Icons.chat_outlined, size: 18, color: Colors.white),
                  tooltip: 'Enviar WhatsApp',
                  onPressed: () => _openWhatsApp(activeOrder.customerPhone),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _buildCourierStepProgressStrip(stepIdx),
          const SizedBox(height: 10),

          // 5. Botón de Acción Manual Progresivo para que el cliente vea el avance en tiempo real
          _buildManualStepActionButton(activeOrder, stepIdx),
          const SizedBox(height: 8),

          // 6. Indicador de Protección (Los pedidos no pueden cancelarse)
          Center(
            child: InkWell(
              borderRadius: BorderRadius.circular(9999),
              onTap: () => _attemptCancelOrder(activeOrder),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(9999),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.lock_outline, size: 12, color: Color(0xFFD4D4D4)),
                    const SizedBox(width: 6),
                    Text(
                      'Pedido protegido • No cancelable',
                      style: GoogleFonts.inter(
                        fontWeight: FontWeight.w600,
                        fontSize: 11,
                        color: const Color(0xFFD4D4D4),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCourierStepProgressStrip(int currentStep) {
    const labels = ['Asignado', 'En Tienda', 'En Camino', '¡Ya Llegué!'];
    return Row(
      children: List.generate(labels.length, (i) {
        final isReached = currentStep >= i;
        final isCurrent = currentStep == i;
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: i == labels.length - 1 ? 0 : 4),
            child: Column(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  height: 4,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(9999),
                    color: isReached
                        ? (currentStep >= 3 && i == 3
                            ? const Color(0xFF10B981)
                            : RepartoColors.primaryOrange)
                        : Colors.white.withValues(alpha: 0.18),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  labels[i],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 9.5,
                    fontWeight: isCurrent ? FontWeight.w800 : FontWeight.w500,
                    color: isReached ? Colors.white : const Color(0xFFA3A3A3),
                  ),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }

  Widget _buildManualStepActionButton(OrderModel activeOrder, int stepIdx) {
    final effectiveStep = _collectedOrderIds.contains(activeOrder.id) && stepIdx < 2
        ? 2
        : stepIdx;

    if (effectiveStep == 0) {
      return Container(
        width: double.infinity,
        height: 44,
        decoration: BoxDecoration(
          color: RepartoColors.primaryOrange,
          borderRadius: BorderRadius.circular(9999),
        ),
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            foregroundColor: Colors.white,
            shape: const StadiumBorder(),
            elevation: 0,
          ),
          icon: const Icon(Icons.storefront_outlined, size: 18),
          label: Text(
            '1. Llegué a la Tienda (Recolectando)',
            style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 13),
          ),
          onPressed: () async {
            final ordersProv = Provider.of<OrdersProvider>(context, listen: false);
            await ordersProv.updateStatus(activeOrder.id, 'picking_up');
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                backgroundColor: Color(0xFFF7340C),
                content: Text('Estatus actualizado: Recolectando en tienda (visible para el cliente).'),
              ),
            );
          },
        ),
      );
    }

    if (effectiveStep == 1) {
      return Container(
        width: double.infinity,
        height: 44,
        decoration: BoxDecoration(
          color: RepartoColors.primaryOrange,
          borderRadius: BorderRadius.circular(9999),
        ),
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            foregroundColor: Colors.white,
            shape: const StadiumBorder(),
            elevation: 0,
          ),
          icon: const Icon(Icons.inventory_2_outlined, size: 18),
          label: Text(
            '2. Confirmar Paquete Recibido • En Camino',
            style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 13),
          ),
          onPressed: () async {
            setState(() {
              _collectedOrderIds.add(activeOrder.id);
            });
            final ordersProv = Provider.of<OrdersProvider>(context, listen: false);
            ordersProv.setPackageCollectedState(true);
            await ordersProv.updateStatus(activeOrder.id, 'in_route');
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                backgroundColor: Color(0xFF10B981),
                content: Text('¡Paquete recogido! El cliente ya te ve en camino.'),
              ),
            );
          },
        ),
      );
    }

    if (effectiveStep == 2) {
      return Container(
        width: double.infinity,
        height: 44,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [
              RepartoColors.primaryOrangeGradientStart,
              RepartoColors.primaryOrange,
            ],
          ),
          borderRadius: BorderRadius.circular(9999),
        ),
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            foregroundColor: Colors.white,
            shape: const StadiumBorder(),
            elevation: 0,
          ),
          icon: const Icon(Icons.notifications_active_outlined, size: 18),
          label: Text(
            '3. Avisar al Cliente: ¡Ya Llegué!',
            style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 13),
          ),
          onPressed: () async {
            final ordersProv = Provider.of<OrdersProvider>(context, listen: false);
            await ordersProv.updateStatus(activeOrder.id, 'arrived');
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                backgroundColor: const Color(0xFF10B981),
                content: Text(
                  activeOrder.customerEmail != null
                      ? '¡Cliente notificado de tu llegada por app y correo!'
                      : '¡Cliente notificado: el pedido ya llegó al punto de entrega!',
                ),
              ),
            );
          },
        ),
      );
    }

    return Container(
      width: double.infinity,
      height: 44,
      decoration: BoxDecoration(
        color: const Color(0xFF10B981),
        borderRadius: BorderRadius.circular(9999),
      ),
      child: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          foregroundColor: Colors.white,
          shape: const StadiumBorder(),
          elevation: 0,
        ),
        icon: const Icon(Icons.assignment_turned_in_outlined, size: 18),
        label: Text(
          '4. Completar Entrega (Firma y Foto)',
          style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 13),
        ),
        onPressed: () => _openProofOfDelivery(activeOrder),
      ),
    );
  }

  // =========================================================================
  // 2. PANTALLA DE FINANZAS (Dinámica con filtro de periodos)
  // =========================================================================
  Widget _buildFinancesScreen() {
    final auth = Provider.of<AuthProvider>(context);
    final ordersProv = Provider.of<OrdersProvider>(context);
    final courier = auth.courier;

    final now = DateTime.now();

    // ID del repartidor actual autenticado
    final effectiveCourierId = courier.id.isNotEmpty
        ? courier.id
        : (auth.user?.id ?? 'cb2242b7-d735-4d3f-9a9f-d1d07548799c');

    // Obtener pedidos entregados exclusivamente por este repartidor
    final allDelivered = ordersProv.orders.where((o) {
      final s = o.status.toLowerCase();
      final isDelivered = s == 'delivered' || s == 'entregado' || s == 'entregada';
      if (!isDelivered) return false;

      // Filtrar únicamente los viajes de este repartidor autenticado
      final matchesCourier = o.courierId == effectiveCourierId ||
          (courier.id.isNotEmpty && o.courierId == courier.id) ||
          (auth.user?.id != null && o.courierId == auth.user!.id);

      return matchesCourier;
    }).toList();

    // Filtrar por periodo seleccionado
    final filteredOrders = allDelivered.where((o) {
      switch (_selectedPeriod) {
        case 'Hoy':
          return o.createdAt.year == now.year &&
              o.createdAt.month == now.month &&
              o.createdAt.day == now.day;
        case 'Esta Semana':
          final startOfWeek = DateTime(now.year, now.month, now.day)
              .subtract(Duration(days: now.weekday - 1));
          return o.createdAt.isAfter(startOfWeek.subtract(const Duration(seconds: 1)));
        case 'Este Mes':
          return o.createdAt.year == now.year && o.createdAt.month == now.month;
        case 'Personalizado':
          if (_customDateRange != null) {
            final s = DateTime(_customDateRange!.start.year, _customDateRange!.start.month, _customDateRange!.start.day);
            final e = DateTime(_customDateRange!.end.year, _customDateRange!.end.month, _customDateRange!.end.day, 23, 59, 59);
            return o.createdAt.isAfter(s.subtract(const Duration(seconds: 1))) &&
                   o.createdAt.isBefore(e.add(const Duration(seconds: 1)));
          }
          return true;
        case 'Todo el tiempo':
        default:
          return true;
      }
    }).toList();

    double totalShipping = 0.0;
    double courierEarnings = 0.0;
    for (final o in filteredOrders) {
      final shipping = o.shippingCost > 0
          ? o.shippingCost
          : (o.deliveryFee > 0 ? o.deliveryFee : 65.0);
      final earnings = o.deliveryFee > 0 ? o.deliveryFee : shipping;
      totalShipping += shipping;
      courierEarnings += earnings;
    }

    String periodDisplay = _selectedPeriod;
    if (_selectedPeriod == 'Personalizado' && _customDateRange != null) {
      periodDisplay = '${DateFormat('dd/MM/yyyy').format(_customDateRange!.start)} - ${DateFormat('dd/MM/yyyy').format(_customDateRange!.end)}';
    }

    final tripsCount = filteredOrders.length;

    // Cálculo dinámico del próximo corte semanal (próximo domingo al final del día)
    final daysUntilSunday = (DateTime.sunday - now.weekday) % 7;
    final nextCutoffDate = now.add(Duration(days: daysUntilSunday == 0 ? 7 : daysUntilSunday));
    final nextCutoffFormatted = DateFormat('dd/MM/yyyy').format(nextCutoffDate);

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          ordersProv.activeOrder != null ? 180 : 115,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Título Centrado con animación de entrada
            FadeSlideEntrance(
              delay: const Duration(milliseconds: 30),
              child: Center(
                child: Text(
                  'Tus Finanzas',
                  style: GoogleFonts.outfit(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF111111),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Dropdown Pill interactivo animado: [Calendario] Periodo [Flecha]
            FadeSlideEntrance(
              delay: const Duration(milliseconds: 60),
              child: BouncingTap(
                onTap: _showPeriodPicker,
                child: GlassContainer(
                  useOwnLayer: true,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: const LiquidRoundedSuperellipse(borderRadius: 9999),
                  settings: const LiquidGlassSettings(
                    thickness: 20,
                    blur: 14,
                    glassColor: Color(0x88FFFFFF),
                  ),
                  child: Row(
                    children: [
                      const AuraIconCircle(
                        icon: Icons.calendar_today_outlined,
                        size: 30,
                        iconSize: 15,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          periodDisplay,
                          style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF111111),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const Icon(
                        Icons.arrow_drop_down_outlined,
                        size: 24,
                        color: Color(0xFF525252),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // TARJETA HERO SCULPTED AURA (Réplica exacta de REPARTO-Dashboard con resplandor orgánico)
            FadeSlideEntrance(
              delay: const Duration(milliseconds: 100),
              child: AuraBlackBlurCard(
                borderRadius: 22,
                silhouette: AuraSilhouette.crescent,
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Tus Ganancias por Envío',
                              style: GoogleFonts.inter(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: Colors.white.withValues(alpha: 0.94),
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Montos acumulados en $periodDisplay',
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                color: const Color(0xFFFFE8DC).withValues(alpha: 0.78),
                              ),
                            ),
                          ],
                        ),
                        const AuraIconCircle(
                          icon: Icons.account_balance_wallet_outlined,
                          size: 38,
                          iconSize: 18,
                          isDark: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    AnimatedCurrencyText(
                      value: courierEarnings,
                      style: GoogleFonts.outfit(
                        fontSize: 40,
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
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Text(
                          'Envíos sumados: ',
                          style: GoogleFonts.inter(
                            fontSize: 12.5,
                            color: const Color(0xFFFFE8DC).withValues(alpha: 0.78),
                          ),
                        ),
                        AnimatedCurrencyText(
                          value: totalShipping,
                          style: GoogleFonts.outfit(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            PulseGlow(
                              glowColor: Colors.white12,
                              maxRadius: 4,
                              child: const Icon(
                                Icons.check_circle_outlined,
                                size: 15,
                                color: Colors.white70,
                              ),
                            ),
                            const SizedBox(width: 6),
                            AnimatedIntCounter(
                              value: tripsCount,
                              suffix: tripsCount == 1 ? ' viaje en este periodo' : ' viajes en este periodo',
                              style: GoogleFonts.inter(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                        PulseGlow(
                          glowColor: Colors.white12,
                          maxRadius: 4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(9999),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.24),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.calendar_today_outlined,
                                  size: 13,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Próximo Corte: $nextCutoffFormatted',
                                  style: GoogleFonts.inter(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Título: Historial de Registros
            FadeSlideEntrance(
              delay: const Duration(milliseconds: 140),
              child: Text(
                'Historial de Registros',
                style: GoogleFonts.outfit(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF111111),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Tarjeta de Grupo de Historial Dinámico
            if (filteredOrders.isEmpty)
              FadeSlideEntrance(
                delay: const Duration(milliseconds: 180),
                child: GlassContainer(
                  useOwnLayer: true,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 26),
                  shape: const LiquidRoundedSuperellipse(borderRadius: 20),
                  settings: const LiquidGlassSettings(
                    thickness: 22,
                    blur: 14,
                    glassColor: Color(0x75FFFFFF),
                  ),
                  child: Column(
                    children: [
                      const Icon(Icons.receipt_long_outlined, size: 36, color: Color(0xFFA3A3A3)),
                      const SizedBox(height: 10),
                      Text(
                        'Sin entregas en este periodo',
                        style: GoogleFonts.outfit(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF171717),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Las entregas completadas en "$periodDisplay" aparecerán aquí.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF737373)),
                      ),
                    ],
                  ),
                ),
              )
            else
              FadeSlideEntrance(
                delay: const Duration(milliseconds: 180),
                child: GlassContainer(
                  useOwnLayer: true,
                  shape: const LiquidRoundedSuperellipse(borderRadius: 20),
                  settings: const LiquidGlassSettings(
                    thickness: 22,
                    blur: 14,
                    glassColor: Color(0x75FFFFFF),
                  ),
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    children: [
                      // Encabezado del mes con contador animado
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                periodDisplay,
                                style: GoogleFonts.outfit(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF111111),
                                ),
                              ),
                              AnimatedIntCounter(
                                value: filteredOrders.length,
                                suffix: ' viaje(s)',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  color: const Color(0xFF737373),
                                ),
                              ),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                'Envíos: \$${totalShipping.toStringAsFixed(2)}',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF737373),
                                ),
                              ),
                              AnimatedCurrencyText(
                                value: courierEarnings,
                                style: GoogleFonts.outfit(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF111111),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Divider(height: 1, color: Color(0xFFF5F5F5)),
                      ),

                      // Lista de viajes reales con animación escalonada y rebote táctil
                      ...filteredOrders.asMap().entries.map((entry) {
                        final idx = entry.key;
                        final order = entry.value;
                        final orderShipping = order.shippingCost > 0
                            ? order.shippingCost
                            : (order.deliveryFee > 0 ? order.deliveryFee : 65.0);
                        final orderEarnings = order.deliveryFee > 0
                            ? order.deliveryFee
                            : orderShipping;
                        final timeStr = order.deliveredTime != null && order.deliveredTime!.isNotEmpty
                            ? '${DateFormat('dd/MM').format(order.createdAt)} - ${order.deliveredTime}'
                            : DateFormat('dd/MM - HH:mm').format(order.createdAt);

                        return FadeSlideEntrance(
                          delay: Duration(milliseconds: 200 + (idx * 50)),
                          child: BouncingTap(
                            onTap: () {
                              HapticFeedback.lightImpact();
                            },
                            child: Column(
                              children: [
                                if (idx > 0)
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 12),
                                    child: Divider(height: 1, color: Color(0xFFF5F5F5)),
                                  ),
                                _buildHistoryItem(
                                  address: order.deliveryAddress,
                                  date: timeStr,
                                  shippingFee: '\$${orderShipping.toStringAsFixed(2)}',
                                  earnings: '\$${orderEarnings.toStringAsFixed(2)}',
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 100), // Espacio para la barra flotante
          ],
        ),
      ),
    );
  }

  Widget _buildHistoryItem({
    required String address,
    required String date,
    required String shippingFee,
    required String earnings,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: const Color(0xFFF5F5F5),
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0xFFE5E5E5)),
          ),
          child: const Center(
            child: Icon(
              Icons.check_outlined,
              size: 14,
              color: Color(0xFF262626),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                address,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF111111),
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                date,
                style: GoogleFonts.inter(
                  fontSize: 11,
                  color: const Color(0xFFA3A3A3),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              'Envío: $shippingFee',
              style: GoogleFonts.inter(
                fontSize: 11,
                color: const Color(0xFF737373),
              ),
            ),
            Text(
              earnings,
              style: GoogleFonts.outfit(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF111111),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // =========================================================================
  // 3. PANTALLA DE PERFIL (Calca exacta Imagen 3)
  // =========================================================================
  Widget _buildProfileScreen() {
    final auth = Provider.of<AuthProvider>(context);
    final ordersProv = Provider.of<OrdersProvider>(context);
    final courier = auth.courier;
    final courierName = courier.name.isNotEmpty ? courier.name : 'Miguel Conductor';

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          ordersProv.activeOrder != null ? 180 : 115,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header: Mi Perfil con ícono de lápiz para editar
            FadeSlideEntrance(
              delay: const Duration(milliseconds: 30),
              child: Row(
                children: [
                  const SizedBox(width: 40),
                  Expanded(
                    child: Center(
                      child: Text(
                        'Mi Perfil',
                        style: GoogleFonts.outfit(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF111111),
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => _showEditCourierProfileSheet(courier),
                    tooltip: 'Editar vehículo y datos bancarios',
                    icon: const AuraIconCircle(
                      icon: Icons.edit_outlined,
                      size: 34,
                      iconSize: 17,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Avatar Animado con Aro de Marca y Badge de Estado Activo
            FadeSlideEntrance(
              delay: const Duration(milliseconds: 60),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: AnimatedProfileAvatar(
                    name: courierName,
                    photoUrl: courier.profilePhotoUrl,
                    size: 88,
                    isOnline: auth.isOnline,
                  ),
                ),
              ),
            ),

            // Tarjeta: Nombre del Conductor
            FadeSlideEntrance(
              delay: const Duration(milliseconds: 90),
              child: _buildProfileCard(
                title: null,
                value: courierName,
                isBoldValue: true,
              ),
            ),
            const SizedBox(height: 12),

            // Tarjeta: Teléfono
            FadeSlideEntrance(
              delay: const Duration(milliseconds: 130),
              child: _buildProfileCard(
                title: 'Teléfono',
                value: courier.phone.isNotEmpty ? courier.phone : '5519553555',
              ),
            ),
            const SizedBox(height: 12),

            // Tarjeta: Correo Electrónico
            if (courier.email.isNotEmpty) ...[
              FadeSlideEntrance(
                delay: const Duration(milliseconds: 170),
                child: _buildProfileCard(
                  title: 'Correo Electrónico',
                  value: courier.email,
                ),
              ),
              const SizedBox(height: 12),
            ],

            // Tarjeta: Broker Afiliado
            FadeSlideEntrance(
              delay: const Duration(milliseconds: 210),
              child: _buildBrokerCard(courier),
            ),
            const SizedBox(height: 24),

            // =============================================================
            // Sección: Documentación y Fotografías Oficiales
            // =============================================================
            FadeSlideEntrance(
              delay: const Duration(milliseconds: 260),
              child: _buildDocumentProfileSection(courier),
            ),
            const SizedBox(height: 24),

            // Sección: Información del Vehículo
            FadeSlideEntrance(
              delay: const Duration(milliseconds: 310),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const AuraIconCircle(
                        icon: Icons.directions_car_outlined,
                        size: 34,
                        iconSize: 18,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Información del Vehículo',
                        style: GoogleFonts.outfit(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF111111),
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    onPressed: () => _showEditCourierProfileSheet(courier),
                    tooltip: 'Editar información del vehículo',
                    icon: const AuraIconCircle(
                      icon: Icons.edit_outlined,
                      size: 30,
                      iconSize: 15,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Tarjetas del Vehículo
            FadeSlideEntrance(
              delay: const Duration(milliseconds: 350),
              child: _buildProfileCard(
                title: 'Modelo del Vehículo (ej. Versa)',
                value: courier.vehicleType.isNotEmpty ? courier.vehicleType : 'No especificado',
              ),
            ),
            const SizedBox(height: 10),
            FadeSlideEntrance(
              delay: const Duration(milliseconds: 380),
              child: _buildProfileCard(
                title: 'Año',
                value: courier.vehicleYear.isNotEmpty ? courier.vehicleYear : 'No especificado',
              ),
            ),
            const SizedBox(height: 10),
            FadeSlideEntrance(
              delay: const Duration(milliseconds: 410),
              child: _buildProfileCard(
                title: 'Color',
                value: courier.vehicleColor.isNotEmpty ? courier.vehicleColor : 'No especificado',
              ),
            ),
            const SizedBox(height: 10),
            FadeSlideEntrance(
              delay: const Duration(milliseconds: 440),
              child: _buildProfileCard(
                title: 'Placas',
                value: courier.vehiclePlate.isNotEmpty ? courier.vehiclePlate : 'No especificado',
              ),
            ),
            const SizedBox(height: 24),

            // Sección: Datos Bancarios
            FadeSlideEntrance(
              delay: const Duration(milliseconds: 470),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const AuraIconCircle(
                        icon: Icons.account_balance_outlined,
                        size: 34,
                        iconSize: 18,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Datos Bancarios',
                        style: GoogleFonts.outfit(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF111111),
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    onPressed: () => _showEditCourierProfileSheet(courier),
                    tooltip: 'Editar datos bancarios',
                    icon: const AuraIconCircle(
                      icon: Icons.edit_outlined,
                      size: 30,
                      iconSize: 15,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Tarjetas Bancarias
            FadeSlideEntrance(
              delay: const Duration(milliseconds: 500),
              child: _buildProfileCard(
                title: 'Nombre del Banco',
                value: courier.bankName.isNotEmpty ? courier.bankName : 'No especificado',
              ),
            ),
            const SizedBox(height: 10),
            FadeSlideEntrance(
              delay: const Duration(milliseconds: 530),
              child: _buildProfileCard(
                title: 'CLABE Interbancaria',
                value: courier.clabe.isNotEmpty ? courier.clabe : 'No especificado',
              ),
            ),
            const SizedBox(height: 28),

            // Botón Cerrar Sesión con micro-interacción de rebote
            FadeSlideEntrance(
              delay: const Duration(milliseconds: 560),
              child: BouncingTap(
                onTap: _showLogoutDialog,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  child: OutlinedButton.icon(
                    onPressed: null, // BouncingTap maneja el toque
                    icon: const Icon(Icons.logout_outlined, color: Color(0xFF737373), size: 18),
                    label: Text(
                      'Cerrar Sesión',
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF262626),
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      surfaceTintColor: Colors.transparent,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      side: const BorderSide(color: RepartoColors.lightBorder),
                      shape: const StadiumBorder(),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Botón Eliminar Cuenta (Apple App Store Guideline 5.1.1(v))
            FadeSlideEntrance(
              delay: const Duration(milliseconds: 590),
              child: BouncingTap(
                onTap: _showDeleteAccountDialog,
                child: TextButton.icon(
                  onPressed: null, // BouncingTap maneja el toque
                  icon: const Icon(Icons.delete_forever_outlined, color: Color(0xFFDC2626), size: 18),
                  label: Text(
                    'Eliminar Cuenta',
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFFDC2626),
                    ),
                  ),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 100), // Espacio para la barra flotante
          ],
        ),
      ),
    );
  }

  Widget _buildBrokerCard(CourierModel courier) {
    _fetchBrokerNameIfNeeded(courier.brokerId);
    final hasBroker = courier.brokerId != null && courier.brokerId!.isNotEmpty;
    final brokerDisplayName = _cachedBrokerName ??
        (hasBroker
            ? (courier.brokerId == '38d3334c-cc4b-44e4-af16-8b5b1b4f3c74'
                ? 'Miguel Broker'
                : 'Broker Afiliado')
            : 'Sin Broker Asignado');

    return BouncingTap(
      onTap: () {},
      child: GlassContainer(
        useOwnLayer: true,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        shape: const LiquidRoundedSuperellipse(borderRadius: 18),
        settings: const LiquidGlassSettings(
          thickness: 20,
          blur: 14,
          glassColor: Color(0x75FFFFFF),
        ),
        child: Row(
          children: [
            const AuraIconCircle(
              icon: Icons.badge_outlined,
              size: 38,
              iconSize: 19,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Broker Afiliado',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      color: const Color(0xFF737373),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    brokerDisplayName,
                    style: GoogleFonts.outfit(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF111111),
                    ),
                  ),
                  if (hasBroker) ...[
                    const SizedBox(height: 2),
                    Text(
                      'ID: ${courier.brokerId}',
                      style: GoogleFonts.robotoMono(
                        fontSize: 10,
                        color: const Color(0xFFA3A3A3),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _fetchBrokerNameIfNeeded(String? brokerId) async {
    if (brokerId == null || brokerId.isEmpty || _cachedBrokerName != null) return;
    try {
      final supabase = Supabase.instance.client;
      final res = await supabase.from('brokers').select('name').eq('id', brokerId).maybeSingle();
      if (res != null && res['name'] != null && mounted) {
        setState(() {
          _cachedBrokerName = res['name'].toString();
        });
      }
    } catch (_) {}
  }

  Widget _buildDocumentProfileSection(CourierModel courier) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                const AuraIconCircle(
                  icon: Icons.assignment_turned_in_outlined,
                  size: 34,
                  iconSize: 18,
                ),
                const SizedBox(width: 10),
                Text(
                  'Documentación y Fotografías',
                  style: GoogleFonts.outfit(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF111111),
                  ),
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFF5F5F5),
                borderRadius: BorderRadius.circular(9999),
                border: Border.all(color: const Color(0xFFE5E5E5)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.lock_outline, size: 12, color: Color(0xFF737373)),
                  const SizedBox(width: 4),
                  Text(
                    'Solo lectura',
                    style: GoogleFonts.inter(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF737373),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // 1. Identificación Oficial (INE)
        _buildDocumentItem(
          title: 'Identificación Oficial (INE / IFE)',
          subtitle: courier.inePhoto != null && courier.inePhoto!.isNotEmpty
              ? 'Documento registrado y verificado'
              : 'Sin registro',
          isLoaded: courier.inePhoto != null && courier.inePhoto!.isNotEmpty,
          photos: courier.inePhoto != null && courier.inePhoto!.isNotEmpty ? [courier.inePhoto!] : [],
        ),
        const SizedBox(height: 12),

        // 2. Fotos del Conductor
        _buildDocumentItem(
          title: 'Fotografías del Conductor / Rostro',
          subtitle: courier.driverPhotos.isNotEmpty
              ? '${courier.driverPhotos.length} foto(s) registrada(s)'
              : 'Sin fotografías del conductor',
          isLoaded: courier.driverPhotos.isNotEmpty,
          photos: courier.driverPhotos,
        ),
        const SizedBox(height: 12),

        // 3. Fotos del Vehículo / Placas
        _buildDocumentItem(
          title: 'Fotografías del Vehículo / Placas',
          subtitle: courier.vehiclePhotos.isNotEmpty
              ? '${courier.vehiclePhotos.length} foto(s) registrada(s)'
              : 'Sin fotografías del vehículo',
          isLoaded: courier.vehiclePhotos.isNotEmpty,
          photos: courier.vehiclePhotos,
        ),
      ],
    );
  }

  Widget _buildDocumentItem({
    required String title,
    required String subtitle,
    required bool isLoaded,
    required List<String> photos,
  }) {
    return GlassContainer(
      useOwnLayer: true,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      shape: const LiquidRoundedSuperellipse(borderRadius: 18),
      settings: const LiquidGlassSettings(
        thickness: 20,
        blur: 14,
        glassColor: Color(0x75FFFFFF),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.outfit(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF111111),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(
                          isLoaded ? Icons.check_circle_outlined : Icons.info_outline,
                          size: 13,
                          color: isLoaded ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            subtitle,
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              color: isLoaded ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.lock_outline,
                size: 16,
                color: isLoaded ? const Color(0xFF10B981) : const Color(0xFFA3A3A3),
              ),
            ],
          ),
          if (photos.isNotEmpty) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 68,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: photos.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (_, idx) {
                  final p = photos[idx];
                  return RepartoPhotoThumbnail(
                    photoUri: p,
                    width: 68,
                    height: 68,
                    borderRadius: 12,
                    onTap: () => _viewDocPhoto(p, title),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _viewDocPhoto(String photoUri, String title) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: RepartoPhotoThumbnail(
                photoUri: photoUri,
                width: MediaQuery.of(context).size.width * 0.85,
                height: MediaQuery.of(context).size.height * 0.65,
              ),
            ),
            Positioned(
              top: 10,
              right: 10,
              child: CircleAvatar(
                backgroundColor: Colors.black54,
                child: IconButton(
                  icon: const Icon(Icons.close_outlined, color: Colors.white),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showEditCourierProfileSheet(CourierModel courier) {
    final formKey = GlobalKey<FormState>();
    final modelCtrl = TextEditingController(text: courier.vehicleType);
    final yearCtrl = TextEditingController(text: courier.vehicleYear);
    final colorCtrl = TextEditingController(text: courier.vehicleColor);
    final plateCtrl = TextEditingController(text: courier.vehiclePlate);
    final bankCtrl = TextEditingController(text: courier.bankName);
    final clabeCtrl = TextEditingController(text: courier.clabe);
    bool isSaving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
            return Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.90,
              ),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                boxShadow: [
                  BoxShadow(
                    color: Color(0x33000000),
                    blurRadius: 20,
                    offset: Offset(0, -4),
                  ),
                ],
              ),
              padding: EdgeInsets.fromLTRB(20, 14, 20, bottomInset + 20),
              child: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 44,
                          height: 5,
                          decoration: BoxDecoration(
                            color: const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          const AuraIconCircle(
                            icon: Icons.edit_outlined,
                            size: 38,
                            iconSize: 19,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Editar Perfil',
                                  style: GoogleFonts.outfit(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: const Color(0xFF111111),
                                  ),
                                ),
                                Text(
                                  'Actualiza tu vehículo y datos bancarios',
                                  style: GoogleFonts.inter(
                                    fontSize: 12,
                                    color: const Color(0xFF737373),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(ctx),
                            icon: const Icon(Icons.close_outlined, color: Color(0xFF737373)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFAFAFA),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFE5E5E5)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.lock_outline, size: 16, color: Color(0xFF737373)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Tu correo electrónico, identificación oficial (INE) y fotografías son de solo lectura.',
                                style: GoogleFonts.inter(
                                  fontSize: 11.5,
                                  color: const Color(0xFF525252),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),

                      // Sección Vehículo
                      Row(
                        children: [
                          const AuraIconCircle(
                            icon: Icons.directions_car_outlined,
                            size: 28,
                            iconSize: 15,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Información del Vehículo',
                            style: GoogleFonts.outfit(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF111111),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: modelCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Modelo del Vehículo (ej. Versa, Honda Cargo)',
                          prefixIcon: Icon(Icons.directions_car_outlined, size: 19),
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Ingresa el modelo de tu vehículo'
                            : null,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: yearCtrl,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(4),
                              ],
                              decoration: const InputDecoration(
                                labelText: 'Año',
                                prefixIcon: Icon(Icons.calendar_today_outlined, size: 18),
                              ),
                              validator: (v) {
                                final t = v?.trim() ?? '';
                                if (t.isNotEmpty && t.length != 4) {
                                  return '4 dígitos';
                                }
                                return null;
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: colorCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Color',
                                prefixIcon: Icon(Icons.palette_outlined, size: 18),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: plateCtrl,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          labelText: 'Placas',
                          prefixIcon: Icon(Icons.badge_outlined, size: 19),
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Ingresa las placas de tu vehículo'
                            : null,
                      ),
                      const SizedBox(height: 20),

                      // Sección Datos Bancarios
                      Row(
                        children: [
                          const AuraIconCircle(
                            icon: Icons.account_balance_outlined,
                            size: 28,
                            iconSize: 15,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Datos Bancarios',
                            style: GoogleFonts.outfit(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF111111),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: bankCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Nombre del Banco (ej. BBVA, Santander, Nu)',
                          prefixIcon: Icon(Icons.account_balance_outlined, size: 19),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: clabeCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(18),
                        ],
                        decoration: const InputDecoration(
                          labelText: 'CLABE Interbancaria (18 dígitos)',
                          prefixIcon: Icon(Icons.credit_card_outlined, size: 19),
                        ),
                        validator: (v) {
                          final t = v?.trim() ?? '';
                          if (t.isNotEmpty && t.length != 18) {
                            return 'La CLABE debe tener 18 dígitos';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 22),

                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(9999),
                          gradient: const LinearGradient(
                            colors: [
                              RepartoColors.primaryOrangeGradientStart,
                              RepartoColors.primaryOrange,
                              RepartoColors.primaryOrangeGradientEnd,
                            ],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: RepartoColors.primaryOrange.withValues(alpha: 0.32),
                              blurRadius: 14,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            disabledBackgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            surfaceTintColor: Colors.transparent,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: const StadiumBorder(),
                          ),
                          onPressed: isSaving
                              ? null
                              : () async {
                                  if (!formKey.currentState!.validate()) return;
                                  setModalState(() => isSaving = true);
                                  final auth = Provider.of<AuthProvider>(context, listen: false);
                                  final ok = await auth.updateCourierEditableProfile(
                                    vehicleModel: modelCtrl.text,
                                    vehicleYear: yearCtrl.text,
                                    vehicleColor: colorCtrl.text,
                                    vehiclePlate: plateCtrl.text,
                                    bankName: bankCtrl.text,
                                    clabe: clabeCtrl.text,
                                  );
                                  if (!ctx.mounted) return;
                                  setModalState(() => isSaving = false);
                                  Navigator.pop(ctx);
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          ok
                                              ? 'Información actualizada correctamente'
                                              : 'No se pudieron guardar los cambios',
                                        ),
                                        backgroundColor: ok
                                            ? const Color(0xFF10B981)
                                            : RepartoColors.statusCanceled,
                                      ),
                                    );
                                  }
                                },
                          icon: isSaving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.check_circle_outlined, size: 18),
                          label: Text(
                            isSaving ? 'Guardando...' : 'Guardar Cambios',
                            style: GoogleFonts.outfit(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      modelCtrl.dispose();
      yearCtrl.dispose();
      colorCtrl.dispose();
      plateCtrl.dispose();
      bankCtrl.dispose();
      clabeCtrl.dispose();
    });
  }

  Widget _buildProfileCard({
    String? title,
    required String value,
    bool isBoldValue = false,
  }) {
    return BouncingTap(
      onTap: () {},
      child: GlassContainer(
        useOwnLayer: true,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        shape: const LiquidRoundedSuperellipse(borderRadius: 18),
        settings: const LiquidGlassSettings(
          thickness: 20,
          blur: 14,
          glassColor: Color(0x75FFFFFF),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null) ...[
              Text(
                title,
                style: GoogleFonts.inter(
                  fontSize: 11,
                  color: const Color(0xFF737373),
                ),
              ),
              const SizedBox(height: 3),
            ],
            Text(
              value,
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: isBoldValue ? FontWeight.w700 : FontWeight.w500,
                color: const Color(0xFF111111),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Notificación permanente in-app visible en cualquier pestaña mientras exista un pedido activo
  Widget _buildPermanentOrderNotificationBanner(
    OrderModel activeOrder, {
    required double topPadding,
  }) {
    final stepIdx = activeOrder.courierStepIndex;
    final isCollected = _collectedOrderIds.contains(activeOrder.id) || stepIdx >= 2;
    final isOnMapTab = _currentTabIndex == 0;

    return Positioned(
      top: isOnMapTab ? topPadding + 74 : null,
      bottom: isOnMapTab ? null : 98,
      left: 16,
      right: isOnMapTab ? 72 : 16,
      child: GestureDetector(
        onTap: () {
          setState(() {
            _currentTabIndex = 0;
            _recenterTrigger++;
          });
        },
        child: GlassContainer(
          useOwnLayer: true,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape: const LiquidRoundedSuperellipse(borderRadius: 9999),
          settings: const LiquidGlassSettings(
            thickness: 24,
            blur: 18,
            glassColor: Color(0xE8121212),
          ),
          child: Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isCollected
                      ? const Color(0xFF34D399)
                      : RepartoColors.primaryOrange,
                  boxShadow: [
                    BoxShadow(
                      color: (isCollected
                              ? const Color(0xFF34D399)
                              : RepartoColors.primaryOrange)
                          .withValues(alpha: 0.7),
                      blurRadius: 8,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            activeOrder.isAssigned && !isCollected
                                ? 'PEDIDO ASIGNADO #${activeOrder.displayId}'
                                : 'PEDIDO ACTIVO #${activeOrder.displayId}',
                            style: GoogleFonts.outfit(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: 0.4,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: RepartoColors.primaryOrange.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(9999),
                          ),
                          child: Text(
                            'PERMANENTE',
                            style: GoogleFonts.inter(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFFFFB499),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      stepIdx >= 3
                          ? '¡Llegaste! → ${activeOrder.customerName}'
                          : isCollected
                              ? 'En camino → ${activeOrder.customerName}'
                              : stepIdx == 1
                                  ? 'Recolectando en ${activeOrder.branchName}'
                                  : 'Recolectar en ${activeOrder.branchName} → ${activeOrder.customerName}',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFFD4D4D4),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: RepartoColors.primaryOrange,
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Text(
                  isOnMapTab ? 'Centrar' : 'Ver Ruta',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // =========================================================================
  // 4. BARRA DE NAVEGACIÓN FLOTANTE (Cápsula Dark Blur alineada a Dashboard)
  // =========================================================================
  Widget _buildFloatingBottomBar() {
    return GlassTabBar.bottom(
      horizontalPadding: 20,
      verticalPadding: 20,
      barHeight: 64,
      barBorderRadius: 9999,
      settings: const LiquidGlassSettings(
        thickness: 24,
        blur: 16,
        glassColor: Color(0xDE121212),
      ),
      tabs: const [
        GlassTab(
          icon: Icon(Icons.directions_car_outlined, size: 22),
          activeIcon: Icon(Icons.directions_car_outlined, size: 24),
          label: 'Ruta',
          glowColor: RepartoColors.primaryOrange,
        ),
        GlassTab(
          icon: Icon(Icons.account_balance_wallet_outlined, size: 22),
          activeIcon: Icon(Icons.account_balance_wallet_outlined, size: 24),
          label: 'Finanzas',
          glowColor: RepartoColors.primaryOrange,
        ),
        GlassTab(
          icon: Icon(Icons.settings_outlined, size: 22),
          activeIcon: Icon(Icons.settings_outlined, size: 24),
          label: 'Perfil',
          glowColor: RepartoColors.primaryOrange,
        ),
      ],
      extraButton: GlassTabBarExtraButton(
        icon: const Icon(Icons.exit_to_app_outlined, color: Colors.white70, size: 22),
        label: 'Cerrar Sesión',
        onTap: _showLogoutDialog,
        iconColor: Colors.white70,
      ),
      selectedIndex: _currentTabIndex.clamp(0, 2),
      onTabSelected: (index) => _onTabTapped(index),
      indicatorColor: RepartoColors.primaryOrange,
      selectedIconColor: Colors.white,
      unselectedIconColor: const Color(0xFFD4D4D4),
      selectedLabelColor: Colors.white,
      unselectedLabelColor: const Color(0xFFD4D4D4),
    );
  }
}
