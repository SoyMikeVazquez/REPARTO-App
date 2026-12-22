import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../../models/order_model.dart';

/// Servicio centralizado de notificaciones locales (OS Android / iOS / macOS).
/// Mantiene una notificación permanente mientras el repartidor tiene un pedido activo
/// y notifica en tiempo real a los repartidores activos cuando llega un servicio nuevo.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static const int _permanentOrderNotificationId = 1001;
  static const String _permanentChannelId = 'reparto_active_order_permanent';
  static const String _permanentChannelName = 'Pedido Activo Permanente';
  static const String _permanentChannelDesc =
      'Notificación fija mientras tienes un pedido asignado o en curso.';

  static const String _incomingChannelId = 'reparto_new_services';
  static const String _incomingChannelName = 'Servicios de Tiendas Afiliadas';
  static const String _incomingChannelDesc =
      'Alertas en tiempo real de nuevos servicios dados de alta por tiendas afiliadas o asignados por el broker.';

  static const String _clientStatusChannelId = 'reparto_client_order_status';
  static const String _clientStatusChannelName = 'Estatus de tu Pedido';
  static const String _clientStatusChannelDesc =
      'Notificaciones en vivo cada vez que el repartidor avanza el proceso de tu pedido.';

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  final StreamController<String?> _tapController = StreamController<String?>.broadcast();

  Stream<String?> get onNotificationTap => _tapController.stream;

  bool _initialized = false;
  bool _channelsCreated = false;
  String? _lastPermanentStateKey;
  String? _lastPermanentOrderId;

  bool get _isRunningInTest {
    if (kIsWeb) return false;
    try {
      final bindingName = WidgetsBinding.instance.runtimeType.toString();
      return bindingName.contains('TestWidgetsFlutterBinding') ||
          bindingName.contains('AutomatedTestWidgetsFlutterBinding');
    } catch (_) {
      return true;
    }
  }

  Future<void> init() async {
    if (_initialized || kIsWeb || _isRunningInTest) return;

    try {
      const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinSettings = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestSoundPermission: true,
        requestBadgePermission: true,
        defaultPresentAlert: true,
        defaultPresentSound: true,
        defaultPresentBadge: true,
        defaultPresentBanner: true,
        defaultPresentList: true,
      );

      const settings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
        macOS: darwinSettings,
      );

      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (NotificationResponse response) {
          _tapController.add(response.payload);
        },
      );

      await _ensureAndroidChannels();
      _initialized = true;
    } catch (e) {
      debugPrint('NotificationService init note: $e');
    }
  }

  Future<void> _ensureAndroidChannels() async {
    if (_channelsCreated || kIsWeb || _isRunningInTest) return;
    try {
      final androidPlugin = _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlugin != null) {
        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            _permanentChannelId,
            _permanentChannelName,
            description: _permanentChannelDesc,
            importance: Importance.max,
            playSound: true,
            enableVibration: true,
          ),
        );
        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            _incomingChannelId,
            _incomingChannelName,
            description: _incomingChannelDesc,
            importance: Importance.max,
            playSound: true,
            enableVibration: true,
          ),
        );
        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            _clientStatusChannelId,
            _clientStatusChannelName,
            description: _clientStatusChannelDesc,
            importance: Importance.max,
            playSound: true,
            enableVibration: true,
          ),
        );
      }
      _channelsCreated = true;
    } catch (e) {
      debugPrint('NotificationService channels note: $e');
    }
  }

  Future<void> requestPermissions() async {
    if (kIsWeb || _isRunningInTest) return;
    await init();
    try {
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();

      await _plugin
          .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, badge: true, sound: true);

      await _plugin
          .resolvePlatformSpecificImplementation<MacOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, badge: true, sound: true);
    } catch (e) {
      debugPrint('NotificationService permission note: $e');
    }
  }

  /// Mantiene o actualiza la notificación permanente mientras haya un pedido activo.
  /// Solo se limpia cuando [activeOrder] es null (entregado o finalizado).
  Future<void> syncPermanentActiveOrderNotification(
    OrderModel? activeOrder, {
    bool isCollected = false,
    bool force = false,
  }) async {
    if (kIsWeb || _isRunningInTest) return;
    await init();
    if (!_initialized) return;

    if (activeOrder == null) {
      if (_lastPermanentOrderId != null || _lastPermanentStateKey != null) {
        _lastPermanentOrderId = null;
        _lastPermanentStateKey = null;
        try {
          await _plugin.cancel(id: _permanentOrderNotificationId);
        } catch (e) {
          debugPrint('NotificationService cancel permanent note: $e');
        }
      }
      return;
    }

    final stateKey = '${activeOrder.id}|${activeOrder.status}|$isCollected';
    if (!force && _lastPermanentStateKey == stateKey) {
      return;
    }

    final isSameOrder = _lastPermanentOrderId == activeOrder.id;
    _lastPermanentOrderId = activeOrder.id;
    _lastPermanentStateKey = stateKey;

    final title = activeOrder.isArrived
        ? 'Pedido Activo #${activeOrder.displayId} • ¡En punto de entrega!'
        : isCollected || activeOrder.courierStepIndex >= 2
            ? 'Pedido Activo #${activeOrder.displayId} • En camino al cliente'
            : activeOrder.isPickingUp
                ? 'Pedido Activo #${activeOrder.displayId} • Recolectando en ${activeOrder.branchName}'
                : (activeOrder.isAssigned
                    ? 'Pedido Asignado #${activeOrder.displayId} • ${activeOrder.branchName}'
                    : 'Pedido Activo #${activeOrder.displayId} • Recolección en tienda');

    final body = activeOrder.isArrived
        ? 'Llegaste al domicilio de ${activeOrder.customerName}. Completa la firma/foto de entrega.'
        : (isCollected || activeOrder.courierStepIndex >= 2)
            ? 'Entrega a ${activeOrder.customerName} en ${activeOrder.deliveryAddress}. ${activeOrder.isPaid ? "Pagado en línea" : "Cobrar \$${activeOrder.total.toStringAsFixed(2)}"}'
            : 'Recoger en ${activeOrder.branchName} (${activeOrder.branchAddress}) → ${activeOrder.customerName} • +\$${activeOrder.deliveryFee.toStringAsFixed(0)}';

    final androidDetails = AndroidNotificationDetails(
      _permanentChannelId,
      _permanentChannelName,
      channelDescription: _permanentChannelDesc,
      importance: Importance.max,
      priority: Priority.high,
      ongoing: true,
      autoCancel: false,
      onlyAlertOnce: isSameOrder,
      showWhen: true,
      usesChronometer: true,
      category: AndroidNotificationCategory.service,
      color: const Color(0xFFF7340C),
      styleInformation: BigTextStyleInformation(body),
    );

    final darwinDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: !isSameOrder,
      presentBanner: true,
      presentList: true,
      subtitle: isCollected
          ? 'En tránsito hacia ${activeOrder.customerName}'
          : 'Paso 1: Recolectar en ${activeOrder.branchName}',
      threadIdentifier: 'reparto-active-${activeOrder.id}',
      interruptionLevel: InterruptionLevel.timeSensitive,
    );

    try {
      await _plugin.show(
        id: _permanentOrderNotificationId,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: androidDetails,
          iOS: darwinDetails,
          macOS: darwinDetails,
        ),
        payload: 'active_order:${activeOrder.id}',
      );
    } catch (e) {
      debugPrint('NotificationService permanent show note: $e');
    }
  }

  /// Notifica a los repartidores activos cuando se da de alta un servicio nuevo
  /// en una tienda afiliada o cuando el broker asigna un pedido manualmente.
  Future<void> showNewAffiliatedServiceNotification(
    OrderModel order, {
    bool assignedByBroker = false,
  }) async {
    if (kIsWeb || _isRunningInTest) return;
    await init();
    if (!_initialized) return;

    final notifId = 2000 + (order.id.hashCode.abs() % 100000);
    final title = assignedByBroker
        ? 'Pedido asignado manualmente • #${order.displayId}'
        : 'Nuevo servicio de tienda afiliada • ${order.branchName}';
    final body = assignedByBroker
        ? 'El broker te asignó el pedido de ${order.branchName} para ${order.customerName} (${order.deliveryAddress}). Ganancia: +\$${order.deliveryFee.toStringAsFixed(0)}'
        : '${order.itemsSummary} • Entrega en ${order.deliveryAddress} • Ganancia: +\$${order.deliveryFee.toStringAsFixed(0)}';

    final androidDetails = AndroidNotificationDetails(
      _incomingChannelId,
      _incomingChannelName,
      channelDescription: _incomingChannelDesc,
      importance: Importance.max,
      priority: Priority.max,
      playSound: true,
      enableVibration: true,
      color: const Color(0xFFF7340C),
      styleInformation: BigTextStyleInformation(body),
    );

    final darwinDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      presentBanner: true,
      presentList: true,
      subtitle: assignedByBroker ? 'Asignación directa del Broker' : order.branchName,
      threadIdentifier: 'reparto-incoming-${order.id}',
      interruptionLevel: InterruptionLevel.timeSensitive,
    );

    try {
      await _plugin.show(
        id: notifId,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: androidDetails,
          iOS: darwinDetails,
          macOS: darwinDetails,
        ),
        payload: 'incoming_order:${order.id}',
      );
    } catch (e) {
      debugPrint('NotificationService incoming show note: $e');
    }
  }

  /// Notifica al cliente cada cambio de estatus de su pedido en tiempo real.
  Future<void> showOrderStatusUpdateNotification(OrderModel order) async {
    if (kIsWeb || _isRunningInTest) return;
    await init();
    if (!_initialized) return;

    final notifId = 5000 + ('${order.id}:${order.status}'.hashCode.abs() % 100000);
    final title = 'Pedido #${order.displayId} • ${order.statusDisplayTitle}';
    final body = order.statusDescription;

    final androidDetails = AndroidNotificationDetails(
      _clientStatusChannelId,
      _clientStatusChannelName,
      channelDescription: _clientStatusChannelDesc,
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      color: const Color(0xFFF7340C),
      styleInformation: BigTextStyleInformation(body),
    );

    final darwinDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      presentBanner: true,
      presentList: true,
      subtitle: order.branchName,
      threadIdentifier: 'reparto-client-${order.id}',
      interruptionLevel: InterruptionLevel.timeSensitive,
    );

    try {
      await _plugin.show(
        id: notifId,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: androidDetails,
          iOS: darwinDetails,
          macOS: darwinDetails,
        ),
        payload: 'client_order:${order.id}',
      );
    } catch (e) {
      debugPrint('NotificationService client status note: $e');
    }
  }
}
