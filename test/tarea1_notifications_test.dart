import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reparto_app/core/services/storage_service.dart';
import 'package:reparto_app/core/theme/app_theme.dart';
import 'package:reparto_app/models/order_model.dart';
import 'package:reparto_app/providers/auth_provider.dart';
import 'package:reparto_app/providers/cart_provider.dart';
import 'package:reparto_app/providers/dispatch_provider.dart';
import 'package:reparto_app/providers/orders_provider.dart';
import 'package:reparto_app/providers/route_provider.dart';
import 'package:reparto_app/providers/theme_provider.dart';
import 'package:reparto_app/screens/courier/courier_single_screen.dart';

void main() {
  setUp(() async {
    HttpOverrides.global = _QuietHttpOverrides();
    SharedPreferences.setMockInitialValues({
      'location_permission_explained': true,
    });
    await StorageService.init();
  });

  test('OrderModel recognizes broker assigned status and companyId', () {
    final assignedOrder = OrderModel.fromJson({
      'id': 'del-1790000001',
      'customer': 'Ana López',
      'address': 'Av. Álvaro Obregón 120',
      'status': 'assigned',
      'driver_id': 'rep-abc-123',
      'idEmpresa': 'emp-tienda-1',
      'created_at': DateTime.now().toIso8601String(),
      'lat': 19.4195,
      'lng': -99.1602,
    });

    expect(assignedOrder.status, 'assigned');
    expect(assignedOrder.isAssigned, isTrue);
    expect(assignedOrder.isInRoute, isTrue);
    expect(assignedOrder.isActive, isTrue);
    expect(assignedOrder.courierId, 'rep-abc-123');
    expect(assignedOrder.companyId, 'emp-tienda-1');
  });

  test('OrdersProvider only alerts online couriers and prioritizes broker assigned orders', () async {
    final ordersProv = OrdersProvider();
    addTearDown(ordersProv.dispose);
    ordersProv.updateCourierLocation(19.4194, -99.1601, courierId: 'rep-001');

    final freshOpenOrder = OrderModel.fromJson({
      'id': 'del-${DateTime.now().millisecondsSinceEpoch}',
      'customer': 'Luis Pérez',
      'address': 'Colima 180',
      'status': 'pending',
      'idEmpresa': 'emp-afiliada-1',
      'created_at': DateTime.now().toIso8601String(),
      'lat': 19.4196,
      'lng': -99.1604,
      'branch_lat': 19.4195,
      'branch_lng': -99.1603,
    });

    ordersProv.addLocalOrder(freshOpenOrder);

    // 1. Repartidor desconectado (inactivo): no debe disparar alerta entrante
    await ordersProv.updateCourierSessionContext(isOnline: false, courierId: 'rep-001');
    expect(ordersProv.incomingAlertOrder, isNull);

    // 2. Repartidor activo (en línea): recibe notificación en tiempo real
    await ordersProv.updateCourierSessionContext(isOnline: true, courierId: 'rep-001');
    expect(ordersProv.incomingAlertOrder?.id, freshOpenOrder.id);

    // 3. Broker asigna manualmente otro pedido abierto a este repartidor
    final brokerAssignedOrder = OrderModel.fromJson({
      'id': 'del-broker-assigned',
      'customer': 'Sofía Ruiz',
      'address': 'Orizaba 95',
      'status': 'assigned',
      'driver_id': 'rep-001',
      'idEmpresa': 'emp-afiliada-1',
      'created_at': DateTime.now().toIso8601String(),
      'lat': 19.4198,
      'lng': -99.1605,
    });

    ordersProv.addLocalOrder(brokerAssignedOrder);
    await ordersProv.updateCourierSessionContext(isOnline: true, courierId: 'rep-001');

    expect(ordersProv.activeOrder?.id, brokerAssignedOrder.id);
    expect(ordersProv.incomingAlertOrder, isNull);
  });

  testWidgets('CourierSingleScreen shows permanent notification banner when order is active',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(create: (_) => AuthProvider()),
          ChangeNotifierProvider(create: (_) => OrdersProvider()),
          ChangeNotifierProvider(create: (_) => RouteProvider()),
          ChangeNotifierProvider(create: (_) => DispatchProvider()),
          ChangeNotifierProvider(create: (_) => CartProvider()),
        ],
        child: MaterialApp(
          theme: RepartoTheme.lightTheme,
          home: const CourierSingleScreen(),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));

    final element = tester.element(find.byType(CourierSingleScreen));
    final authProv = Provider.of<AuthProvider>(element, listen: false);
    final ordersProv = Provider.of<OrdersProvider>(element, listen: false);

    final courierId = authProv.courier.id.isNotEmpty
        ? authProv.courier.id
        : 'cb2242b7-d735-4d3f-9a9f-d1d07548799c';

    ordersProv.updateCourierLocation(19.4194, -99.1601, courierId: courierId);
    ordersProv.addLocalOrder(
      OrderModel.fromJson({
        'id': 'del-perm-test-1',
        'customer': 'Carlos Vera',
        'address': 'Durango 210',
        'status': 'assigned',
        'driver_id': courierId,
        'created_at': DateTime.now().toIso8601String(),
        'lat': 19.4195,
        'lng': -99.1602,
      }),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Verificar notificación permanente in-app visible
    expect(find.text('PERMANENTE'), findsOneWidget);
    expect(find.textContaining('PEDIDO ASIGNADO'), findsOneWidget);

    // Cambiar a la pestaña de Finanzas: la notificación permanente sigue visible
    await tester.tap(find.text('Finanzas').first);
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('PERMANENTE'), findsOneWidget);
    expect(find.text('Ver Ruta'), findsOneWidget);
  });
}

class _QuietHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => _MockHttpClient();
}

class _MockHttpClient implements HttpClient {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _MockHttpClientRequest();

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async => _MockHttpClientRequest();
}

class _MockHttpClientRequest implements HttpClientRequest {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;

  @override
  HttpHeaders get headers => _MockHttpHeaders();

  @override
  Future<HttpClientResponse> close() async => _MockHttpClientResponse();
}

class _MockHttpHeaders implements HttpHeaders {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MockHttpClientResponse implements HttpClientResponse {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;

  @override
  int get statusCode => 200;

  @override
  int get contentLength => _transparentPixel.length;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.fromIterable([_transparentPixel]).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }
}

const List<int> _transparentPixel = [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
];
