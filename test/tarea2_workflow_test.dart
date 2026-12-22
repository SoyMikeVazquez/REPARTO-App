import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reparto_app/core/services/email_service.dart';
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
import 'package:reparto_app/screens/orders/order_detail_screen.dart';

void main() {
  setUp(() async {
    HttpOverrides.global = _Tarea2HttpOverrides();
    SharedPreferences.setMockInitialValues({
      'location_permission_explained': true,
    });
    await StorageService.init();
    EmailService.instance.resetTestState();
  });

  test('OrderModel supports manual courier stages and customerEmail', () {
    final pickingUp = OrderModel.fromJson({
      'id': 'del-step-1',
      'customer': 'Mateo Díaz',
      'address': 'Reforma 100',
      'cliente_email': 'Mateo@Correo.com',
      'status': 'picking_up',
      'driver_id': 'rep-1',
      'created_at': DateTime.now().toIso8601String(),
    });
    expect(pickingUp.status, 'picking_up');
    expect(pickingUp.isPickingUp, isTrue);
    expect(pickingUp.courierStepIndex, 1);
    expect(pickingUp.isInRoute, isTrue);
    expect(pickingUp.customerEmail, 'mateo@correo.com');

    final arrived = OrderModel.fromJson({
      'id': 'del-step-2',
      'customer': 'Mateo Díaz',
      'address': 'Reforma 100',
      'mail': 'mateo@correo.com',
      'status': 'arrived',
      'driver_id': 'rep-1',
      'created_at': DateTime.now().toIso8601String(),
    });
    expect(arrived.status, 'arrived');
    expect(arrived.isArrived, isTrue);
    expect(arrived.courierStepIndex, 3);
    expect(arrived.statusDisplayTitle, '¡Tu Pedido Ya Llegó!');
  });

  test('OrdersProvider notifies every status, sends email on arrival, and blocks cancel', () async {
    final ordersProv = OrdersProvider();
    addTearDown(ordersProv.dispose);

    final order = OrderModel.fromJson({
      'id': 'del-flow-100',
      'customer': 'Valeria Gómez',
      'address': 'Insurgentes Sur 400',
      'cliente_email': 'valeria@ejemplo.mx',
      'status': 'assigned',
      'driver_id': 'rep-777',
      'created_at': DateTime.now().toIso8601String(),
    });

    ordersProv.updateCourierLocation(19.4194, -99.1601, courierId: 'rep-777');
    ordersProv.addLocalOrder(order);

    // 1. Bloquear cancelación tanto por updateStatus como por cancelOrderAssignment
    final canceledViaUpdate = await ordersProv.updateStatus(order.id, 'canceled');
    final canceledViaAssign = await ordersProv.cancelOrderAssignment(
      orderId: order.id,
      courierId: 'rep-777',
      reason: 'Intento de cancelación',
    );
    expect(canceledViaUpdate, isFalse);
    expect(canceledViaAssign, isFalse);
    expect(ordersProv.activeOrder?.status, 'assigned');

    // 2. Progresión manual paso a paso con notificación por cada estatus
    expect(await ordersProv.updateStatus(order.id, 'picking_up'), isTrue);
    expect(ordersProv.latestUnseenClientEvent?.status, 'picking_up');

    expect(await ordersProv.updateStatus(order.id, 'in_route'), isTrue);
    expect(ordersProv.latestUnseenClientEvent?.status, 'in_route');

    expect(await ordersProv.updateStatus(order.id, 'arrived'), isTrue);
    expect(ordersProv.latestUnseenClientEvent?.status, 'arrived');
    expect(ordersProv.latestUnseenClientEvent?.emailDispatched, isTrue);
    expect(EmailService.instance.hasSentArrivalEmail(order.id), isTrue);
    expect(EmailService.instance.debugSentEmails, ['del-flow-100:valeria@ejemplo.mx']);

    // Verificar que se emitieron los 3 eventos de transición
    expect(ordersProv.statusEvents.length, 3);
  });

  testWidgets('CourierSingleScreen advances manual stages without cancel button',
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
    await tester.pump(const Duration(milliseconds: 120));

    final el = tester.element(find.byType(CourierSingleScreen));
    final authProv = Provider.of<AuthProvider>(el, listen: false);
    final ordersProv = Provider.of<OrdersProvider>(el, listen: false);
    final cid = authProv.courier.id.isNotEmpty
        ? authProv.courier.id
        : 'cb2242b7-d735-4d3f-9a9f-d1d07548799c';

    ordersProv.updateCourierLocation(19.4194, -99.1601, courierId: cid);
    ordersProv.addLocalOrder(
      OrderModel.fromJson({
        'id': 'del-manual-ui-1',
        'customer': 'Pedro Solís',
        'address': 'Medellín 55',
        'cliente_email': 'pedro@correo.mx',
        'status': 'assigned',
        'driver_id': cid,
        'created_at': DateTime.now().toIso8601String(),
        'lat': 19.4195,
        'lng': -99.1602,
      }),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));

    // No debe existir botón de cancelar entrega; debe mostrar protección y Paso 1
    expect(find.text('Cancelar Entrega'), findsNothing);
    expect(find.text('Pedido protegido • No cancelable'), findsOneWidget);
    expect(find.text('1. Llegué a la Tienda (Recolectando)'), findsOneWidget);

    await tester.tap(find.text('1. Llegué a la Tienda (Recolectando)'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('2. Confirmar Paquete Recibido • En Camino'), findsOneWidget);

    await tester.tap(find.text('2. Confirmar Paquete Recibido • En Camino'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('3. Avisar al Cliente: ¡Ya Llegué!'), findsOneWidget);

    await tester.tap(find.text('3. Avisar al Cliente: ¡Ya Llegué!'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('4. Completar Entrega (Firma y Foto)'), findsOneWidget);
    expect(EmailService.instance.hasSentArrivalEmail('del-manual-ui-1'), isTrue);
  });

  testWidgets('OrderDetailScreen shows 5-step live timeline and arrival email confirmation for client',
      (WidgetTester tester) async {
    await StorageService.saveUserRole('cliente');

    final arrivedOrder = OrderModel.fromJson({
      'id': 'ord-client-view-1',
      'customer': 'Sofía Martínez',
      'address': 'Av. Chapultepec 210',
      'cliente_email': 'sofia@cliente.mx',
      'status': 'arrived',
      'driver_id': 'rep-900',
      'created_at': DateTime.now().toIso8601String(),
      'lat': 19.4200,
      'lng': -99.1610,
    });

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
          home: OrderDetailScreen(order: arrivedOrder),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));

    expect(find.text('Proceso del Pedido en Vivo'), findsOneWidget);
    expect(find.text('¡Ya Llegó!'), findsWidgets);
    expect(find.text('Aviso de llegada enviado a sofia@cliente.mx'), findsOneWidget);
    expect(find.text('Tu pedido está protegido en curso y no puede ser cancelado.'), findsOneWidget);
    expect(find.text('Completar Entrega / Prueba Digital'), findsNothing);
  });
}

class _Tarea2HttpOverrides extends HttpOverrides {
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
  int get contentLength => _pixel.length;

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
    return Stream<List<int>>.fromIterable([_pixel]).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }
}

const List<int> _pixel = [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
];
