import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/services/storage_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/custom_app_bar.dart';
import '../../core/widgets/mapbox_delivery_map.dart';
import '../../core/widgets/reparto_card.dart';
import '../../core/widgets/reparto_button.dart';
import '../../core/widgets/reparto_badge.dart';
import '../../core/widgets/reparto_animations.dart';
import '../../models/order_model.dart';
import '../../models/empresa_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/orders_provider.dart';
import '../../providers/cart_provider.dart';
import '../orders/order_detail_screen.dart';
import 'business_menu_screen.dart';
import 'cart_checkout_sheet.dart';

class ClientDashboardScreen extends StatefulWidget {
  const ClientDashboardScreen({super.key});

  @override
  State<ClientDashboardScreen> createState() => _ClientDashboardScreenState();
}

class _ClientDashboardScreenState extends State<ClientDashboardScreen>
    with SingleTickerProviderStateMixin {
  Timer? _autoRefreshTimer;
  late final AnimationController _pulseController;
  DateTime _lastUpdated = DateTime.now();

  List<EmpresaModel> _empresas = [];
  bool _isLoadingEmpresas = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<OrdersProvider>(context, listen: false).fetchClientOrders();
      _fetchEmpresas();
    });

    // Actualización automática periódica cada 15 segundos (respaldo a Realtime)
    _autoRefreshTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) {
        Provider.of<OrdersProvider>(context, listen: false).fetchClientOrders(null, true);
        setState(() {
          _lastUpdated = DateTime.now();
        });
      }
    });
  }

  @override
  void dispose() {
    _autoRefreshTimer?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _fetchEmpresas() async {
    if (!mounted) return;
    setState(() => _isLoadingEmpresas = true);

    try {
      SupabaseClient? supabase;
      try {
        supabase = Supabase.instance.client;
      } catch (_) {}

      if (supabase == null) {
        if (mounted) setState(() => _isLoadingEmpresas = false);
        return;
      }

      final List<dynamic> empresasData =
          await supabase.from('Empresa').select('*').order('NombreEmpresa', ascending: true);

      final Map<String, List<SucursalModel>> sucursalesMap = {};
      try {
        final List<dynamic> sucursalesData = await supabase.from('Sucursales').select('*');
        for (final s in sucursalesData) {
          if (s is Map) {
            final sMap = Map<String, dynamic>.from(s);
            final idEmpresa = sMap['IDEmpresa']?.toString();
            if (idEmpresa != null && idEmpresa.isNotEmpty) {
              sucursalesMap.putIfAbsent(idEmpresa, () => []).add(SucursalModel.fromJson(sMap));
            }
          }
        }
      } catch (e) {
        debugPrint('Consulta opcional de Sucursales en dashboard cliente: $e');
      }

      final List<EmpresaModel> loaded = [];
      for (final e in empresasData) {
        if (e is Map) {
          final eMap = Map<String, dynamic>.from(e);
          final idEmp = eMap['idEmpresa']?.toString();
          final sucursales = idEmp != null ? (sucursalesMap[idEmp] ?? []) : <SucursalModel>[];
          loaded.add(EmpresaModel.fromSupabase(eMap, sucursalesList: sucursales));
        }
      }

      if (mounted) {
        setState(() {
          _empresas = loaded;
          _isLoadingEmpresas = false;
        });
      }
    } catch (e) {
      debugPrint('Error cargando empresas en cliente: $e');
      if (mounted) {
        setState(() => _isLoadingEmpresas = false);
      }
    }
  }

  Future<void> _manualRefresh() async {
    await Future.wait([
      Provider.of<OrdersProvider>(context, listen: false).fetchClientOrders(null, true),
      _fetchEmpresas(),
    ]);
    if (mounted) {
      setState(() {
        _lastUpdated = DateTime.now();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ubicación, estatus y negocios actualizados'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  /// =========================================================================
  /// MODAL DE INFORMACIÓN PERSONAL DEL CLIENTE (CON ANIMACIONES Y APPLE 5.1.1(v))
  /// =========================================================================
  void _showClientProfileModal(BuildContext context, bool isDark) {
    final ordersProv = Provider.of<OrdersProvider>(context, listen: false);
    final authProv = Provider.of<AuthProvider>(context, listen: false);
    final phoneOrEmail = ordersProv.clientIdentifier.isNotEmpty
        ? ordersProv.clientIdentifier
        : (authProv.user?.email ?? 'Cliente Pídelo Seguro');
    final activeCount = ordersProv.orders.where((o) => o.isActive).length;
    final completedCount = ordersProv.orders.where((o) => !o.isActive).length;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF111111) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 20,
                offset: Offset(0, -4),
              ),
            ],
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Indicador de arrastre
              Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: isDark ? Colors.grey.shade700 : const Color(0xFFE5E5E5),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              const SizedBox(height: 16),

              // Encabezado
              FadeSlideEntrance(
                delay: const Duration(milliseconds: 30),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Información Personal',
                      style: GoogleFonts.outfit(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: isDark ? Colors.white : const Color(0xFF111111),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_outlined),
                      color: isDark ? Colors.white70 : const Color(0xFF737373),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Avatar Animado con Aro degradado y Badge de estado en línea
              FadeSlideEntrance(
                delay: const Duration(milliseconds: 60),
                child: Center(
                  child: AnimatedProfileAvatar(
                    name: phoneOrEmail,
                    size: 82,
                    isOnline: true,
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Tarjeta: Teléfono / Identificador Registrado
              FadeSlideEntrance(
                delay: const Duration(milliseconds: 90),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF171717) : const Color(0xFFFAFAFA),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark ? RepartoColors.darkBorder : const Color(0xFFE5E5E5),
                    ),
                  ),
                  child: Row(
                    children: [
                      AuraIconCircle(
                        icon: phoneOrEmail.contains('@')
                            ? Icons.alternate_email_outlined
                            : Icons.phone_android_outlined,
                        size: 40,
                        iconSize: 20,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              phoneOrEmail.contains('@') ? 'Correo Electrónico' : 'Teléfono Registrado',
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: isDark ? RepartoColors.darkTextMuted : const Color(0xFF737373),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              phoneOrEmail,
                              style: GoogleFonts.outfit(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: isDark ? Colors.white : const Color(0xFF111111),
                              ),
                            ),
                          ],
                        ),
                      ),
                      PulseGlow(
                        glowColor: const Color(0xFF10B981),
                        maxRadius: 5,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.verified_outlined, size: 12, color: Color(0xFF10B981)),
                              const SizedBox(width: 4),
                              Text(
                                'Activo',
                                style: GoogleFonts.inter(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF10B981),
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
              const SizedBox(height: 12),

              // Tarjeta: Resumen de Entregas con Contadores Animados
              FadeSlideEntrance(
                delay: const Duration(milliseconds: 120),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF171717) : const Color(0xFFFAFAFA),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark ? RepartoColors.darkBorder : const Color(0xFFE5E5E5),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            AnimatedIntCounter(
                              value: activeCount,
                              style: GoogleFonts.outfit(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: RepartoColors.primaryOrange,
                              ),
                            ),
                            Text(
                              'En vivo',
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                color: isDark ? RepartoColors.darkTextSecondary : const Color(0xFF737373),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 36,
                        color: isDark ? RepartoColors.darkBorder : const Color(0xFFE5E5E5),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            AnimatedIntCounter(
                              value: completedCount,
                              style: GoogleFonts.outfit(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: const Color(0xFF10B981),
                              ),
                            ),
                            Text(
                              'Completados',
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                color: isDark ? RepartoColors.darkTextSecondary : const Color(0xFF737373),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // Botón: Cerrar Sesión con micro-interacción de rebote táctil
              FadeSlideEntrance(
                delay: const Duration(milliseconds: 150),
                child: BouncingTap(
                  onTap: () {
                    Navigator.pop(ctx);
                    authProv.logout();
                    ordersProv.clearClientSession();
                  },
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF262626) : RepartoColors.lightCardElevated,
                      borderRadius: BorderRadius.circular(9999),
                      border: Border.all(
                        color: isDark ? Colors.transparent : RepartoColors.lightBorder,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.logout_outlined,
                          size: 18,
                          color: isDark ? Colors.white : const Color(0xFF171717),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Cerrar Sesión',
                          style: GoogleFonts.outfit(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: isDark ? Colors.white : const Color(0xFF171717),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // Botón: Eliminar Cuenta (Directriz 5.1.1(v) de Apple) con confirmación y rebote
              FadeSlideEntrance(
                delay: const Duration(milliseconds: 180),
                child: BouncingTap(
                  onTap: () async {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (dialogCtx) => AlertDialog(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                        title: Row(
                          children: [
                            const Icon(Icons.warning_amber_outlined, color: Color(0xFFDC2626)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Eliminar Cuenta',
                                style: GoogleFonts.outfit(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                        content: Text(
                          '¿Estás seguro de que deseas eliminar tu cuenta y número registrado? Se borrarán todos los datos y el historial de pedidos asociados según las políticas de privacidad.',
                          style: GoogleFonts.inter(fontSize: 14),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(dialogCtx, false),
                            child: const Text('Cancelar'),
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
                              onPressed: () => Navigator.pop(dialogCtx, true),
                              child: const Text('Eliminar Definitivamente'),
                            ),
                          ),
                        ],
                      ),
                    );

                    if (confirm == true) {
                      if (ctx.mounted) Navigator.pop(ctx);
                      await StorageService.clearClientIdentifier();
                      authProv.logout();
                      ordersProv.clearClientSession();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Tu cuenta e identificador han sido eliminados.')),
                        );
                      }
                    }
                  },
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    alignment: Alignment.center,
                    child: Text(
                      'Eliminar Cuenta y Datos',
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFFDC2626),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ordersProv = Provider.of<OrdersProvider>(context);
    final authProv = Provider.of<AuthProvider>(context);

    final activeOrders = ordersProv.orders.where((o) => o.isActive).toList();
    final completedOrders = ordersProv.orders.where((o) => !o.isActive).toList();

    final latestEvent = ordersProv.latestUnseenClientEvent;
    if (latestEvent != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ordersProv.acknowledgeClientStatusEvent();
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 4),
            backgroundColor: latestEvent.status == 'arrived' || latestEvent.status == 'delivered'
                ? const Color(0xFF10B981)
                : const Color(0xFF171717),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            content: Row(
              children: [
                Icon(
                  latestEvent.status == 'arrived' || latestEvent.status == 'delivered'
                      ? Icons.notifications_active_outlined
                      : Icons.delivery_dining_outlined,
                  color: Colors.white,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pedido #${latestEvent.displayId} • ${latestEvent.title}',
                        style: GoogleFonts.outfit(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        latestEvent.description,
                        style: GoogleFonts.inter(fontSize: 12, color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      });
    }

    return Scaffold(
      backgroundColor: isDark ? RepartoColors.darkBg : RepartoColors.lightBg,
      appBar: CustomAppBar(
        title: 'Mis Pedidos',
        showLogo: true,
        actions: [
          IconButton(
            icon: const AuraIconCircle(
              icon: Icons.refresh_outlined,
              size: 34,
              iconSize: 17,
            ),
            tooltip: 'Actualizar Ubicación',
            onPressed: _manualRefresh,
          ),
          IconButton(
            icon: const AuraIconCircle(
              icon: Icons.account_circle_outlined,
              size: 34,
              iconSize: 17,
            ),
            tooltip: 'Información Personal',
            onPressed: () => _showClientProfileModal(context, isDark),
          ),
          IconButton(
            icon: const AuraIconCircle(
              icon: Icons.logout_outlined,
              size: 34,
              iconSize: 17,
            ),
            tooltip: 'Cerrar Sesión',
            onPressed: () {
              authProv.logout();
              ordersProv.clearClientSession();
            },
          )
        ],
      ),
      body: ordersProv.isLoading
          ? const Center(child: CircularProgressIndicator(color: RepartoColors.primaryRed))
          : ordersProv.orders.isEmpty
              ? RefreshIndicator(
                  color: RepartoColors.primaryOrange,
                  onRefresh: _manualRefresh,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                    child: Column(
                      children: [
                        // Carrusel horizontal superior de negocios
                        FadeSlideEntrance(
                          delay: const Duration(milliseconds: 30),
                          child: _buildTopBusinessesHorizontalBar(isDark),
                        ),
                        const SizedBox(height: 24),

                        FadeSlideEntrance(
                          delay: const Duration(milliseconds: 60),
                          child: const AuraIconCircle(
                            icon: Icons.person_off_outlined,
                            size: 80,
                            iconSize: 38,
                          ),
                        ),
                        const SizedBox(height: 20),
                        FadeSlideEntrance(
                          delay: const Duration(milliseconds: 90),
                          child: Text(
                            'Sin Pedidos Registrados',
                            style: GoogleFonts.outfit(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: isDark ? Colors.white : const Color(0xFF111111),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        FadeSlideEntrance(
                          delay: const Duration(milliseconds: 120),
                          child: Text(
                            ordersProv.clientIdentifier.isNotEmpty
                                ? 'No se encontraron órdenes en vivo ni historial de deliveries con el teléfono: ${ordersProv.clientIdentifier}.'
                                : 'No se encontraron entregas asociadas a tu número.',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.inter(
                              fontSize: 14,
                              color: isDark ? RepartoColors.darkTextSecondary : const Color(0xFF737373),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        FadeSlideEntrance(
                          delay: const Duration(milliseconds: 150),
                          child: BouncingTap(
                            onTap: () {
                              authProv.logout();
                              ordersProv.clearClientSession();
                            },
                            child: RepartoButton(
                              label: 'Consultar Otro Dato',
                              icon: Icons.arrow_back_outlined,
                              type: RepartoButtonType.secondary,
                              width: 220,
                              onPressed: () {
                                authProv.logout();
                                ordersProv.clearClientSession();
                              },
                            ),
                          ),
                        ),
                        const SizedBox(height: 32),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  color: RepartoColors.primaryRed,
                  onRefresh: _manualRefresh,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      // ==========================================
                      // 0. CARRUSEL HORIZONTAL SUPERIOR DE NEGOCIOS
                      // ==========================================
                      FadeSlideEntrance(
                        delay: const Duration(milliseconds: 30),
                        child: _buildTopBusinessesHorizontalBar(isDark),
                      ),
                      const SizedBox(height: 16),

                      // Pill indicador del número de teléfono filtrado con animación
                      if (ordersProv.clientIdentifier.isNotEmpty)
                        FadeSlideEntrance(
                          delay: const Duration(milliseconds: 60),
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              decoration: BoxDecoration(
                                color: isDark ? RepartoColors.darkCard : const Color(0xFFFAFAFA),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: isDark ? RepartoColors.darkBorder : const Color(0xFFE5E5E5),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  AuraIconCircle(
                                    icon: ordersProv.clientIdentifier.contains('@')
                                        ? Icons.alternate_email_outlined
                                        : Icons.phone_android_outlined,
                                    size: 28,
                                    iconSize: 14,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Filtrando órdenes por: ${ordersProv.clientIdentifier}',
                                    style: GoogleFonts.inter(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: isDark ? Colors.white70 : const Color(0xFF262626),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),

                      // ==========================================
                      // 1. PEDIDOS EN VIVO / ACTIVOS (CON MAPBOX)
                      // ==========================================
                      if (activeOrders.isNotEmpty) ...[
                        FadeSlideEntrance(
                          delay: const Duration(milliseconds: 90),
                          child: Row(
                            children: [
                              PulseGlow(
                                glowColor: const Color(0xFF10B981),
                                maxRadius: 6,
                                child: Container(
                                  width: 8,
                                  height: 8,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFF10B981),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Órdenes en Vivo (',
                                style: GoogleFonts.outfit(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: isDark ? Colors.white : const Color(0xFF111111),
                                ),
                              ),
                              AnimatedIntCounter(
                                value: activeOrders.length,
                                style: GoogleFonts.outfit(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: isDark ? Colors.white : const Color(0xFF111111),
                                ),
                              ),
                              Text(
                                ')',
                                style: GoogleFonts.outfit(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: isDark ? Colors.white : const Color(0xFF111111),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        FadeSlideEntrance(
                          delay: const Duration(milliseconds: 120),
                          child: BouncingTap(
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => OrderDetailScreen(order: activeOrders.first),
                                ),
                              );
                            },
                            child: _buildLiveOrderCard(context, activeOrders.first, isDark),
                          ),
                        ),
                        const SizedBox(height: 24),
                      ],

                      // Si hay más de un pedido activo
                      if (activeOrders.length > 1) ...[
                        FadeSlideEntrance(
                          delay: const Duration(milliseconds: 140),
                          child: Text(
                            'Otras Órdenes en Vivo (${activeOrders.length - 1})',
                            style: GoogleFonts.outfit(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: isDark ? Colors.white : const Color(0xFF111111),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        for (int i = 1; i < activeOrders.length; i++)
                          FadeSlideEntrance(
                            key: ValueKey('active-${activeOrders[i].id}'),
                            delay: Duration(milliseconds: 60 + (i * 30)),
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: _buildOrderCard(context, activeOrders[i]),
                            ),
                          ),
                        const SizedBox(height: 16),
                      ],

                      // ==========================================
                      // 2. HISTORIAL DE DELIVERIES FINALIZADAS
                      // ==========================================
                      if (completedOrders.isNotEmpty) ...[
                        FadeSlideEntrance(
                          delay: const Duration(milliseconds: 60),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Historial de Deliveries',
                                style: GoogleFonts.outfit(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: isDark ? Colors.white : const Color(0xFF111111),
                                ),
                              ),
                              AnimatedIntCounter(
                                value: completedOrders.length,
                                suffix: completedOrders.length == 1 ? ' pedido' : ' pedidos',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: isDark ? RepartoColors.darkTextMuted : const Color(0xFF737373),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        ...completedOrders.asMap().entries.map((entry) {
                          final idx = entry.key;
                          final order = entry.value;
                          return FadeSlideEntrance(
                            key: ValueKey('completed-${order.id}'),
                            delay: Duration(milliseconds: 80 + (idx * 30)),
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: _buildOrderCard(context, order),
                            ),
                          );
                        }),
                      ],
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
      bottomNavigationBar: Builder(
        builder: (context) {
          CartProvider? cart;
          try {
            cart = Provider.of<CartProvider>(context);
          } catch (_) {}
          if (cart == null || cart.isEmpty) return const SizedBox.shrink();

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: BouncingTap(
                onTap: () => CartCheckoutSheet.show(context),
                child: GlassContainer(
                  shape: const LiquidRoundedSuperellipse(borderRadius: 9999),
                  glowIntensity: 0.35,
                  settings: const LiquidGlassSettings(
                    thickness: 22,
                    blur: 18,
                    glassColor: Color(0xE0121212),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              RepartoColors.primaryOrangeGradientStart,
                              RepartoColors.primaryOrange,
                            ],
                          ),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '${cart.totalItemsCount}',
                          style: GoogleFonts.outfit(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Canasta en ${cart.empresa?.name ?? "Negocio"}',
                          style: GoogleFonts.outfit(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        'Ver Canasta • \$${cart.total.toStringAsFixed(2)}',
                        style: GoogleFonts.outfit(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.arrow_forward_ios_outlined, color: Color(0xFFFF7438), size: 14),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// Tarjeta de seguimiento en vivo con Mapa Mapbox y actualización cada minuto
  Widget _buildLiveOrderCard(BuildContext context, OrderModel liveOrder, bool isDark) {
    final displayId = liveOrder.id.length > 8 ? liveOrder.id.substring(0, 8) : liveOrder.id;

    return RepartoCard(
      padding: const EdgeInsets.all(0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Barra de cabecera con badge "EN VIVO"
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: liveOrder.isInRoute
                  ? RepartoColors.statusInRouteBg
                  : (isDark ? RepartoColors.darkCard : const Color(0xFFF5F5F5)),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: Row(
              children: [
                // Pulso animado de estado en vivo
                AnimatedBuilder(
                  animation: _pulseController,
                  builder: (context, child) {
                    return Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: liveOrder.isInRoute
                            ? RepartoColors.statusInRoute
                            : const Color(0xFF10B981),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: (liveOrder.isInRoute
                                    ? RepartoColors.statusInRoute
                                    : const Color(0xFF10B981))
                                .withValues(alpha: 0.3 + (_pulseController.value * 0.4)),
                            blurRadius: 6,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'PEDIDO EN VIVO #${displayId.toUpperCase()}',
                        style: GoogleFonts.outfit(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                          color: liveOrder.isInRoute
                              ? RepartoColors.statusInRoute
                              : const Color(0xFF059669),
                        ),
                      ),
                      Text(
                        'Actualizado ${_lastUpdated.hour.toString().padLeft(2, '0')}:${_lastUpdated.minute.toString().padLeft(2, '0')} • En vivo',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          color: isDark ? RepartoColors.darkTextMuted : const Color(0xFF737373),
                        ),
                      ),
                    ],
                  ),
                ),
                RepartoBadge(status: liveOrder.status),
              ],
            ),
          ),

          // ==========================================
          // MAPA INTERACTIVO DE MAPBOX
          // ==========================================
          _buildMapboxMap(liveOrder, isDark),

          // Información contextual del pedido
          Padding(
            padding: const EdgeInsets.all(16),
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
                            liveOrder.statusDisplayTitle,
                            style: GoogleFonts.outfit(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: isDark ? Colors.white : const Color(0xFF111111),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            liveOrder.statusDescription,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: isDark ? RepartoColors.darkTextSecondary : const Color(0xFF737373),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '\$${liveOrder.total.toStringAsFixed(2)} MXN',
                      style: GoogleFonts.outfit(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: RepartoColors.primaryRed,
                      ),
                    ),
                  ],
                ),
                if ((liveOrder.courierId != null && liveOrder.courierId!.isNotEmpty) ||
                    liveOrder.courierPhotoUrl != null ||
                    liveOrder.courierName != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: isDark ? RepartoColors.darkCardElevated : const Color(0xFFFAFAFA),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isDark ? RepartoColors.darkBorder : const Color(0xFFE5E5E5),
                      ),
                    ),
                    child: Row(
                      children: [
                        RepartoCourierAvatar(
                          name: liveOrder.courierName ?? 'Repartidor',
                          photoUrl: liveOrder.courierPhotoUrl,
                          size: 36,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Tu repartidor',
                                style: GoogleFonts.inter(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF737373),
                                ),
                              ),
                              Text(
                                liveOrder.courierName ?? 'Repartidor Asignado',
                                style: GoogleFonts.outfit(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: isDark ? Colors.white : const Color(0xFF111111),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: RepartoColors.statusDeliveredBg,
                            borderRadius: BorderRadius.circular(9999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.verified_outlined, size: 12, color: RepartoColors.statusDelivered),
                              const SizedBox(width: 4),
                              Text(
                                'Verificado',
                                style: GoogleFonts.inter(
                                  fontSize: 10.5,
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
                ],
                const SizedBox(height: 12),
                Row(
                  children: List.generate(5, (stepIdx) {
                    const labels = ['Asignado', 'Tienda', 'Camino', 'Llegó', 'Entregado'];
                    final reached = liveOrder.courierStepIndex >= stepIdx;
                    final highlightColor = liveOrder.courierStepIndex >= 3 && stepIdx >= 3
                        ? const Color(0xFF10B981)
                        : RepartoColors.primaryOrange;
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: stepIdx == 4 ? 0 : 4),
                        child: Column(
                          children: [
                            Container(
                              height: 4,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(9999),
                                color: reached
                                    ? highlightColor
                                    : (isDark ? const Color(0xFF262626) : const Color(0xFFE5E5E5)),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              labels[stepIdx],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(
                                fontSize: 9.5,
                                fontWeight: reached ? FontWeight.w700 : FontWeight.w500,
                                color: reached
                                    ? highlightColor
                                    : (isDark ? RepartoColors.darkTextMuted : const Color(0xFF737373)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 12),

                // Dirección y tiempo estimado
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
                        liveOrder.deliveryAddress,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: isDark ? RepartoColors.darkTextPrimary : const Color(0xFF404040),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: isDark ? RepartoColors.darkCard : const Color(0xFFF5F5F5),
                        borderRadius: BorderRadius.circular(9999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.access_time_outlined, size: 12, color: RepartoColors.primaryRed),
                          const SizedBox(width: 4),
                          Text(
                            liveOrder.estimatedDeliveryTime,
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Botón para ver pantalla de detalle completo
                RepartoButton(
                  label: 'Ver Seguimiento Completo',
                  icon: Icons.map_outlined,
                  type: RepartoButtonType.primary,
                  width: double.infinity,
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => OrderDetailScreen(order: liveOrder),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Mapa embebido de Mapbox para el pedido en vivo (estilo blanco minimalista y cercano)
  Widget _buildMapboxMap(OrderModel order, bool isDark) {
    final branchPos = LatLng(order.branchLat, order.branchLng);
    final destinationPos = LatLng(order.lat, order.lng);

    // Repartidor en ruta entre la sucursal y el destino
    final courierPos = LatLng(
      (branchPos.latitude * 0.35) + (destinationPos.latitude * 0.65),
      (branchPos.longitude * 0.35) + (destinationPos.longitude * 0.65),
    );

    final focusPos = order.isInRoute ? courierPos : destinationPos;

    return Container(
      height: 215,
      color: isDark ? const Color(0xFF111111) : Colors.white,
      child: Stack(
        children: [
          FlutterMap(
            options: MapOptions(
              initialCenter: focusPos,
              initialZoom: 16.0,
              minZoom: 11.0,
              maxZoom: 19.0,
              backgroundColor: isDark ? const Color(0xFF111111) : Colors.white,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all,
              ),
            ),
            children: [
              RepartoWhiteMapTileLayer(isDark: isDark),
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: [branchPos, if (order.isInRoute) courierPos, destinationPos],
                    strokeWidth: 4.5,
                    color: RepartoColors.primaryRed,
                  ),
                ],
              ),
              MarkerLayer(
                markers: [
                  // Marcador de la Sucursal (Origen)
                  Marker(
                    point: branchPos,
                    width: 38,
                    height: 38,
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFFF59E0B),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                        boxShadow: const [
                          BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 2))
                        ],
                      ),
                      child: const Icon(Icons.store_outlined, color: Colors.white, size: 18),
                    ),
                  ),

                  // Marcador del Cliente (Destino)
                  Marker(
                    point: destinationPos,
                    width: 42,
                    height: 42,
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2.2),
                        boxShadow: const [
                          BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 2))
                        ],
                      ),
                      child: const Icon(Icons.location_on_outlined, color: Colors.white, size: 22),
                    ),
                  ),

                  // Marcador del Repartidor (si está en ruta)
                  if (order.isInRoute)
                    Marker(
                      point: courierPos,
                      width: 44,
                      height: 44,
                      child: Container(
                        decoration: BoxDecoration(
                          color: RepartoColors.primaryRed,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2.2),
                          boxShadow: const [
                            BoxShadow(color: Colors.black38, blurRadius: 6, offset: Offset(0, 2))
                          ],
                        ),
                        child: const Icon(Icons.two_wheeler_outlined, color: Colors.white, size: 20),
                      ),
                    ),
                ],
              ),
            ],
          ),

          // Watermark de Mapbox y coordenadas en vivo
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
                    ' • (${order.lat.toStringAsFixed(3)}, ${order.lng.toStringAsFixed(3)})',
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
    );
  }

  /// Tarjeta de pedido enriquecida con datos reales para el historial
  Widget _buildOrderCard(BuildContext context, OrderModel order) {
    final displayId = order.displayId;
    final timeStr = order.deliveredTime ?? order.createdTime;

    return BouncingTap(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => OrderDetailScreen(order: order),
          ),
        );
      },
      child: RepartoCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Cabecera: ID y Estado
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: RepartoColors.primaryRedLight,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '#${displayId.toUpperCase()}',
                        style: GoogleFonts.outfit(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: RepartoColors.primaryRed,
                        ),
                      ),
                    ),
                    if (timeStr != null && timeStr.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Row(
                        children: [
                          const Icon(Icons.access_time_outlined, size: 13, color: Color(0xFF737373)),
                          const SizedBox(width: 4),
                          Text(
                            timeStr,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: const Color(0xFF737373),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
                RepartoBadge(status: order.status),
              ],
            ),
            const SizedBox(height: 12),

            // Repartidor asignado (con foto de perfil)
            if ((order.courierId != null && order.courierId!.isNotEmpty) ||
                order.courierPhotoUrl != null ||
                order.courierName != null) ...[
              Row(
                children: [
                  RepartoCourierAvatar(
                    name: order.courierName ?? 'Repartidor',
                    photoUrl: order.courierPhotoUrl,
                    size: 24,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Repartidor: ${order.courierName ?? 'Asignado'}',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF404040),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
            ],

            // Cliente / Receptor (si existe)
            if (order.recipient != null && order.recipient!.isNotEmpty) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const AuraIconCircle(
                    icon: Icons.person_pin_circle_outlined,
                    size: 24,
                    iconSize: 13,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      order.recipient!,
                      style: GoogleFonts.outfit(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF111111),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
            ],

            // Productos / Artículos reales
            if (order.itemsSummary.isNotEmpty) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const AuraIconCircle(
                    icon: Icons.inventory_2_outlined,
                    size: 24,
                    iconSize: 13,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      order.itemsSummary,
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        color: const Color(0xFF404040),
                        height: 1.25,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
            ],

            // Dirección de entrega real
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const AuraIconCircle(
                  icon: Icons.location_on_outlined,
                  size: 24,
                  iconSize: 13,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    order.deliveryAddress,
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: const Color(0xFF737373),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),
            const Divider(height: 1, color: Color(0xFFE5E5E5)),
            const SizedBox(height: 10),

            // Total / Monto de envío real y botón de detalle
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Text(
                      'Total: ',
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        color: const Color(0xFF737373),
                      ),
                    ),
                    Text(
                      order.total > 0
                          ? '\$${order.total.toStringAsFixed(2)} MXN'
                          : 'Servicio incluido',
                      style: GoogleFonts.outfit(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: order.total > 0
                            ? RepartoColors.primaryRed
                            : const Color(0xFF059669),
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Text(
                      'Ver detalles',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: RepartoColors.primaryRed,
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_outlined,
                      size: 18,
                      color: RepartoColors.primaryRed,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // =========================================================================
  // CARRUSEL HORIZONTAL SUPERIOR DE NEGOCIOS
  // =========================================================================
  Widget _buildTopBusinessesHorizontalBar(bool isDark) {
    if (_isLoadingEmpresas) {
      return Container(
        height: 100,
        alignment: Alignment.center,
        child: const SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2, color: RepartoColors.primaryOrange),
        ),
      );
    }

    if (_empresas.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                const AuraIconCircle(
                  icon: Icons.storefront_outlined,
                  size: 32,
                  iconSize: 17,
                ),
                const SizedBox(width: 8),
                Text(
                  'Negocios Afiliados',
                  style: GoogleFonts.outfit(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: isDark ? Colors.white : const Color(0xFF111111),
                  ),
                ),
              ],
            ),
            BouncingTap(
              onTap: () {
                if (_empresas.isNotEmpty) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => BusinessMenuScreen(empresa: _empresas.first),
                    ),
                  );
                }
              },
              child: Text(
                'Toca para ver menú',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: RepartoColors.primaryOrange,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 104,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _empresas.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              final empresa = _empresas[index];
              final hasLogo = empresa.logoUrl != null && empresa.logoUrl!.trim().isNotEmpty;

              return BouncingTap(
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => BusinessMenuScreen(empresa: empresa),
                    ),
                  );
                },
                onLongPress: () => _showBusinessDetailModal(context, empresa, isDark),
                child: SizedBox(
                  width: 76,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Avatar circular con borde naranja y halo
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            width: 60,
                            height: 60,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isDark ? const Color(0xFF171717) : const Color(0xFFF5F5F5),
                              border: Border.all(
                                color: RepartoColors.primaryOrange,
                                width: 2.2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: RepartoColors.primaryOrange.withValues(alpha: 0.25),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: ClipOval(
                              child: hasLogo
                                  ? Image.network(
                                      Uri.encodeFull(empresa.logoUrl!.trim()),
                                      fit: BoxFit.cover,
                                      loadingBuilder: (context, child, progress) {
                                        if (progress == null) return child;
                                        return const Center(
                                          child: SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: RepartoColors.primaryOrange,
                                            ),
                                          ),
                                        );
                                      },
                                      errorBuilder: (context, error, stackTrace) => Center(
                                        child: Text(
                                          empresa.name.isNotEmpty
                                              ? empresa.name.substring(0, 1).toUpperCase()
                                              : '🍕',
                                          style: GoogleFonts.outfit(
                                            fontSize: 22,
                                            fontWeight: FontWeight.w800,
                                            color: RepartoColors.primaryOrange,
                                          ),
                                        ),
                                      ),
                                    )
                                  : Center(
                                      child: Text(
                                        empresa.name.isNotEmpty
                                            ? empresa.name.substring(0, 1).toUpperCase()
                                            : '🍕',
                                        style: GoogleFonts.outfit(
                                          fontSize: 22,
                                          fontWeight: FontWeight.w800,
                                          color: RepartoColors.primaryOrange,
                                        ),
                                      ),
                                    ),
                            ),
                          ),
                          Positioned(
                            bottom: 0,
                            right: 0,
                            child: Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: isDark ? RepartoColors.darkCard : Colors.white,
                                  width: 2,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        empresa.name,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white : const Color(0xFF171717),
                        ),
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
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

  // =========================================================================
  // MODAL DETALLE DE NEGOCIO (SUCURSALES, TELÉFONOS Y LANDING PAGE)
  // =========================================================================
  void _showBusinessDetailModal(BuildContext context, EmpresaModel empresa, bool isDark) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final hasLogo = empresa.logoUrl != null && empresa.logoUrl!.isNotEmpty;
        final landingUrl = empresa.landingPageUrl;

        return DraggableScrollableSheet(
          initialChildSize: 0.72,
          minChildSize: 0.45,
          maxChildSize: 0.92,
          builder: (_, scrollController) {
            return Container(
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF111111) : Colors.white,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x33000000),
                    blurRadius: 20,
                    offset: Offset(0, -4),
                  ),
                ],
              ),
              child: Column(
                children: [
                  const SizedBox(height: 12),
                  Container(
                    width: 44,
                    height: 5,
                    decoration: BoxDecoration(
                      color: isDark ? Colors.grey.shade700 : const Color(0xFFE5E5E5),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  const SizedBox(height: 14),

                  Expanded(
                    child: ListView(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                      children: [
                        // Encabezado del negocio
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 68,
                              height: 68,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                color: isDark ? const Color(0xFF171717) : const Color(0xFFF5F5F5),
                                border: Border.all(color: RepartoColors.primaryOrange.withValues(alpha: 0.5), width: 1.5),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: hasLogo
                                    ? Image.network(
                                        empresa.logoUrl!,
                                        fit: BoxFit.cover,
                                        errorBuilder: (context, error, stackTrace) => const Center(
                                          child: AuraIconCircle(icon: Icons.storefront_outlined, size: 48, iconSize: 26),
                                        ),
                                      )
                                    : const Center(
                                        child: AuraIconCircle(icon: Icons.storefront_outlined, size: 48, iconSize: 26),
                                      ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    empresa.name,
                                    style: GoogleFonts.outfit(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800,
                                      color: isDark ? Colors.white : const Color(0xFF111111),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF10B981).withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.check_circle_outlined, color: Color(0xFF10B981), size: 12),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Negocio Afiliado • Abierto',
                                          style: GoogleFonts.inter(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: const Color(0xFF10B981),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (empresa.description.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      empresa.description,
                                      style: GoogleFonts.inter(
                                        fontSize: 13,
                                        color: isDark ? RepartoColors.darkTextSecondary : const Color(0xFF737373),
                                        height: 1.3,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),

                        // BOTÓN DESTACADO: VER MENÚ DIGITAL Y PRODUCTOS (DISEÑO DEL VIDEO HDHDH.MP4)
                        Container(
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFFFF5722), Color(0xFFF97316)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: RepartoColors.primaryOrange.withValues(alpha: 0.35),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () {
                                Navigator.pop(ctx);
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => BusinessMenuScreen(empresa: empresa),
                                  ),
                                );
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.22),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(Icons.restaurant_menu_outlined, color: Colors.white, size: 22),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Ver Menú Digital y Productos',
                                            style: GoogleFonts.outfit(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w800,
                                              color: Colors.white,
                                            ),
                                          ),
                                          Text(
                                            'Explora platillos, promociones y pide en línea',
                                            style: GoogleFonts.inter(
                                              fontSize: 11,
                                              color: Colors.white.withValues(alpha: 0.85),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const Icon(Icons.arrow_forward_ios_outlined, color: Colors.white, size: 16),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),

                        // BOTÓN DESTACADO: ENLACE A SU LANDING PAGE / MENÚ EN LÍNEA
                        if (landingUrl.isNotEmpty) ...[
                          Container(
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFFFF5A00), Color(0xFFFF7A00)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: RepartoColors.primaryOrange.withValues(alpha: 0.35),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: () async {
                                  final uri = Uri.parse(landingUrl);
                                  if (await canLaunchUrl(uri)) {
                                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                                  }
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                  child: Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(alpha: 0.2),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(Icons.restaurant_menu_outlined, color: Colors.white, size: 22),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Ver Menú y Pedir en Línea',
                                              style: GoogleFonts.outfit(
                                                fontSize: 16,
                                                fontWeight: FontWeight.w800,
                                                color: Colors.white,
                                              ),
                                            ),
                                            Text(
                                              'reparto.mx/${empresa.urlSlug}',
                                              style: GoogleFonts.inter(
                                                fontSize: 11,
                                                color: Colors.white.withValues(alpha: 0.85),
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                      const Icon(Icons.arrow_forward_ios_outlined, color: Colors.white, size: 16),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),
                        ],

                        // SECCIÓN DE SUCURSALES Y DIRECCIONES
                        Row(
                          children: [
                            const AuraIconCircle(
                              icon: Icons.location_city_outlined,
                              size: 32,
                              iconSize: 17,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Sucursales y Ubicaciones (${empresa.sucursales.isNotEmpty ? empresa.sucursales.length : 1})',
                              style: GoogleFonts.outfit(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: isDark ? Colors.white : const Color(0xFF111111),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        if (empresa.sucursales.isNotEmpty) ...[
                          for (final sucursal in empresa.sucursales)
                            _buildSucursalItemCard(sucursal, isDark),
                        ] else ...[
                          _buildDefaultEmpresaAddressCard(empresa, isDark),
                        ],

                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSucursalItemCard(SucursalModel sucursal, bool isDark) {
    final hasMaps = sucursal.googleMapsUrl != null && sucursal.googleMapsUrl!.isNotEmpty;
    final hasPhone = sucursal.phones.isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF171717) : const Color(0xFFFAFAFA),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? RepartoColors.darkBorder : const Color(0xFFE5E5E5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  sucursal.name,
                  style: GoogleFonts.outfit(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF111111),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'Abierto',
                  style: GoogleFonts.inter(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF10B981),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(Icons.location_on_outlined, size: 14, color: RepartoColors.primaryOrange),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  sucursal.address,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: isDark ? Colors.grey.shade300 : const Color(0xFF525252),
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
          if (hasMaps || hasPhone) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                if (hasMaps)
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: RepartoColors.primaryOrange,
                        side: const BorderSide(color: RepartoColors.primaryOrange),
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                      icon: const Icon(Icons.map_outlined, size: 16),
                      label: Text('Cómo llegar', style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w700)),
                      onPressed: () async {
                        final uri = Uri.parse(sucursal.googleMapsUrl!);
                        if (await canLaunchUrl(uri)) {
                          await launchUrl(uri, mode: LaunchMode.externalApplication);
                        }
                      },
                    ),
                  ),
                if (hasMaps && hasPhone) const SizedBox(width: 10),
                if (hasPhone)
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981),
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
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        icon: const Icon(Icons.phone_outlined, size: 16),
                        label: Text(sucursal.phones.first, style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w700)),
                        onPressed: () async {
                          final uri = Uri.parse('tel:${sucursal.phones.first}');
                          if (await canLaunchUrl(uri)) {
                            await launchUrl(uri);
                          }
                        },
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDefaultEmpresaAddressCard(EmpresaModel empresa, bool isDark) {
    final hasPhone = empresa.phones.isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF171717) : const Color(0xFFFAFAFA),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? RepartoColors.darkBorder : const Color(0xFFE5E5E5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(Icons.location_on_outlined, size: 14, color: RepartoColors.primaryOrange),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  empresa.address,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    color: isDark ? Colors.grey.shade300 : const Color(0xFF262626),
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
          if (hasPhone) ...[
            const SizedBox(height: 10),
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFF10B981),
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
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 18),
                ),
                icon: const Icon(Icons.phone_outlined, size: 16),
                label: Text('Llamar: ${empresa.phones.first}', style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w700)),
                onPressed: () async {
                  final uri = Uri.parse('tel:${empresa.phones.first}');
                  if (await canLaunchUrl(uri)) {
                    await launchUrl(uri);
                  }
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}
