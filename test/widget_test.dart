import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reparto_app/core/services/storage_service.dart';
import 'package:reparto_app/core/theme/app_theme.dart';
import 'package:reparto_app/providers/theme_provider.dart';
import 'package:reparto_app/providers/auth_provider.dart';
import 'package:reparto_app/providers/orders_provider.dart';
import 'package:reparto_app/providers/route_provider.dart';
import 'package:reparto_app/providers/dispatch_provider.dart';
import 'package:reparto_app/providers/cart_provider.dart';
import 'package:reparto_app/screens/main_navigation_screen.dart';
import 'package:reparto_app/screens/auth/login_screen.dart';
import 'package:reparto_app/screens/courier/courier_single_screen.dart';
import 'package:reparto_app/screens/client/client_dashboard_screen.dart';
import 'package:reparto_app/screens/client/business_menu_screen.dart';
import 'package:reparto_app/models/empresa_model.dart';
import 'package:reparto_app/models/product_model.dart';
import 'package:reparto_app/models/courier_model.dart';
import 'package:reparto_app/models/order_model.dart';
import 'package:reparto_app/screens/orders/order_detail_screen.dart';
import 'package:reparto_app/screens/orders/orders_list_screen.dart';
import 'package:reparto_app/screens/settings/settings_screen.dart';
import 'package:reparto_app/screens/auth/pending_approval_screen.dart';
import 'package:reparto_app/screens/auth/courier_registration_screen.dart';
import 'package:reparto_app/screens/metrics/metrics_screen.dart';
import 'package:reparto_app/screens/dispatch/dispatch_screen.dart';
import 'package:reparto_app/providers/finances_provider.dart';
import 'package:reparto_app/core/widgets/reparto_qr_widget.dart';

void main() {
  setUp(() async {
    HttpOverrides.global = _TestHttpOverrides();
    SharedPreferences.setMockInitialValues({});
    await StorageService.init();
  });

  testWidgets('LoginScreen with Cliente and Repartidor tabs test', (WidgetTester tester) async {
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
          home: const MainNavigationScreen(),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Debe mostrar la pantalla de Login al no estar autenticado
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Portal de Acceso'), findsOneWidget);

    // Debe contener las pestañas solicitadas para Cliente y Repartidor
    expect(find.text('Cliente'), findsOneWidget);
    expect(find.text('Repartidor'), findsOneWidget);
    expect(find.text('Iniciar Sesión como Repartidor'), findsOneWidget);

    // Cambiar al tab de Cliente
    await tester.tap(find.text('Cliente'));
    await tester.pumpAndSettle();

    expect(find.text('Consultar Mis Pedidos'), findsOneWidget);
  });

  testWidgets('CourierSingleScreen Smoke Test', (WidgetTester tester) async {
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
    await tester.pump(const Duration(milliseconds: 100));

    // Si el diálogo de explicación de permisos de ubicación aparece, aceptarlo
    if (find.text('Entendido y Aceptar').evaluate().isNotEmpty) {
      await tester.tap(find.text('Entendido y Aceptar'));
      await tester.pump(const Duration(milliseconds: 300));
    }

    // Si la alerta entrante estilo Rappi aparece, verificar y descartar para navegar tabs
    if (find.text('Rechazar').evaluate().isNotEmpty) {
      expect(find.text('¡NUEVO PEDIDO CERCANO!'), findsOneWidget);
      await tester.tap(find.text('Rechazar'));
      await tester.pump(const Duration(milliseconds: 400));
    }

    expect(find.byType(CourierSingleScreen), findsOneWidget);
    // Tab 0: Mapa en vivo
    expect(find.text('En línea'), findsOneWidget);
    expect(find.byIcon(Icons.directions_car_outlined), findsWidgets);

    // Tab 1: Finanzas
    await tester.tap(find.byIcon(Icons.account_balance_wallet_outlined).first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Tus Finanzas'), findsOneWidget);
    expect(find.text('Historial de Registros'), findsOneWidget);

    // Tab 2: Perfil
    await tester.tap(find.byIcon(Icons.settings_outlined).first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Mi Perfil'), findsOneWidget);
    expect(find.text('Información del Vehículo'), findsOneWidget);
    expect(find.text('Datos Bancarios'), findsOneWidget);
  });

  testWidgets('ClientDashboardScreen renders properly', (WidgetTester tester) async {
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
          home: const ClientDashboardScreen(),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(ClientDashboardScreen), findsOneWidget);
  });

  testWidgets('Client session persists across app restarts without re-login', (WidgetTester tester) async {
    // Simula sesión de cliente guardada previamente
    await StorageService.saveClientIdentifier('5519553555');
    await StorageService.saveUserRole('cliente');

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
          home: const MainNavigationScreen(),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Debe abrir ClientDashboardScreen directamente sin pasar por LoginScreen
    expect(find.byType(ClientDashboardScreen), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);
  });

  testWidgets('BusinessMenuScreen renders properly with products and video reference design', (WidgetTester tester) async {
    const testEmpresa = EmpresaModel(
      id: 'test-emp-1',
      name: 'Tostipizza Test',
      address: 'Av. Test 123',
      description: 'Pizzas estilo especial',
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: RepartoTheme.lightTheme,
        home: const BusinessMenuScreen(empresa: testEmpresa),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(BusinessMenuScreen), findsOneWidget);
    expect(find.text('Tostipizza Test'), findsOneWidget);
    expect(find.text('¿Qué se te antoja?'), findsOneWidget);
  });

  test('ProductModel parses JSON correctly', () {
    final json = {
      'id': 'prod-123',
      'name': 'Pizza Especial',
      'description': 'Con jamón y queso',
      'price': 185.50,
      'category': 'Pizzas',
      'idEmpresa': 'emp-456',
      'FotosProducto': ['https://example.com/pizza.jpg'],
    };

    final product = ProductModel.fromJson(json);
    expect(product.id, 'prod-123');
    expect(product.name, 'Pizza Especial');
    expect(product.price, 185.50);
    expect(product.primaryPhotoUrl, 'https://example.com/pizza.jpg');
    expect(product.formattedPrice, '\$185.50');
  });

  test('CartProvider adds items, increments quantity and calculates totals', () {
    final cart = CartProvider();
    const testEmpresa = EmpresaModel(
      id: 'emp-1',
      name: 'Pizzería Napolitana',
      address: 'Calle 10',
      description: 'Pizzas al horno',
    );
    const testProduct = ProductModel(
      id: 'prod-1',
      name: 'Pizza Margarita',
      description: 'Queso y albahaca',
      price: 150.0,
      category: 'Pizzas',
      empresaId: 'emp-1',
    );

    expect(cart.isEmpty, isTrue);
    expect(cart.totalItemsCount, 0);

    cart.addItem(testProduct, empresa: testEmpresa);
    expect(cart.isEmpty, isFalse);
    expect(cart.totalItemsCount, 1);
    expect(cart.subtotal, 150.0);
    expect(cart.total, 185.0); // 150 + 35 delivery

    cart.incrementQuantity('prod-1');
    expect(cart.totalItemsCount, 2);
    expect(cart.subtotal, 300.0);
    expect(cart.total, 335.0);

    cart.decrementQuantity('prod-1');
    expect(cart.totalItemsCount, 1);
    expect(cart.subtotal, 150.0);

    // Conflicto de negocio distinto
    const otherEmpresa = EmpresaModel(
      id: 'emp-2',
      name: 'Tortas El Rey',
      address: 'Av. Hidalgo',
      description: 'Tortas',
    );
    expect(cart.isFromDifferentEmpresa(otherEmpresa), isTrue);

    cart.clearCart();
    expect(cart.isEmpty, isTrue);
    expect(cart.totalItemsCount, 0);
  });

  testWidgets('RepartoQrWidget generates and paints QR successfully', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: RepartoQrWidget(
            data: 'https://reparto.mx/pizzas-san-juan',
            size: 200,
          ),
        ),
      ),
    );
    expect(find.byType(RepartoQrWidget), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);
  });

  test('EmpresaModel landingPageUrl and displayCode generate accurately', () {
    const empresa1 = EmpresaModel(
      id: 'TDgnqBa*',
      name: 'PIzzas San juan',
      address: 'Monterrey',
      description: 'Pizzeria artesanal',
      urlSlug: 'pizzas-san-juan',
    );
    expect(empresa1.landingPageUrl, 'https://reparto.mx/pizzas-san-juan');
    expect(empresa1.displayCode, 'TDGNQ');

    const empresa2 = EmpresaModel(
      id: '',
      name: 'Negocio Nuevo',
      address: 'NL',
      description: 'Comida',
    );
    expect(empresa2.landingPageUrl, 'https://reparto.mx/negocio-nuevo');
    expect(empresa2.displayCode, '6159');
  });

  test('CourierModel parses profilePhotoUrl and AuthProvider updates only vehicle and bank info', () async {
    final courier = CourierModel.fromSupabase({
      'id_repartidor': 'rep-1',
      'name': 'Carlos Repartidor',
      'email': 'carlos@reparto.mx',
      'phone': '5511223344',
      'vehicle': 'Honda Cargo 150',
      'driver_photos': ['https://example.com/avatar.jpg'],
      'ine_photos': 'https://example.com/ine.jpg',
      'vehicle_photos': ['https://example.com/moto.jpg'],
    });

    expect(courier.profilePhotoUrl, 'https://example.com/avatar.jpg');
    expect(courier.vehicleType, 'Honda Cargo 150');

    final auth = AuthProvider();
    await auth.loginAsCourier({
      'id_repartidor': 'rep-1',
      'name': 'Carlos Repartidor',
      'email': 'carlos@reparto.mx',
      'phone': '5511223344',
      'vehicle': 'Moto',
      'driver_photos': ['https://example.com/avatar.jpg'],
      'ine_photos': 'https://example.com/ine.jpg',
      'vehicle_photos': ['https://example.com/moto.jpg'],
    });

    final ok = await auth.updateCourierEditableProfile(
      vehicleModel: 'Yamaha FZ 250',
      vehicleYear: '2024',
      vehicleColor: 'Negro',
      vehiclePlate: 'abc-123',
      bankName: 'BBVA',
      clabe: '012180015123456789',
    );

    expect(ok, isTrue);
    expect(auth.courier.vehicleType, 'Yamaha FZ 250');
    expect(auth.courier.vehicleYear, '2024');
    expect(auth.courier.vehicleColor, 'Negro');
    expect(auth.courier.vehiclePlate, 'ABC-123');
    expect(auth.courier.bankName, 'BBVA');
    expect(auth.courier.clabe, '012180015123456789');
    // Correo y documentos permanecen intactos
    expect(auth.courier.email, 'carlos@reparto.mx');
    expect(auth.courier.inePhoto, 'https://example.com/ine.jpg');
    expect(auth.courier.driverPhotos, ['https://example.com/avatar.jpg']);
    expect(auth.courier.vehiclePhotos, ['https://example.com/moto.jpg']);
  });

  testWidgets('All main screens render with populated orders and courier profile photo without errors', (WidgetTester tester) async {
    final auth = AuthProvider();
    await auth.loginAsCourier({
      'id_repartidor': 'rep-1',
      'name': 'Carlos Repartidor',
      'email': 'carlos@reparto.mx',
      'phone': '5511223344',
      'vehicle': 'Honda Cargo 150',
      'driver_photos': ['data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=='],
      'ine_photos': 'https://example.com/ine.jpg',
      'vehicle_photos': ['https://example.com/moto.jpg'],
    });

    final ordersProv = OrdersProvider();
    ordersProv.updateCourierLocation(19.4194, -99.1601, courierId: 'rep-1');
    final activeOrder = OrderModel.fromJson({
      'id': 'del-${DateTime.now().millisecondsSinceEpoch}',
      'customer': 'Ana López',
      'address': 'Calle 123',
      'status': 'in_route',
      'driver_id': 'rep-1',
      'courierName': 'Carlos Repartidor',
      'courierPhotoUrl': 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
      'created_at': DateTime.now().toIso8601String(),
    });
    final doneOrder = OrderModel.fromJson({
      'id': 'del-10',
      'customer': 'Luis Pérez',
      'address': 'Av. Central 45',
      'status': 'delivered',
      'driver_id': 'rep-1',
      'courierName': 'Carlos Repartidor',
      'created_at': DateTime.now().subtract(const Duration(hours: 2)).toIso8601String(),
    });
    ordersProv.addLocalOrder(activeOrder);
    ordersProv.addLocalOrder(doneOrder);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider.value(value: auth),
          ChangeNotifierProvider.value(value: ordersProv),
          ChangeNotifierProvider(create: (_) => RouteProvider()),
          ChangeNotifierProvider(create: (_) => DispatchProvider()),
          ChangeNotifierProvider(create: (_) => CartProvider()),
        ],
        child: MaterialApp(
          theme: RepartoTheme.lightTheme,
          home: const ClientDashboardScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(ClientDashboardScreen), findsOneWidget);

    // Pump OrderDetailScreen
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider.value(value: auth),
          ChangeNotifierProvider.value(value: ordersProv),
          ChangeNotifierProvider(create: (_) => RouteProvider()),
          ChangeNotifierProvider(create: (_) => DispatchProvider()),
          ChangeNotifierProvider(create: (_) => CartProvider()),
        ],
        child: MaterialApp(
          theme: RepartoTheme.lightTheme,
          home: OrderDetailScreen(order: activeOrder),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(OrderDetailScreen), findsOneWidget);

    // Pump CourierSingleScreen and open Profile + Edit sheet
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider.value(value: auth),
          ChangeNotifierProvider.value(value: ordersProv),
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
    await tester.pump(const Duration(milliseconds: 200));
    if (find.text('Entendido y Aceptar').evaluate().isNotEmpty) {
      await tester.tap(find.text('Entendido y Aceptar'));
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.tap(find.byIcon(Icons.settings_outlined).first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Mi Perfil'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.edit_outlined).first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Editar Perfil'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    auth.dispose();
    ordersProv.dispose();
  });

  testWidgets('Models handle null-heavy payloads and remaining screens render cleanly', (WidgetTester tester) async {
    final sparseSupabaseCourier = CourierModel.fromSupabase({
      'id_repartidor': 'rep-sparse',
      'name': null,
      'email': null,
      'phone': null,
      'vehicle': null,
      'vehicle_photos': null,
      'driver_photos': null,
      'ine_photos': null,
      'status': null,
      'rating': null,
      'lat': null,
      'lng': null,
      'is_online': null,
      'broker_id': null,
    });
    expect(sparseSupabaseCourier.id, 'rep-sparse');
    expect(sparseSupabaseCourier.vehicleYear, '');
    expect(sparseSupabaseCourier.clabe, '');
    expect(sparseSupabaseCourier.profilePhotoUrl, isNull);

    final sparseJsonCourier = CourierModel.fromJson({
      'id': null,
      'name': null,
      'phone': null,
      'email': null,
      'rating': null,
      'totalDeliveries': null,
      'currentLat': null,
      'currentLng': null,
    });
    expect(sparseJsonCourier.name, 'Repartidor');
    expect(sparseJsonCourier.vehicleColor, '');

    final sparseOrder = OrderModel.fromJson({
      'id': 'del-sparse',
      'customer': null,
      'monto_envio': null,
      'comision': null,
      'driver_id': null,
      'courierName': null,
      'courierPhotoUrl': null,
      'notas': null,
      'firma_entrega': null,
      'foto_entrega': null,
      'recibido_por': null,
      'status': 'pending',
    });
    expect(sparseOrder.id, 'del-sparse');
    expect(sparseOrder.courierPhotoUrl, isNull);

    final auth = AuthProvider();
    await auth.loginAsCourier({
      'id_repartidor': 'rep-2',
      'name': 'Laura Gómez',
      'email': 'laura@reparto.mx',
      'phone': '5599887766',
      'vehicle': 'Italika FT150',
      'driver_photos': ['https://example.com/laura.jpg'],
    });
    final ordersProv = OrdersProvider();
    ordersProv.addLocalOrder(sparseOrder);

    for (final screen in <Widget>[
      const OrdersListScreen(),
      const SettingsScreen(),
      const PendingApprovalScreen(),
      const CourierRegistrationScreen(),
      const MetricsScreen(),
      const DispatchScreen(),
    ]) {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => ThemeProvider()),
            ChangeNotifierProvider.value(value: auth),
            ChangeNotifierProvider.value(value: ordersProv),
            ChangeNotifierProvider(create: (_) => RouteProvider()),
            ChangeNotifierProvider(create: (_) => DispatchProvider()),
            ChangeNotifierProvider(create: (_) => FinancesProvider()),
            ChangeNotifierProvider(create: (_) => CartProvider()),
          ],
          child: MaterialApp(
            theme: RepartoTheme.lightTheme,
            home: screen,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull, reason: 'Failed on ${screen.runtimeType}');
    }

    // Pump CourierSingleScreen across all tabs (Ruta, Finanzas, Perfil)
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider.value(value: auth),
          ChangeNotifierProvider.value(value: ordersProv),
          ChangeNotifierProvider(create: (_) => RouteProvider()),
          ChangeNotifierProvider(create: (_) => DispatchProvider()),
          ChangeNotifierProvider(create: (_) => FinancesProvider()),
          ChangeNotifierProvider(create: (_) => CartProvider()),
        ],
        child: MaterialApp(
          theme: RepartoTheme.lightTheme,
          home: const CourierSingleScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    if (find.text('Entendido y Aceptar').evaluate().isNotEmpty) {
      await tester.tap(find.text('Entendido y Aceptar'));
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.tap(find.byIcon(Icons.account_balance_wallet_outlined).first);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Tus Finanzas'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    auth.dispose();
    ordersProv.dispose();
  });
}

class _TestHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return _MockHttpClient();
  }
}

class _MockHttpClient implements HttpClient {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _MockHttpClientRequest();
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
  int get contentLength => _transparentImage.length;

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
    return Stream<List<int>>.fromIterable([_transparentImage]).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }
}

final List<int> _transparentImage = [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
];

