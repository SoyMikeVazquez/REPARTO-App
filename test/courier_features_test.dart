import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reparto_app/core/services/storage_service.dart';
import 'package:reparto_app/core/widgets/mapbox_delivery_map.dart';
import 'package:reparto_app/models/order_model.dart';
import 'package:reparto_app/providers/auth_provider.dart';
import 'package:reparto_app/providers/orders_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageService.init();
  });

  group('Courier Deliveries & Business Rules Tests', () {
    test('Order within 5 km is detected by distanceToBranch', () {
      final order = OrderModel(
        id: 'del-4',
        customerName: 'Mariana Gómez',
        customerPhone: '5519553555',
        deliveryAddress: 'Av. Álvaro Obregón 160, Roma Nte.',
        branchName: 'Pizzería Roma',
        branchAddress: 'Calle Colima 180',
        status: 'pending',
        paymentMethod: 'card',
        isPaid: true,
        items: [OrderItem(name: 'Pizza Artesanal', quantity: 1, unitPrice: 240.0)],
        subtotal: 240.0,
        deliveryFee: 45.0,
        total: 240.0,
        estimatedDeliveryTime: '30 mins',
        deliveryPin: '1234',
        lat: 19.4185,
        lng: -99.1620,
        branchLat: 19.4190,
        branchLng: -99.1610,
        createdAt: DateTime.now(),
      );

      // Repartidor en Roma Norte (19.4194, -99.1601)
      final dist = order.distanceToBranch(19.4194, -99.1601);
      expect(dist, lessThanOrEqualTo(5.0));
      expect(dist, lessThan(1.0)); // Aproximadamente 100m
    });

    test('Order farther than 5 km exceeds threshold', () {
      final orderFar = OrderModel(
        id: 'del-far',
        customerName: 'Cliente Lejano',
        customerPhone: '5512345678',
        deliveryAddress: 'Satélite, Edo Mex',
        branchName: 'Sucursal Satélite',
        branchAddress: 'Circuito Centro Comercial',
        status: 'pending',
        paymentMethod: 'cash',
        isPaid: false,
        items: [],
        subtotal: 150.0,
        deliveryFee: 60.0,
        total: 210.0,
        estimatedDeliveryTime: '50 mins',
        deliveryPin: '9999',
        lat: 19.5100,
        lng: -99.2300,
        branchLat: 19.5120,
        branchLng: -99.2320,
        createdAt: DateTime.now(),
      );

      final dist = orderFar.distanceToBranch(19.4194, -99.1601);
      expect(dist, greaterThan(5.0));
    });

    test('OrdersProvider filters nearbyPendingOrders strictly to 5.0 km', () {
      final ordersProv = OrdersProvider();
      ordersProv.updateCourierLocation(19.4194, -99.1601);

      // Verify all nearby pending orders in provider are within 5 km and unassigned
      for (final order in ordersProv.nearbyPendingOrders) {
        expect(['pending', 'ready', 'listo_para_entregar'].contains(order.status), isTrue);
        final dist = order.distanceToBranch(19.4194, -99.1601);
        expect(dist, lessThanOrEqualTo(5.0));
      }
    });

    test('Active order requires matching courier ID and active status', () {
      final ordersProv = OrdersProvider();
      ordersProv.updateCourierLocation(19.4194, -99.1601, courierId: 'drv-test');

      // Si no tiene pedido asignado a su courierId, activeOrder es null
      expect(ordersProv.activeOrder, isNull);
    });

    test('StorageService persists and retrieves exit timestamp', () async {
      final exitTime = DateTime(2026, 11, 1, 12, 0, 0);
      await StorageService.saveLastExitTime(exitTime);

      expect(StorageService.getLastExitTime(), equals(exitTime));

      await StorageService.clearLastExitTime();
      expect(StorageService.getLastExitTime(), isNull);
    });

    test('AuthProvider auto-deactivates after 15 minutes of exit on resume', () async {
      final auth = AuthProvider();
      auth.switchRole('repartidor');
      await auth.setOnlineStatus(true);
      expect(auth.isOnline, isTrue);

      // Simular que el repartidor salió de la app hace 16 minutos
      final sixteenMinutesAgo = DateTime.now().subtract(const Duration(minutes: 16));
      await StorageService.saveLastExitTime(sixteenMinutesAgo);

      // Simular que el usuario regresa a la app (resumed)
      auth.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await Future.delayed(const Duration(milliseconds: 50));

      // Debe desactivarse automáticamente
      expect(auth.isOnline, isFalse);
      expect(auth.wasAutoDeactivated, isTrue);

      // Al reconocer la notificación, el flag se limpia
      auth.acknowledgeAutoDeactivation();
      expect(auth.wasAutoDeactivated, isFalse);
    });

    test('AuthProvider stays active if user returns within 15 minutes', () async {
      final auth = AuthProvider();
      auth.switchRole('repartidor');
      await auth.setOnlineStatus(true);
      expect(auth.isOnline, isTrue);

      // Simular que el usuario salió hace solo 5 minutos
      final fiveMinutesAgo = DateTime.now().subtract(const Duration(minutes: 5));
      await StorageService.saveLastExitTime(fiveMinutesAgo);

      // Simular que regresa a la app
      auth.didChangeAppLifecycleState(AppLifecycleState.resumed);

      // Debe continuar activo
      expect(auth.isOnline, isTrue);
      expect(auth.wasAutoDeactivated, isFalse);
    });

    test('AuthProvider deactivates on cold startup if exited more than 15 minutes ago', () async {
      final twentyMinutesAgo = DateTime.now().subtract(const Duration(minutes: 20));
      await StorageService.saveCourierOnline(true);
      await StorageService.saveLastExitTime(twentyMinutesAgo);

      final auth = AuthProvider();
      await Future.delayed(const Duration(milliseconds: 50));

      expect(auth.isOnline, isFalse);
      expect(auth.wasAutoDeactivated, isTrue);
    });

    test('OrdersProvider simulateOrder creates nearby pending order within 1 km', () async {
      final ordersProv = OrdersProvider();
      ordersProv.updateCourierLocation(19.4960, -99.0490);

      final simulated = await ordersProv.simulateOrder(
        customLat: 19.4960,
        customLng: -99.0490,
      );

      expect(simulated.id.startsWith('del-'), isTrue);
      expect(simulated.isExpired, isFalse);
      expect(simulated.distanceToBranch(19.4960, -99.0490), lessThan(1.0));

      // Verificar que aparece en nearbyPendingOrders
      final nearby = ordersProv.nearbyPendingOrders;
      expect(nearby.any((o) => o.id == simulated.id), isTrue);

      // Verificar que se disparó la alerta interactiva estilo Rappi
      expect(ordersProv.incomingAlertOrder, isNotNull);
      expect(ordersProv.incomingAlertOrder!.id, equals(simulated.id));

      // Al descartar la alerta, se limpia el pedido emergente
      ordersProv.dismissIncomingAlert(permanently: true);
      expect(ordersProv.incomingAlertOrder, isNull);
    });

    testWidgets('MapboxDeliveryMap renders successfully with active order and polyline', (tester) async {
      final order = OrderModel(
        id: 'ord-test-route',
        customerName: 'Mike',
        customerPhone: '5512345678',
        deliveryAddress: 'Av. Insurgentes Sur 300, Roma Nte.',
        branchName: 'Sucursal Centro',
        branchAddress: 'Calle Orizaba 45',
        status: 'in_route',
        paymentMethod: 'online',
        isPaid: true,
        items: [],
        subtotal: 200.0,
        deliveryFee: 55.0,
        shippingCost: 65.0,
        total: 200.0,
        estimatedDeliveryTime: '20 mins',
        deliveryPin: '4321',
        lat: 19.4100,
        lng: -99.1670,
        branchLat: 19.4210,
        branchLng: -99.1620,
        createdAt: DateTime.now(),
      );

      // Render MapboxDeliveryMap with activeOrder
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MapboxDeliveryMap(
              courierLat: 19.4194,
              courierLng: -99.1601,
              activeOrder: order,
              isPackageReceived: true,
            ),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(MapboxDeliveryMap), findsOneWidget);
    });

    test('OrderModel distinguishes live active orders from completed deliveries', () {
      final liveOrder = OrderModel(
        id: 'ord-live',
        customerName: 'Cliente Activo',
        customerPhone: '5519553555',
        deliveryAddress: 'Insurgentes 100',
        branchName: 'Sucursal Roma',
        branchAddress: 'Colima 50',
        status: 'in_route',
        paymentMethod: 'online',
        isPaid: true,
        items: [],
        subtotal: 180.0,
        deliveryFee: 50.0,
        total: 180.0,
        estimatedDeliveryTime: '15 mins',
        deliveryPin: '1111',
        lat: 19.4185,
        lng: -99.1620,
        branchLat: 19.4190,
        branchLng: -99.1610,
        createdAt: DateTime.now(),
      );

      final historyOrder = OrderModel(
        id: 'del-history',
        customerName: 'Cliente Activo',
        customerPhone: '5519553555',
        deliveryAddress: 'Insurgentes 100',
        branchName: 'Sucursal Roma',
        branchAddress: 'Colima 50',
        status: 'delivered',
        paymentMethod: 'card',
        isPaid: true,
        items: [],
        subtotal: 220.0,
        deliveryFee: 55.0,
        total: 220.0,
        estimatedDeliveryTime: 'Entregado',
        deliveryPin: '2222',
        lat: 19.4185,
        lng: -99.1620,
        branchLat: 19.4190,
        branchLng: -99.1610,
        createdAt: DateTime.now().subtract(const Duration(hours: 3)),
      );

      expect(liveOrder.isActive, isTrue);
      expect(historyOrder.isActive, isFalse);
    });
  });
}
