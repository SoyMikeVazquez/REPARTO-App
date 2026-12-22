import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/services/storage_service.dart';
import '../models/cart_item_model.dart';
import '../models/empresa_model.dart';
import '../models/order_model.dart';
import '../models/product_model.dart';
import 'orders_provider.dart';

class CartProvider extends ChangeNotifier {
  EmpresaModel? _empresa;
  SucursalModel? _sucursal;
  final Map<String, CartItemModel> _items = {};

  String _deliveryAddress = 'Colonia Centro, Monterrey, N.L.';
  String _customerPhone = '';
  String _customerEmail = '';
  String _customerName = 'Cliente Reparto';
  String _deliveryNotes = '';
  String _paymentMethod = 'efectivo'; // 'efectivo' | 'tarjeta'
  double? _cashChangeFor;
  double _deliveryFee = 35.00;
  bool _isPlacingOrder = false;

  CartProvider() {
    _loadClientSession();
  }

  void _loadClientSession() {
    final savedId = StorageService.getClientIdentifier();
    if (savedId != null && savedId.isNotEmpty) {
      if (savedId.contains('@')) {
        _customerEmail = savedId;
      } else {
        _customerPhone = savedId;
      }
    }
  }

  // =========================================================================
  // GETTERS
  // =========================================================================
  EmpresaModel? get empresa => _empresa;
  SucursalModel? get sucursal => _sucursal;
  Map<String, CartItemModel> get items => Map.unmodifiable(_items);
  List<CartItemModel> get itemsList => _items.values.toList();

  String get deliveryAddress => _deliveryAddress;
  String get customerPhone => _customerPhone;
  String get customerEmail => _customerEmail;
  String get customerName => _customerName;
  String get deliveryNotes => _deliveryNotes;
  String get paymentMethod => _paymentMethod;
  double? get cashChangeFor => _cashChangeFor;
  double get deliveryFee => _deliveryFee;
  bool get isPlacingOrder => _isPlacingOrder;

  bool get isEmpty => _items.isEmpty;
  bool get isNotEmpty => _items.isNotEmpty;

  int get totalItemsCount => _items.values.fold(0, (sum, item) => sum + item.quantity);

  double get subtotal => _items.values.fold(0.0, (sum, item) => sum + item.totalPrice);

  double get total => subtotal + (_items.isEmpty ? 0.0 : _deliveryFee);

  int getQuantity(String productId) => _items[productId]?.quantity ?? 0;

  String? getNotes(String productId) => _items[productId]?.notes;

  bool isFromDifferentEmpresa(EmpresaModel otherEmpresa) {
    if (_empresa == null || _items.isEmpty) return false;
    return _empresa!.id.trim() != otherEmpresa.id.trim();
  }

  // =========================================================================
  // ACTIONS / OPERACIONES DEL CARRITO
  // =========================================================================

  /// Agrega un producto al carrito.
  /// Si el carrito ya contiene productos de otro restaurante y `replaceIfDifferent` es false,
  /// retorna false indicando conflicto. Si es true o no hay conflicto, agrega y retorna true.
  bool addItem(
    ProductModel product, {
    int quantity = 1,
    String? notes,
    required EmpresaModel empresa,
    SucursalModel? sucursal,
    bool replaceIfDifferent = false,
  }) {
    if (isFromDifferentEmpresa(empresa)) {
      if (!replaceIfDifferent) {
        return false; // Requiere confirmación del usuario para vaciar canasta anterior
      }
      _items.clear();
    }

    _empresa = empresa;
    _sucursal = sucursal ?? (empresa.sucursales.isNotEmpty ? empresa.sucursales.first : null);
    _recalculateDeliveryFee();

    if (_items.containsKey(product.id)) {
      final current = _items[product.id]!;
      current.quantity += quantity;
      if (notes != null && notes.trim().isNotEmpty) {
        current.notes = notes.trim();
      }
    } else {
      _items[product.id] = CartItemModel(
        product: product,
        quantity: quantity > 0 ? quantity : 1,
        notes: notes?.trim(),
      );
    }

    notifyListeners();
    return true;
  }

  void incrementQuantity(String productId) {
    if (_items.containsKey(productId)) {
      _items[productId]!.quantity += 1;
      notifyListeners();
    }
  }

  void decrementQuantity(String productId) {
    if (!_items.containsKey(productId)) return;

    final current = _items[productId]!;
    if (current.quantity <= 1) {
      _items.remove(productId);
      if (_items.isEmpty) {
        _empresa = null;
        _sucursal = null;
      }
    } else {
      current.quantity -= 1;
    }
    notifyListeners();
  }

  void removeItem(String productId) {
    _items.remove(productId);
    if (_items.isEmpty) {
      _empresa = null;
      _sucursal = null;
    }
    notifyListeners();
  }

  void setQuantity(String productId, int quantity) {
    if (quantity <= 0) {
      removeItem(productId);
      return;
    }

    if (_items.containsKey(productId)) {
      _items[productId]!.quantity = quantity;
      notifyListeners();
    }
  }

  void updateItemNotes(String productId, String notes) {
    if (_items.containsKey(productId)) {
      _items[productId]!.notes = notes.trim().isEmpty ? null : notes.trim();
      notifyListeners();
    }
  }

  void clearCart() {
    _items.clear();
    _empresa = null;
    _sucursal = null;
    _deliveryFee = 35.00;
    notifyListeners();
  }

  // =========================================================================
  // SETTERS DE CHECKOUT
  // =========================================================================
  void setDeliveryAddress(String address) {
    _deliveryAddress = address;
    notifyListeners();
  }

  void setCustomerPhone(String phone) {
    _customerPhone = phone;
    notifyListeners();
  }

  void setCustomerEmail(String email) {
    _customerEmail = email.trim();
    notifyListeners();
  }

  void setCustomerName(String name) {
    _customerName = name;
    notifyListeners();
  }

  void setDeliveryNotes(String notes) {
    _deliveryNotes = notes;
    notifyListeners();
  }

  void setPaymentMethod(String method) {
    _paymentMethod = method;
    notifyListeners();
  }

  void setCashChangeFor(double? amount) {
    _cashChangeFor = amount;
    notifyListeners();
  }

  void _recalculateDeliveryFee([double distanceKm = 3.0]) {
    if (_sucursal != null && _sucursal!.tarifas.isNotEmpty) {
      _deliveryFee = _sucursal!.calculateDeliveryFee(distanceKm);
    } else {
      _deliveryFee = 35.00;
    }
  }

  void setSucursal(SucursalModel sucursal, [double distanceKm = 3.0]) {
    _sucursal = sucursal;
    _recalculateDeliveryFee(distanceKm);
    notifyListeners();
  }

  void setDeliveryFee(double fee) {
    _deliveryFee = fee;
    notifyListeners();
  }

  // =========================================================================
  // CREACIÓN REAL DE LA ORDEN EN SUPABASE ('ordenes')
  // =========================================================================
  Future<OrderModel?> placeOrder({
    required OrdersProvider ordersProvider,
  }) async {
    if (_items.isEmpty || _empresa == null) return null;

    _isPlacingOrder = true;
    notifyListeners();

    try {
      final now = DateTime.now();
      final orderId = 'ord-${now.millisecondsSinceEpoch}';

      final cleanPhone = _customerPhone.replaceAll(RegExp(r'[^0-9]'), '');
      final cleanEmail = _customerEmail.trim().toLowerCase();
      if (cleanPhone.isNotEmpty) {
        await StorageService.saveClientIdentifier(cleanPhone);
      } else if (cleanEmail.contains('@')) {
        await StorageService.saveClientIdentifier(cleanEmail);
      }

      final sucursalId = _sucursal?.id ??
          (_empresa!.sucursales.isNotEmpty ? _empresa!.sucursales.first.id : null);

      final branchName = _sucursal?.name ?? _empresa!.name;
      final branchAddress = _sucursal?.address ?? _empresa!.address;
      final branchLat = _sucursal?.lat ?? 25.6866;
      final branchLng = _sucursal?.lng ?? -100.3161;

      // Coordenadas de entrega del cliente (centro por defecto si no hay geolocalización precisa)
      final clientLat = 25.6805;
      final clientLng = -100.3138;

      final productsPayload = _items.values.map((i) {
        final map = <String, dynamic>{
          'id': i.product.id,
          'name': i.product.name,
          'price': i.product.price,
          'quantity': i.quantity,
        };
        if (i.notes != null && i.notes!.isNotEmpty) {
          map['notes'] = i.notes;
        }
        return map;
      }).toList();

      final totalOrderAmount = total;

      final orderPayload = {
        'id': orderId,
        'created_at': now.toIso8601String(),
        'cliente_nombre': _customerName.trim().isNotEmpty ? _customerName.trim() : 'Cliente Reparto',
        'direccion': _deliveryAddress.trim().isNotEmpty ? _deliveryAddress.trim() : 'Dirección por confirmar',
        'telefono': cleanPhone.isNotEmpty ? cleanPhone : '5519553333',
        if (cleanEmail.contains('@')) 'cliente_email': cleanEmail,
        'total': totalOrderAmount,
        'estado': 'creada',
        'id_empresa': _empresa!.id.trim(),
        if (sucursalId != null && sucursalId.isNotEmpty) 'id_sucursal': sucursalId,
        'productos': productsPayload,
        'tipo_entrega': 'a_domicilio',
        'repartidor_id': null,
        'lat': clientLat,
        'lng': clientLng,
        'metodo_pago': _paymentMethod,
      };

      // Inserción en Supabase si está disponible
      SupabaseClient? client;
      try {
        client = Supabase.instance.client;
      } catch (_) {}

      if (client != null) {
        try {
          await client.from('ordenes').insert(orderPayload);
        } catch (_) {
          // Fallback si 'cliente_email' no existe aún en la tabla ordenes
          final fallbackPayload = Map<String, dynamic>.from(orderPayload)..remove('cliente_email');
          await client.from('ordenes').insert(fallbackPayload);
        }
      }

      // Convertir a OrderModel para la aplicación
      final newOrder = OrderModel(
        id: orderId,
        customerName: _customerName,
        customerPhone: cleanPhone,
        customerEmail: cleanEmail.contains('@') ? cleanEmail : null,
        deliveryAddress: _deliveryAddress,
        deliveryNotes: _deliveryNotes.isNotEmpty ? _deliveryNotes : null,
        branchName: branchName,
        branchAddress: branchAddress,
        status: 'pending',
        paymentMethod: _paymentMethod,
        isPaid: _paymentMethod == 'tarjeta',
        items: _items.values
            .map((i) => OrderItem(
                  name: i.product.name,
                  quantity: i.quantity,
                  unitPrice: i.product.price,
                  notes: i.notes,
                ))
            .toList(),
        subtotal: subtotal,
        deliveryFee: _deliveryFee,
        shippingCost: _deliveryFee,
        total: totalOrderAmount,
        estimatedDeliveryTime: '25-35 min',
        deliveryPin: '${1000 + (now.millisecondsSinceEpoch % 9000)}',
        lat: clientLat,
        lng: clientLng,
        branchLat: branchLat,
        branchLng: branchLng,
        createdAt: now,
      );

      // Actualizar automáticamente OrdersProvider para que la orden aparezca en vivo inmediatamente
      if (cleanPhone.isNotEmpty) {
        await ordersProvider.fetchClientOrders(cleanPhone, true);
      }
      ordersProvider.addLocalOrder(newOrder);

      // Vaciar carrito tras compra exitosa
      clearCart();

      _isPlacingOrder = false;
      notifyListeners();
      return newOrder;
    } catch (e) {
      debugPrint('Error al crear orden desde carrito: $e');
      _isPlacingOrder = false;
      notifyListeners();
      rethrow;
    }
  }
}
