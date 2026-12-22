import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/order_model.dart';
import '../core/services/email_service.dart';
import '../core/services/notification_service.dart';
import '../core/services/storage_service.dart';

class OrderStatusNotificationEvent {
  final String orderId;
  final String displayId;
  final String status;
  final String title;
  final String description;
  final bool emailDispatched;
  final DateTime timestamp;

  const OrderStatusNotificationEvent({
    required this.orderId,
    required this.displayId,
    required this.status,
    required this.title,
    required this.description,
    this.emailDispatched = false,
    required this.timestamp,
  });
}

class OrdersProvider extends ChangeNotifier {
  SupabaseClient? get _supabase {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  List<OrderModel> _orders = [];
  bool _isLoading = false;
  String _selectedFilter = 'all'; // all, in_route, ready, delivered
  String _searchQuery = '';
  
  // Ubicación del repartidor para cálculo de radar (CDMX Roma Norte por defecto)
  double _courierLat = 19.4194;
  double _courierLng = -99.1601;
  String? _currentCourierId;
  String? _activeOrderId;

  // Alerta interactiva estilo Rappi para pedidos entrantes
  OrderModel? _incomingAlertOrder;
  final Set<String> _notifiedOrderIds = {};
  final Set<String> _dismissedOrderIds = {};
  final Set<String> _brokerAssignedNotifiedIds = {};
  final Map<String, DateTime> _liveArrivalTimestamps = {};

  bool _isCourierOnline = false;
  bool _isPackageCollected = false;
  String? _courierBrokerId;
  Set<String> _affiliatedCompanyIds = {};

  final Map<String, String> _lastKnownClientStatuses = {};
  bool _hasSeededClientStatuses = false;
  final List<OrderStatusNotificationEvent> _statusEvents = [];
  OrderStatusNotificationEvent? _latestUnseenClientEvent;
  final Map<String, ({String name, String? photoUrl})> _courierProfileCache = {};

  RealtimeChannel? _realtimeChannel;
  Timer? _pollingTimer;

  List<OrderModel> get orders => _orders;
  bool get isLoading => _isLoading;
  String get selectedFilter => _selectedFilter;
  String get searchQuery => _searchQuery;
  double get courierLat => _courierLat;
  double get courierLng => _courierLng;
  String? get currentCourierId => _currentCourierId;
  String? get activeOrderId => _activeOrderId;
  OrderModel? get incomingAlertOrder => _incomingAlertOrder;
  bool get isCourierOnline => _isCourierOnline;
  Set<String> get affiliatedCompanyIds => _affiliatedCompanyIds;
  List<OrderStatusNotificationEvent> get statusEvents => List.unmodifiable(_statusEvents);
  OrderStatusNotificationEvent? get latestUnseenClientEvent => _latestUnseenClientEvent;

  void acknowledgeClientStatusEvent() {
    if (_latestUnseenClientEvent != null) {
      _latestUnseenClientEvent = null;
      notifyListeners();
    }
  }

  bool isLiveArrival(String orderId) {
    final ts = _liveArrivalTimestamps[orderId];
    if (ts == null) return false;
    return DateTime.now().difference(ts).inMinutes < 5;
  }

  DateTime? liveArrivalTime(String orderId) => _liveArrivalTimestamps[orderId];

  OrderModel? get latestArrivedOrder {
    final candidates = nearbyPendingOrders;
    if (candidates.isEmpty) return null;
    for (final order in candidates) {
      if (isLiveArrival(order.id) || order.isRecentArrival) {
        return order;
      }
    }
    return candidates.first;
  }

  OrdersProvider() {
    _initOrders();
    _setupRealtime();
    _startPeriodicPolling();
  }

  void _initOrders() {
    final clientTarget = StorageService.getClientIdentifier();
    if (clientTarget != null && clientTarget.isNotEmpty) {
      _clientIdentifier = clientTarget;
      fetchClientOrders(clientTarget);
    } else {
      fetchOrders();
    }
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    _realtimeChannel?.unsubscribe();
    super.dispose();
  }

  void _startPeriodicPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      final clientTarget = _clientIdentifier.isNotEmpty
          ? _clientIdentifier
          : StorageService.getClientIdentifier();
      if (clientTarget != null && clientTarget.isNotEmpty) {
        fetchClientOrders(clientTarget, true);
      } else {
        fetchOrders(silent: true);
      }
    });
  }

  /// Limpia la sesión y órdenes del cliente al cerrar sesión
  void clearClientSession() {
    _clientIdentifier = '';
    _orders = [];
    _lastKnownClientStatuses.clear();
    _hasSeededClientStatuses = false;
    _statusEvents.clear();
    _latestUnseenClientEvent = null;
    notifyListeners();
  }

  void updateCourierLocation(double lat, double lng, {String? courierId}) {
    bool changed = false;
    if (_courierLat != lat || _courierLng != lng) {
      _courierLat = lat;
      _courierLng = lng;
      changed = true;
    }
    if (courierId != null && _currentCourierId != courierId) {
      _currentCourierId = courierId;
      changed = true;
    }
    if (changed) {
      _checkIncomingNearbyAlert();
      notifyListeners();
    }
  }

  /// Sincroniza el estado activo del repartidor y su broker/tiendas afiliadas
  /// para garantizar que solo repartidores activos reciban notificaciones de nuevos servicios.
  Future<void> updateCourierSessionContext({
    required bool isOnline,
    String? courierId,
    String? brokerId,
  }) async {
    bool changed = false;
    if (_isCourierOnline != isOnline) {
      _isCourierOnline = isOnline;
      changed = true;
      if (!isOnline && _incomingAlertOrder != null) {
        _incomingAlertOrder = null;
      }
    }
    if (courierId != null && courierId.isNotEmpty && _currentCourierId != courierId) {
      _currentCourierId = courierId;
      changed = true;
    }

    final normalizedBrokerId = brokerId?.trim();
    if (normalizedBrokerId != null &&
        normalizedBrokerId.isNotEmpty &&
        normalizedBrokerId != _courierBrokerId) {
      _courierBrokerId = normalizedBrokerId;
      await _loadAffiliatedCompanies(normalizedBrokerId);
      changed = true;
    }

    if (isOnline) {
      await NotificationService.instance.requestPermissions();
    }

    _checkIncomingNearbyAlert();
    if (changed) {
      notifyListeners();
    }
  }

  Future<void> _loadAffiliatedCompanies(String brokerId) async {
    try {
      final client = _supabase;
      if (client == null) return;
      final row = await client
          .from('brokers')
          .select('empresas_asociadas')
          .eq('id', brokerId)
          .maybeSingle();
      if (row == null) return;

      final raw = row['empresas_asociadas'];
      final parsed = <String>{};
      if (raw is List) {
        for (final item in raw) {
          final v = item.toString().trim().toLowerCase();
          if (v.isNotEmpty) {
            parsed.add(v);
            parsed.add(v.replaceFirst(RegExp(r'^emp-'), ''));
          }
        }
      } else if (raw is String && raw.trim().isNotEmpty) {
        for (final part in raw.replaceAll('[', '').replaceAll(']', '').replaceAll('"', '').split(',')) {
          final v = part.trim().toLowerCase();
          if (v.isNotEmpty) {
            parsed.add(v);
            parsed.add(v.replaceFirst(RegExp(r'^emp-'), ''));
          }
        }
      }
      if (parsed.isNotEmpty) {
        _affiliatedCompanyIds = parsed;
      }
    } catch (e) {
      debugPrint('Nota cargando tiendas afiliadas del broker: $e');
    }
  }

  bool _matchesAffiliatedCompany(String? rawCompanyId) {
    if (_affiliatedCompanyIds.isEmpty) return true;
    if (rawCompanyId == null || rawCompanyId.trim().isEmpty) return true;
    final clean = rawCompanyId.trim().toLowerCase();
    final noPrefix = clean.replaceFirst(RegExp(r'^emp-'), '');
    return _affiliatedCompanyIds.contains(clean) ||
        _affiliatedCompanyIds.contains(noPrefix);
  }

  /// Mantiene sincronizado el paso actual (en recolección vs en ruta) en la notificación permanente
  void setPackageCollectedState(bool collected) {
    if (_isPackageCollected != collected) {
      _isPackageCollected = collected;
      NotificationService.instance.syncPermanentActiveOrderNotification(
        activeOrder,
        isCollected: collected,
        force: true,
      );
      notifyListeners();
    }
  }

  void _setupRealtime() {
    try {
      _realtimeChannel?.unsubscribe();
      _realtimeChannel = _supabase
          ?.channel('public:deliveries_and_ordenes')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'deliveries',
            callback: (payload) {
              debugPrint('⚡ [Supabase Realtime] Cambio en deliveries (${payload.eventType})');
              _recordLiveArrivalFromPayload(payload);
              _handleRealtimeTrigger();
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'ordenes',
            callback: (payload) {
              debugPrint('⚡ [Supabase Realtime] Cambio en ordenes (${payload.eventType})');
              _recordLiveArrivalFromPayload(payload);
              _handleRealtimeTrigger();
            },
          )
          .subscribe();
    } catch (e) {
      debugPrint('⚠️ Error en realtime de deliveries/ordenes: $e');
    }
  }

  void _recordLiveArrivalFromPayload(PostgresChangePayload payload) {
    try {
      final rec = payload.newRecord;
      if (rec.isEmpty) return;
      final now = DateTime.now();
      final recId = rec['id']?.toString();
      if (recId != null && recId.isNotEmpty) {
        if (payload.eventType == PostgresChangeEvent.insert) {
          _liveArrivalTimestamps[recId] = now;
        } else {
          final assignedId = (rec['driver_id'] ?? rec['id_repartidor'] ?? rec['repartidor_id'])?.toString();
          if (assignedId != null && assignedId == _currentCourierId) {
            _liveArrivalTimestamps[recId] = now;
          }
        }
      }
      final linkedOrderId = rec['order_id']?.toString();
      if (linkedOrderId != null && linkedOrderId.isNotEmpty && payload.eventType == PostgresChangeEvent.insert) {
        _liveArrivalTimestamps[linkedOrderId] = now;
      }
    } catch (_) {}
  }

  void _handleRealtimeTrigger() {
    final clientTarget = _clientIdentifier.isNotEmpty
        ? _clientIdentifier
        : StorageService.getClientIdentifier();
    if (clientTarget != null && clientTarget.isNotEmpty) {
      fetchClientOrders(clientTarget, true);
    } else {
      fetchOrders(silent: true);
    }
  }

  /// Pedidos pendientes disponibles dentro del rango del repartidor y tiendas afiliadas
  List<OrderModel> get nearbyPendingOrders {
    final list = _orders.where((order) {
      final s = order.status.toLowerCase();
      final isPendingStatus = s == 'pending' ||
          s == 'pendiente' ||
          s == 'creada' ||
          s == 'ready' ||
          s == 'listo';

      final isUnassigned = order.courierId == null ||
          order.courierId == '' ||
          order.courierId == 'sin_asignar' ||
          order.courierId == 'unassigned' ||
          order.courierId == 'none';

      final isFinished = s == 'delivered' ||
          s == 'entregado' ||
          s == 'entregada' ||
          s == 'canceled' ||
          s == 'cancelado';

      if (!isPendingStatus || !isUnassigned || isFinished) return false;
      if (!_matchesAffiliatedCompany(order.companyId)) return false;

      // 1. FILTRO DE CADUCIDAD: Pedidos con más de 45 min o días anteriores caducaron
      if (order.isExpired) return false;

      // 2. FILTRO DE DISTANCIA: Cobertura metropolitana amplia (35 km) para pruebas y despacho
      final distBranch = order.distanceToBranch(_courierLat, _courierLng);
      final distCustomer = order.distanceToCustomer(_courierLat, _courierLng);
      final minDistance = distBranch < distCustomer ? distBranch : distCustomer;

      return minDistance <= 35.0;
    }).toList();

    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  /// Contador en tiempo real de pedidos pendientes dentro del radio de 5 km
  int get nearbyPendingCount => nearbyPendingOrders.length;

  /// Pedido activo que el repartidor está entregando actualmente (exclusivo para este repartidor)
  OrderModel? get activeOrder {
    // 1. Pedido marcado como activo en la sesión actual
    if (_activeOrderId != null) {
      for (final o in _orders) {
        if (o.id == _activeOrderId && o.isInRoute) {
          return o;
        }
      }
    }

    // 2. Pedidos en ruta asignados al ID del repartidor actual
    final targetId = _currentCourierId ?? _supabase?.auth.currentUser?.id;
    if (targetId != null && targetId.isNotEmpty) {
      for (final o in _orders) {
        if (o.isInRoute && o.courierId == targetId) {
          _activeOrderId ??= o.id;
          return o;
        }
      }
    }

    return null;
  }

  /// Evalúa pedidos activos (notificación permanente) y nuevos servicios para repartidores activos
  void _checkIncomingNearbyAlert() {
    final currentActive = activeOrder;
    if (currentActive != null) {
      if (_incomingAlertOrder != null) {
        _incomingAlertOrder = null;
      }
      NotificationService.instance.syncPermanentActiveOrderNotification(
        currentActive,
        isCollected: _isPackageCollected,
      );

      // Si el broker asignó manualmente este pedido al repartidor, disparar alerta directa
      if (currentActive.isAssigned && !_brokerAssignedNotifiedIds.contains(currentActive.id)) {
        _brokerAssignedNotifiedIds.add(currentActive.id);
        _liveArrivalTimestamps.putIfAbsent(currentActive.id, () => DateTime.now());
        try {
          HapticFeedback.heavyImpact();
          SystemSound.play(SystemSoundType.alert);
        } catch (_) {}
        NotificationService.instance.showNewAffiliatedServiceNotification(
          currentActive,
          assignedByBroker: true,
        );
      }
      return;
    }

    if (_isPackageCollected) {
      _isPackageCollected = false;
    }
    NotificationService.instance.syncPermanentActiveOrderNotification(null);

    // Solo los repartidores activos (en línea) reciben alertas de servicios nuevos de tiendas afiliadas
    if (!_isCourierOnline) {
      if (_incomingAlertOrder != null) {
        _incomingAlertOrder = null;
        notifyListeners();
      }
      return;
    }

    if (_incomingAlertOrder != null) return;

    final nearby = nearbyPendingOrders;
    for (final order in nearby) {
      if (!_notifiedOrderIds.contains(order.id) && !_dismissedOrderIds.contains(order.id)) {
        _liveArrivalTimestamps.putIfAbsent(
          order.id,
          () => order.isRecentArrival ? order.createdAt : DateTime.now(),
        );
        _incomingAlertOrder = order;
        _notifiedOrderIds.add(order.id);

        try {
          HapticFeedback.heavyImpact();
          SystemSound.play(SystemSoundType.alert);
        } catch (_) {}

        NotificationService.instance.showNewAffiliatedServiceNotification(order);

        notifyListeners();
        break;
      }
    }
  }

  /// Descarta la alerta del pedido actual (manual o por expiración de cuenta regresiva)
  void dismissIncomingAlert({bool permanently = true}) {
    if (_incomingAlertOrder != null && permanently) {
      _dismissedOrderIds.add(_incomingAlertOrder!.id);
    }
    _incomingAlertOrder = null;
    notifyListeners();
  }

  /// Permite forzar la activación de una alerta de pedido entrante
  void triggerIncomingOrderAlert(OrderModel order) {
    _incomingAlertOrder = order;
    _notifiedOrderIds.add(order.id);
    try {
      HapticFeedback.heavyImpact();
      SystemSound.play(SystemSoundType.alert);
    } catch (_) {}
    notifyListeners();
  }

  /// Reinicia el registro de pedidos notificados
  void resetAlertedOrders() {
    _notifiedOrderIds.clear();
    _dismissedOrderIds.clear();
    _incomingAlertOrder = null;
    notifyListeners();
  }

  List<OrderModel> get filteredOrders {
    return _orders.where((order) {
      final matchesFilter = switch (_selectedFilter) {
        'in_route' => order.status == 'in_route' || order.status == 'en_camino',
        'ready' => order.status == 'ready' || order.status == 'pending',
        'delivered' => order.status == 'delivered' || order.status == 'entregado',
        _ => true,
      };

      final matchesSearch = _searchQuery.isEmpty ||
          order.id.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          order.customerName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          order.deliveryAddress.toLowerCase().contains(_searchQuery.toLowerCase());

      return matchesFilter && matchesSearch;
    }).toList();
  }

  int get countInRoute =>
      _orders.where((o) => o.status == 'in_route' || o.status == 'en_camino').length;
  int get countReady => nearbyPendingCount;
  int get countDelivered =>
      _orders.where((o) => o.status == 'delivered' || o.status == 'entregado').length;

  Future<List<OrderModel>> _enrichOrdersWithCourierProfiles(
    List<OrderModel> orders,
    SupabaseClient? client,
  ) async {
    if (orders.isEmpty || client == null) return orders;

    final missingIds = <String>{};
    for (final o in orders) {
      final cid = o.courierId?.trim() ?? '';
      if (cid.isNotEmpty && !_courierProfileCache.containsKey(cid)) {
        missingIds.add(cid);
      }
    }

    if (missingIds.isNotEmpty) {
      try {
        final rows = await client
            .from('repartidores')
            .select('id_repartidor, name, driver_photos')
            .inFilter('id_repartidor', missingIds.toList());
        for (final row in rows) {
          final id = (row['id_repartidor'] ?? '').toString().trim();
          if (id.isEmpty) continue;
          final name = (row['name'] ?? 'Repartidor').toString().trim();
          String? photo;
          final rawPhotos = row['driver_photos'];
          if (rawPhotos is List) {
            for (final p in rawPhotos) {
              final s = p?.toString().trim() ?? '';
              if (s.isNotEmpty) {
                photo = s;
                break;
              }
            }
          } else if (rawPhotos is String && rawPhotos.trim().isNotEmpty) {
            photo = rawPhotos.trim();
          }
          _courierProfileCache[id] = (name: name, photoUrl: photo);
        }
      } catch (e) {
        debugPrint('Nota al consultar perfiles de repartidores: $e');
      }
    }

    return orders.map((o) {
      final cid = o.courierId?.trim() ?? '';
      if (cid.isEmpty) return o;
      final cached = _courierProfileCache[cid];
      if (cached == null) return o;
      return o.copyWith(
        courierName: (o.courierName != null && o.courierName!.isNotEmpty)
            ? o.courierName
            : cached.name,
        courierPhotoUrl: (o.courierPhotoUrl != null && o.courierPhotoUrl!.isNotEmpty)
            ? o.courierPhotoUrl
            : cached.photoUrl,
      );
    }).toList();
  }

  /// Sincroniza el perfil visual (nombre y foto) del repartidor activo en caché
  void cacheCourierProfile({
    required String courierId,
    required String name,
    String? photoUrl,
  }) {
    final cid = courierId.trim();
    if (cid.isEmpty) return;
    _courierProfileCache[cid] = (
      name: name.trim().isNotEmpty ? name.trim() : 'Repartidor',
      photoUrl: (photoUrl != null && photoUrl.trim().isNotEmpty) ? photoUrl.trim() : null,
    );
  }

  /// Carga los pedidos en tiempo real desde la tabla 'deliveries' de Supabase
  Future<void> fetchOrders({
    bool silent = false,
    double? courierLat,
    double? courierLng,
    String? courierId,
  }) async {
    if (courierLat != null) _courierLat = courierLat;
    if (courierLng != null) _courierLng = courierLng;
    if (courierId != null) _currentCourierId = courierId;

    if (!silent) {
      _isLoading = true;
      notifyListeners();
    }

    try {
      final client = _supabase;
      if (client == null) {
        if (_orders.isEmpty) _orders = [];
        _isLoading = false;
        notifyListeners();
        return;
      }

      // Consulta sucursales para enriquecer con coordenadas reales de recogida
      final Map<String, Map<String, dynamic>> sucursalesMap = {};
      try {
        final List<dynamic> sucursalesData = await client.from('Sucursales').select();
        for (final item in sucursalesData) {
          if (item is Map) {
            final sMap = Map<String, dynamic>.from(item);
            final idEmpresa = sMap['IDEmpresa']?.toString();
            final idSucursal = sMap['IDSucursal']?.toString();
            if (idEmpresa != null && idEmpresa.isNotEmpty) {
              sucursalesMap[idEmpresa] = sMap;
            }
            if (idSucursal != null && idSucursal.isNotEmpty) {
              sucursalesMap[idSucursal] = sMap;
            }
          }
        }
      } catch (e) {
        debugPrint('Consulta opcional de Sucursales: $e');
      }

      // 1. Consulta en tiempo real a la tabla 'deliveries'
      List<dynamic> deliveriesData = [];
      try {
        deliveriesData = await client
            .from('deliveries')
            .select()
            .order('id', ascending: false);
      } catch (e) {
        debugPrint('Error fetching deliveries from Supabase: $e');
      }

      // 2. Consulta en tiempo real a la tabla 'ordenes' (para sincronizar POS Web de forma instantánea)
      List<dynamic> ordenesData = [];
      try {
        ordenesData = await client
            .from('ordenes')
            .select()
            .order('id', ascending: false)
            .limit(50);
      } catch (e) {
        debugPrint('Consulta opcional de ordenes: $e');
      }

      final Map<String, OrderModel> consolidatedMap = {};

      for (final data in deliveriesData) {
        if (data is Map) {
          final map = Map<String, dynamic>.from(data);
          final idEmpresa = map['idEmpresa']?.toString();
          final idSucursal = map['idSucursal']?.toString();
          final sucursal = sucursalesMap[idEmpresa] ?? sucursalesMap[idSucursal];
          if (sucursal != null) {
            map['NombreSucursal'] ??= sucursal['NombreSucursal'];
            map['DireccionSucursal'] ??= sucursal['DireccionSucursal'];
            map['branch_lat'] ??= sucursal['Latitud'];
            map['branch_lng'] ??= sucursal['Longitud'];
          }
          final model = OrderModel.fromJson(map);
          consolidatedMap[model.id] = model;
          if (map['order_id'] != null && map['order_id'].toString().isNotEmpty) {
            consolidatedMap[map['order_id'].toString()] = model;
          }
        }
      }

      for (final data in ordenesData) {
        if (data is Map) {
          final map = Map<String, dynamic>.from(data);
          final orderId = (map['id'] ?? '').toString();
          if (orderId.isNotEmpty) {
            final idEmpresa = map['id_empresa']?.toString();
            final idSucursal = map['id_sucursal']?.toString();
            final sucursal = sucursalesMap[idEmpresa] ?? sucursalesMap[idSucursal];
            if (sucursal != null) {
              map['NombreSucursal'] ??= sucursal['NombreSucursal'];
              map['DireccionSucursal'] ??= sucursal['DireccionSucursal'];
              map['branch_lat'] ??= sucursal['Latitud'];
              map['branch_lng'] ??= sucursal['Longitud'];
            }
            final model = OrderModel.fromJson(map);
            final existing = consolidatedMap[orderId];
            if (existing == null) {
              consolidatedMap[model.id] = model;
            } else if (existing.customerEmail == null && model.customerEmail != null) {
              consolidatedMap[orderId] = existing.copyWith(customerEmail: model.customerEmail);
            }
          }
        }
      }

      // Preservar estado local más avanzado si sigue activo, sin pisar entregas ya completadas en BD
      if (_activeOrderId != null) {
        for (final o in _orders) {
          if (o.id == _activeOrderId && o.isInRoute) {
            final dbRow = consolidatedMap[_activeOrderId!];
            if (dbRow == null) {
              consolidatedMap[_activeOrderId!] = o;
            } else if (dbRow.isActive && o.courierStepIndex > dbRow.courierStepIndex) {
              consolidatedMap[_activeOrderId!] = o.copyWith(
                customerEmail: o.customerEmail ?? dbRow.customerEmail,
              );
            }
            break;
          }
        }
      }

      final seenIds = <String>{};
      final consolidatedList =
          consolidatedMap.values.where((o) => seenIds.add(o.id)).toList();
      _orders = await _enrichOrdersWithCourierProfiles(consolidatedList, client);
      _checkIncomingNearbyAlert();
    } catch (e) {
      debugPrint('Error consolidando pedidos de Supabase: $e');
      if (_orders.isEmpty) {
        _orders = [];
      }
    }

    _isLoading = false;
    notifyListeners();
  }

  /// Permite al repartidor reclamar un pedido disponible dentro de su rango
  Future<bool> claimOrder({
    required String orderId,
    required String courierId,
  }) async {
    try {
      final client = _supabase;
      _currentCourierId = courierId;
      _activeOrderId = orderId;
      _isPackageCollected = false;
      if (_incomingAlertOrder?.id == orderId) {
        _incomingAlertOrder = null;
      }

      // Actualización optimista local inmediata
      final index = _orders.indexWhere((o) => o.id == orderId);
      if (index != -1) {
        _orders[index] = _orders[index].copyWith(
          courierId: courierId,
          status: 'in_route',
        );
        NotificationService.instance.syncPermanentActiveOrderNotification(
          _orders[index],
          isCollected: false,
          force: true,
        );
        notifyListeners();
      }

      if (client != null) {
        // 1. Actualizar en tabla deliveries (columnas válidas: driver_id, id_repartidor, status)
        try {
          await client.from('deliveries').update({
            'driver_id': courierId,
            'id_repartidor': courierId,
            'status': 'transit',
          }).eq('id', orderId);
        } catch (e) {
          debugPrint('Nota al reclamar en deliveries con ambas columnas: $e');
          try {
            await client.from('deliveries').update({
              'driver_id': courierId,
              'status': 'transit',
            }).eq('id', orderId);
          } catch (_) {}
        }

        // 2. Actualizar en tabla ordenes si aplica (columnas válidas: repartidor_id, estado)
        final ordId = orderId.startsWith('del-') ? orderId.replaceFirst('del-', 'ord-') : orderId;
        try {
          await client.from('ordenes').update({
            'repartidor_id': courierId,
            'estado': 'en_camino',
          }).eq('id', ordId);
        } catch (_) {}
      }

      // Sincronizar con la BD sin perder el estado activo
      await fetchOrders(silent: true, courierId: courierId);
      return true;
    } catch (e) {
      debugPrint('Error claiming delivery $orderId: $e');
      return false;
    }
  }

  /// Política estricta: ningún pedido activo o asignado puede ser cancelado.
  Future<bool> cancelOrderAssignment({
    required String orderId,
    required String courierId,
    required String reason,
  }) async {
    debugPrint('Política de seguridad: cancelación bloqueada para pedido #$orderId');
    return false;
  }

  /// Actualiza el estado de la entrega en Supabase conforme el conductor avanza manualmente.
  /// Bloquea transiciones de cancelación y envía correo al cliente cuando el pedido ya llegó.
  Future<bool> updateStatus(String orderId, String newStatus) async {
    final normalizedNew = newStatus.toLowerCase().trim();
    if (normalizedNew == 'canceled' ||
        normalizedNew == 'cancelled' ||
        normalizedNew == 'cancelado' ||
        normalizedNew == 'cancelada') {
      debugPrint('Política de seguridad: no se permite cancelar pedidos ($orderId).');
      return false;
    }

    try {
      final client = _supabase;
      final userId = _currentCourierId ?? client?.auth.currentUser?.id;

      String dbDeliveryStatus = normalizedNew;
      String dbOrderEstado = normalizedNew;
      if (normalizedNew == 'picking_up' ||
          normalizedNew == 'recolectando' ||
          normalizedNew == 'en_tienda') {
        dbDeliveryStatus = 'picking_up';
        dbOrderEstado = 'lista';
        _isPackageCollected = false;
      } else if (normalizedNew == 'in_route' || normalizedNew == 'transit') {
        dbDeliveryStatus = 'transit';
        dbOrderEstado = 'en_camino';
        _isPackageCollected = true;
      } else if (normalizedNew == 'arrived' || normalizedNew == 'ya_llego') {
        dbDeliveryStatus = 'arrived';
        dbOrderEstado = 'en_camino';
        _isPackageCollected = true;
      } else if (normalizedNew == 'delivered') {
        dbDeliveryStatus = 'delivered';
        dbOrderEstado = 'entregada';
        _isPackageCollected = false;
        if (_activeOrderId == orderId) {
          _activeOrderId = null;
        }
      }

      final index = _orders.indexWhere((o) => o.id == orderId);
      OrderModel? updatedOrder;
      if (index != -1) {
        updatedOrder = _orders[index].copyWith(status: normalizedNew);
        _orders[index] = updatedOrder;
        if (normalizedNew == 'delivered') {
          NotificationService.instance.syncPermanentActiveOrderNotification(null);
        } else {
          NotificationService.instance.syncPermanentActiveOrderNotification(
            updatedOrder,
            isCollected: _isPackageCollected,
            force: true,
          );
        }
        notifyListeners();
      }

      try {
        await client?.from('deliveries').update({
          'status': dbDeliveryStatus,
          if ((dbDeliveryStatus == 'transit' ||
                  dbDeliveryStatus == 'picking_up' ||
                  dbDeliveryStatus == 'arrived') &&
              userId != null) ...{
            'driver_id': userId,
            'id_repartidor': userId,
          },
        }).eq('id', orderId);
      } catch (_) {}

      final ordId = orderId.startsWith('del-') ? orderId.replaceFirst('del-', 'ord-') : orderId;
      try {
        await client?.from('ordenes').update({
          'estado': dbOrderEstado,
          if (userId != null && dbOrderEstado == 'en_camino') 'repartidor_id': userId,
        }).eq('id', ordId);
      } catch (_) {}

      // Si el conductor marcó que el pedido ya llegó, enviar correo al cliente
      bool emailDispatched = false;
      if ((normalizedNew == 'arrived' || normalizedNew == 'delivered') && updatedOrder != null) {
        final enrichedOrder = await _enrichOrderWithCustomerEmail(updatedOrder, client, ordId);
        if (!EmailService.instance.hasSentArrivalEmail(enrichedOrder.id)) {
          emailDispatched = await EmailService.instance.sendCustomerArrivalEmail(enrichedOrder);
          if (emailDispatched && client != null) {
            try {
              await client
                  .from('deliveries')
                  .update({'review': 'arrival_email_sent'})
                  .eq('id', orderId);
            } catch (_) {}
          }
        } else {
          emailDispatched = true;
        }
      }

      if (updatedOrder != null) {
        _emitStatusNotificationEvent(updatedOrder, emailDispatched: emailDispatched);
      }

      return true;
    } catch (e) {
      debugPrint('Error updating delivery status: $e');
      return false;
    }
  }

  Future<OrderModel> _enrichOrderWithCustomerEmail(
    OrderModel order,
    SupabaseClient? client,
    String ordId,
  ) async {
    if (order.customerEmail != null && order.customerEmail!.contains('@')) {
      return order;
    }
    if (client == null) return order;

    try {
      final ordRow = await client
          .from('ordenes')
          .select('cliente_email, email, correo')
          .eq('id', ordId)
          .maybeSingle();
      if (ordRow != null) {
        final found = (ordRow['cliente_email'] ?? ordRow['email'] ?? ordRow['correo'])?.toString().trim();
        if (found != null && found.contains('@')) {
          return order.copyWith(customerEmail: found.toLowerCase());
        }
      }
    } catch (_) {}

    try {
      final delRow = await client
          .from('deliveries')
          .select('mail, email, correo')
          .eq('id', order.id)
          .maybeSingle();
      if (delRow != null) {
        final found = (delRow['mail'] ?? delRow['email'] ?? delRow['correo'])?.toString().trim();
        if (found != null && found.contains('@')) {
          return order.copyWith(customerEmail: found.toLowerCase());
        }
      }
    } catch (_) {}

    final storedClient = StorageService.getClientIdentifier();
    if (storedClient != null && storedClient.contains('@')) {
      return order.copyWith(customerEmail: storedClient.trim().toLowerCase());
    }
    return order;
  }

  void _emitStatusNotificationEvent(
    OrderModel order, {
    bool emailDispatched = false,
    bool showLocalNotification = false,
  }) {
    final event = OrderStatusNotificationEvent(
      orderId: order.id,
      displayId: order.displayId,
      status: order.status,
      title: order.statusDisplayTitle,
      description: order.statusDescription,
      emailDispatched: emailDispatched,
      timestamp: DateTime.now(),
    );
    _statusEvents.insert(0, event);
    if (_statusEvents.length > 20) {
      _statusEvents.removeRange(20, _statusEvents.length);
    }
    _latestUnseenClientEvent = event;
    if (showLocalNotification) {
      NotificationService.instance.showOrderStatusUpdateNotification(order);
    }
    notifyListeners();
  }

  void _evaluateClientStatusNotifications(List<OrderModel> nextOrders) {
    if (!_hasSeededClientStatuses) {
      for (final o in nextOrders) {
        _lastKnownClientStatuses[o.id] = o.status.toLowerCase();
      }
      _hasSeededClientStatuses = true;
      return;
    }

    for (final o in nextOrders) {
      final nextStatus = o.status.toLowerCase();
      final prevStatus = _lastKnownClientStatuses[o.id];
      _lastKnownClientStatuses[o.id] = nextStatus;

      if (prevStatus != null && prevStatus != nextStatus) {
        _emitStatusNotificationEvent(
          o,
          emailDispatched: nextStatus == 'arrived' || nextStatus == 'delivered',
          showLocalNotification: true,
        );
      }
    }
  }

  /// Registra la prueba de entrega (firma, persona que recibe) y marca entregada
  Future<bool> registerProofOfDelivery({
    required String orderId,
    required String signature,
    required String receivedBy,
    String? photoUrl,
  }) async {
    try {
      final client = _supabase;
      final now = DateTime.now();
      final deliveredTimeStr =
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

      if (_activeOrderId == orderId) {
        _activeOrderId = null;
        _isPackageCollected = false;
      }
      NotificationService.instance.syncPermanentActiveOrderNotification(null);

      final index = _orders.indexWhere((o) => o.id == orderId);
      if (index != -1) {
        _orders[index] = _orders[index].copyWith(
          status: 'delivered',
          proofSignature: signature,
          proofReceivedBy: receivedBy,
          proofPhotoUrl: photoUrl,
        );
        notifyListeners();
      }

      try {
        await client?.from('deliveries').update({
          'status': 'delivered',
          'delivered_time': deliveredTimeStr,
        }).eq('id', orderId);
      } catch (_) {}

      final ordId = orderId.startsWith('del-') ? orderId.replaceFirst('del-', 'ord-') : orderId;
      try {
        await client?.from('ordenes').update({
          'estado': 'entregada',
        }).eq('id', ordId);
      } catch (_) {}

      // Registrar acumulado financiero en tabla 'finances' (Paso 5 y 6 del modelo)
      try {
        final orderObj = index != -1 ? _orders[index] : null;
        if (orderObj != null && !EmailService.instance.hasSentArrivalEmail(orderObj.id)) {
          final enriched = await _enrichOrderWithCustomerEmail(orderObj, client, ordId);
          await EmailService.instance.sendCustomerArrivalEmail(enriched);
        }
        final courierId = orderObj?.courierId ?? _currentCourierId ?? client?.auth.currentUser?.id;
        if (orderObj != null && courierId != null && courierId.isNotEmpty) {
          await client?.from('finances').insert({
            'order_id': orderId,
            'driver_id': courierId,
            'total_charged': orderObj.shippingCost,
            'driver_earnings': orderObj.deliveryFee,
            'broker_commission': (orderObj.shippingCost - orderObj.deliveryFee).clamp(0.0, 999999.0),
            'created_at': now.toIso8601String(),
          });
        }
      } catch (e) {
        debugPrint('Nota al registrar en finances: $e');
      }

      await fetchOrders(silent: true);
      return true;
    } catch (e) {
      debugPrint('Error registering proof of delivery: $e');
      return false;
    }
  }

  /// Genera un pedido de prueba simulado cerca de la posición actual del repartidor (< 1 km)
  Future<OrderModel> simulateOrder({
    double? customLat,
    double? customLng,
    String? customerName,
    String? storeName,
    List<OrderItem>? items,
  }) async {
    final targetLat = customLat ?? _courierLat;
    final targetLng = customLng ?? _courierLng;
    final now = DateTime.now();
    final orderId = 'del-${now.millisecondsSinceEpoch}';

    // Sucursal de recolección a ~350 metros y destino de entrega a ~650 metros
    final pickupLat = targetLat + 0.0030;
    final pickupLng = targetLng - 0.0020;
    final deliveryLat = targetLat - 0.0032;
    final deliveryLng = targetLng + 0.0022;

    final orderItems = items ?? [
      OrderItem(name: 'Pizza Especial Tostipizza Familiar', quantity: 1, unitPrice: 200.0),
      OrderItem(name: 'Papas Gajo Sazonadas', quantity: 1, unitPrice: 55.0),
      OrderItem(name: 'Refresco 2L', quantity: 1, unitPrice: 40.0),
    ];

    final newOrder = OrderModel(
      id: orderId,
      customerName: customerName ?? 'Andrea Morales (Cliente Prueba)',
      customerPhone: '5521993411',
      deliveryAddress: 'Av. Valle del Arno 124, Valle de Aragón',
      deliveryNotes: 'Tocar timbre 4B o dejar con vigilancia',
      branchName: storeName ?? 'Pizzas Tostipizza (Valle de Aragón)',
      branchAddress: 'Av. Central 89, Valle de Aragón',
      status: 'pending',
      paymentMethod: 'cash',
      isPaid: false,
      items: orderItems,
      subtotal: 230.0,
      deliveryFee: 65.0,
      shippingCost: 65.0,
      total: 295.0,
      estimatedDeliveryTime: '25 mins',
      deliveryPin: '4821',
      lat: deliveryLat,
      lng: deliveryLng,
      branchLat: pickupLat,
      branchLng: pickupLng,
      createdAt: now,
    );

    // 1. Agregar a la lista local inmediatamente para que el radar lo muestre al instante
    _orders = [newOrder, ..._orders.where((o) => o.id != orderId)];
    _incomingAlertOrder = newOrder;
    _notifiedOrderIds.add(orderId);
    try {
      HapticFeedback.heavyImpact();
      SystemSound.play(SystemSoundType.alert);
    } catch (_) {}
    notifyListeners();

    // 2. Persistir concurrentemente en Supabase ('deliveries' y 'ordenes')
    final client = _supabase;
    if (client != null) {
      try {
        await client.from('deliveries').insert({
          'id': orderId,
          'customer': newOrder.customerName,
          'address': newOrder.deliveryAddress,
          'status': 'pending',
          'lat': deliveryLat,
          'lng': deliveryLng,
          'id_repartidor': 'sin_asignar',
          'items': newOrder.itemsSummary,
          'created_time': '${now.hour}:${now.minute.toString().padLeft(2, '0')}',
          'idEmpresa': 'emp-tostipizza',
          'name': newOrder.branchName,
          'monto_envio': newOrder.shippingCost,
          'comision': newOrder.deliveryFee,
          'total': newOrder.total,
          'phone': 5521993411,
          'mail': 'andrea.morales@pideloseguro.com.mx',
        });
      } catch (e) {
        debugPrint('Nota al insertar simulación en deliveries: $e');
      }

      try {
        await client.from('ordenes').insert({
          'id': 'ord-${now.millisecondsSinceEpoch}',
          'created_at': now.toIso8601String(),
          'cliente_nombre': newOrder.customerName,
          'direccion': newOrder.deliveryAddress,
          'telefono': newOrder.customerPhone,
          'total': newOrder.total,
          'estado': 'creada',
          'id_empresa': 'emp-tostipizza',
          'tipo_entrega': 'a_domicilio',
          'repartidor_id': null,
          'lat': deliveryLat,
          'lng': deliveryLng,
          'productos': newOrder.items.map((i) => {
            'name': i.name,
            'price': i.unitPrice,
            'quantity': i.quantity,
          }).toList(),
        });
      } catch (e) {
        debugPrint('Nota al insertar simulación en ordenes: $e');
      }
    }

    return newOrder;
  }

  String _clientIdentifier = '';
  String get clientIdentifier => _clientIdentifier;

  /// Consulta en Supabase ('ordenes', 'deliveries' y 'orders') combinando:
  /// 1. Órdenes en vivo / activas (creadas, preparando, en camino)
  /// 2. Historial de entregas (deliveries finalizadas)
  /// Filtrado estrictamente por el número de teléfono o correo del cliente.
  Future<List<OrderModel>> checkOrdersByPhoneOrEmail(String input, {bool silent = false}) async {
    if (!silent) {
      _isLoading = true;
      notifyListeners();
    }

    try {
      final client = _supabase;
      if (client == null) {
        if (!silent) {
          _isLoading = false;
          notifyListeners();
        }
        return [];
      }

      final trimmed = input.trim();
      if (trimmed.isEmpty) {
        _isLoading = false;
        notifyListeners();
        return [];
      }

      final isEmail = trimmed.contains('@');
      final List<Map<String, dynamic>> rawRecords = [];

      if (!isEmail) {
        // Normalización del teléfono
        final cleanDigits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
        final last10Digits = cleanDigits.length >= 10
            ? cleanDigits.substring(cleanDigits.length - 10)
            : cleanDigits;

        if (last10Digits.isNotEmpty) {
          final phoneNum = int.tryParse(last10Digits);
          final fullPhoneNum = int.tryParse(cleanDigits);
          final withPlus52 = '+52$last10Digits';
          final with52 = '52$last10Digits';

          // 1. CONSULTAR ÓRDENES EN VIVO / ACTIVAS (Tabla 'ordenes')
          try {
            final List<dynamic> ordenesData = await client
                .from('ordenes')
                .select('*')
                .or('telefono.eq.$last10Digits,telefono.eq.$cleanDigits,telefono.eq.$withPlus52,telefono.eq.$with52,telefono.ilike.%$last10Digits%')
                .order('created_at', ascending: false);
            for (final item in ordenesData) {
              if (item is Map) {
                rawRecords.add(Map<String, dynamic>.from(item));
              }
            }
          } catch (e) {
            debugPrint('Consulta ordenes por telefono: $e');
          }

          // 2. CONSULTAR HISTORIAL DE ENTREGAS Y SERVICIOS ASIGNADOS (Tabla 'deliveries')
          try {
            List<dynamic> deliveriesData = [];
            var query = client.from('deliveries').select('*');
            if (phoneNum != null && fullPhoneNum != null && phoneNum != fullPhoneNum) {
              deliveriesData = await query
                  .or('phone.eq.$phoneNum,phone.eq.$fullPhoneNum')
                  .order('id', ascending: false);
            } else if (phoneNum != null) {
              deliveriesData = await query
                  .eq('phone', phoneNum)
                  .order('id', ascending: false);
            } else {
              deliveriesData = await query
                  .or('phone.eq.$cleanDigits,phone.eq.$last10Digits')
                  .order('id', ascending: false);
            }
            for (final item in deliveriesData) {
              if (item is Map) {
                rawRecords.add(Map<String, dynamic>.from(item));
              }
            }
          } catch (e) {
            debugPrint('Consulta deliveries por phone: $e');
          }

          // 3. CONSULTAR TABLA 'orders' (Fallback si existen órdenes en el esquema alterno)
          try {
            final List<dynamic> ordersData = await client
                .from('orders')
                .select('*')
                .or('phone.eq.$trimmed,phone.eq.$cleanDigits,phone.eq.$last10Digits,phone.eq.$withPlus52,customer_phone.eq.$last10Digits')
                .order('created_at', ascending: false);
            for (final item in ordersData) {
              if (item is Map) {
                rawRecords.add(Map<String, dynamic>.from(item));
              }
            }
          } catch (_) {}
        }
      } else {
        final emailLower = trimmed.toLowerCase();

        // 1. Órdenes en vivo por correo (Tabla 'ordenes')
        try {
          final List<dynamic> ordenesData = await client
              .from('ordenes')
              .select('*')
              .or('cliente_email.eq.$emailLower,email.eq.$emailLower,correo.eq.$emailLower')
              .order('created_at', ascending: false);
          for (final item in ordenesData) {
            if (item is Map) rawRecords.add(Map<String, dynamic>.from(item));
          }
        } catch (_) {}

        // 2. Historial de entregas por correo (Tabla 'deliveries')
        try {
          final List<dynamic> deliveriesData = await client
              .from('deliveries')
              .select('*')
              .or('mail.eq.$emailLower,email.eq.$emailLower,correo.eq.$emailLower')
              .order('id', ascending: false);
          for (final item in deliveriesData) {
            if (item is Map) rawRecords.add(Map<String, dynamic>.from(item));
          }
        } catch (_) {}

        // 3. Fallback en 'orders'
        try {
          final List<dynamic> ordersData = await client
              .from('orders')
              .select('*')
              .or('email.eq.$emailLower,customer_email.eq.$emailLower')
              .order('created_at', ascending: false);
          for (final item in ordersData) {
            if (item is Map) rawRecords.add(Map<String, dynamic>.from(item));
          }
        } catch (_) {}
      }

      if (rawRecords.isNotEmpty) {
        _clientIdentifier = trimmed;
        await StorageService.saveClientIdentifier(trimmed);

        final List<OrderModel> clientOrders = [];
        final Set<String> processedKeys = {};

        for (final raw in rawRecords) {
          final order = OrderModel.fromJson(raw);

          // FILTRO ESTRICTO: Confirmar que coincida con el teléfono o correo del cliente
          if (!_orderMatchesClientFilter(order, trimmed)) {
            continue;
          }

          // Desduplicar órdenes compartidas entre 'ordenes' y 'deliveries' (por timestamp o ID limpio)
          final cleanKey = order.id
              .replaceAll('del-', '')
              .replaceAll('ord-', '')
              .replaceAll('mock-', '');

          if (!processedKeys.contains(cleanKey)) {
            processedKeys.add(cleanKey);
            clientOrders.add(order);
          } else {
            // Si ya existe la clave pero la nueva versión tiene información más completa o estatus activo, actualizar
            final existingIndex = clientOrders.indexWhere((o) =>
                o.id.replaceAll('del-', '').replaceAll('ord-', '').replaceAll('mock-', '') ==
                cleanKey);
            if (existingIndex != -1) {
              final existing = clientOrders[existingIndex];
              final mergedEmail = existing.customerEmail ?? order.customerEmail;
              // Si la nueva fila refleja un paso más avanzado del conductor (ej. picking_up / arrived) o estado activo, priorizarla
              if ((!existing.isActive && order.isActive) ||
                  (order.courierStepIndex > existing.courierStepIndex)) {
                clientOrders[existingIndex] = order.copyWith(customerEmail: mergedEmail);
              }
              // O si la existente no tenía foto/firma de entrega y la nueva sí
              else if (existing.proofPhotoUrl == null && order.proofPhotoUrl != null) {
                clientOrders[existingIndex] = order.copyWith(customerEmail: mergedEmail);
              } else if (existing.customerEmail == null && mergedEmail != null) {
                clientOrders[existingIndex] = existing.copyWith(customerEmail: mergedEmail);
              }
            }
          }
        }

        // ORDENAR: Primero las órdenes en vivo (activas), luego el historial de deliveries
        clientOrders.sort((a, b) {
          if (a.isActive && !b.isActive) return -1;
          if (!a.isActive && b.isActive) return 1;
          return b.createdAt.compareTo(a.createdAt);
        });

        _orders = await _enrichOrdersWithCourierProfiles(clientOrders, client);
        _evaluateClientStatusNotifications(_orders);
        _isLoading = false;
        notifyListeners();
        return _orders;
      }
    } catch (e) {
      debugPrint('Error en checkOrdersByPhoneOrEmail: $e');
    }

    _orders = [];
    _isLoading = false;
    notifyListeners();
    return [];
  }

  /// Verifica si una orden pertenece estrictamente al filtro del cliente (teléfono o email)
  bool _orderMatchesClientFilter(OrderModel order, String filter) {
    final trimmed = filter.trim();
    if (trimmed.isEmpty) return false;

    if (trimmed.contains('@')) {
      final emailLower = trimmed.toLowerCase();
      return (order.customerEmail?.toLowerCase() == emailLower) ||
          order.customerPhone.toLowerCase() == emailLower ||
          (order.deliveryNotes != null && order.deliveryNotes!.toLowerCase().contains(emailLower));
    }

    final cleanFilter = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
    final last10Filter = cleanFilter.length >= 10
        ? cleanFilter.substring(cleanFilter.length - 10)
        : cleanFilter;

    final cleanOrderPhone = order.customerPhone.replaceAll(RegExp(r'[^0-9]'), '');
    final last10OrderPhone = cleanOrderPhone.length >= 10
        ? cleanOrderPhone.substring(cleanOrderPhone.length - 10)
        : cleanOrderPhone;

    if (last10Filter.isNotEmpty && last10OrderPhone.isNotEmpty) {
      if (last10Filter == last10OrderPhone) return true;
      if (cleanOrderPhone.contains(last10Filter)) return true;
      if (cleanFilter.contains(last10OrderPhone)) return true;
    }

    return false;
  }

  Future<void> fetchClientOrders([String? identifier, bool silent = false]) async {
    if (!silent) {
      _isLoading = true;
      notifyListeners();
    }

    final target = identifier ??
        (_clientIdentifier.isNotEmpty
            ? _clientIdentifier
            : StorageService.getClientIdentifier());

    if (target != null && target.isNotEmpty) {
      final clientOrders = await checkOrdersByPhoneOrEmail(target, silent: silent);
      _orders = clientOrders;
      _isLoading = false;
      notifyListeners();
      return;
    }

    // Si no hay identificador de cliente, no se muestran entregas de otros usuarios
    _orders = [];
    _isLoading = false;
    notifyListeners();
  }

  void addLocalOrder(OrderModel newOrder) {
    final prevIndex = _orders.indexWhere((o) => o.id == newOrder.id);
    final prevStatus = prevIndex != -1 ? _orders[prevIndex].status.toLowerCase() : null;
    _orders = [newOrder, ..._orders.where((o) => o.id != newOrder.id)];
    final nextStatus = newOrder.status.toLowerCase();
    if (_clientIdentifier.isNotEmpty || _hasSeededClientStatuses) {
      if (prevStatus != null && prevStatus != nextStatus) {
        _emitStatusNotificationEvent(
          newOrder,
          emailDispatched: nextStatus == 'arrived' || nextStatus == 'delivered',
          showLocalNotification: true,
        );
      }
      _lastKnownClientStatuses[newOrder.id] = nextStatus;
    }
    notifyListeners();
  }

  void setFilter(String filter) {
    _selectedFilter = filter;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }
}
