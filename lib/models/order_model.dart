import 'dart:math';

double _parseDouble(dynamic val, [double fallback = 0.0]) {
  if (val == null) return fallback;
  if (val is num) return val.toDouble();
  if (val is String) {
    return double.tryParse(val) ?? fallback;
  }
  return fallback;
}

int _parseInt(dynamic val, [int fallback = 1]) {
  if (val == null) return fallback;
  if (val is num) return val.toInt();
  if (val is String) {
    return int.tryParse(val) ?? (double.tryParse(val)?.toInt() ?? fallback);
  }
  return fallback;
}

class OrderItem {
  final String name;
  final int quantity;
  final double unitPrice;
  final String? notes;

  OrderItem({
    required this.name,
    required this.quantity,
    required this.unitPrice,
    this.notes,
  });

  double get totalPrice => quantity * unitPrice;

  factory OrderItem.fromJson(Map<String, dynamic> json) {
    return OrderItem(
      name: (json['name'] ?? json['nombre'] ?? json['item'] ?? 'Producto').toString(),
      quantity: _parseInt(json['quantity'] ?? json['cantidad'], 1),
      unitPrice: _parseDouble(json['unitPrice'] ?? json['price'] ?? json['precio'], 0.0),
      notes: (json['notes'] ?? json['notas'])?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'quantity': quantity,
        'unitPrice': unitPrice,
        'notes': notes,
      };
}

class OrderModel {
  final String id;
  final String customerName;
  final String customerPhone;
  final String deliveryAddress;
  final String? deliveryNotes;
  final String branchName;
  final String branchAddress;
  final String status; // pending, preparing, ready, in_route, delivered, canceled
  final String paymentMethod; // cash, card, online
  final bool isPaid;
  final List<OrderItem> items;
  final double subtotal;
  final double deliveryFee;
  final double shippingCost;
  final double total;
  final String estimatedDeliveryTime;
  final String deliveryPin;
  final double lat;
  final double lng;
  final double branchLat;
  final double branchLng;
  final DateTime createdAt;
  final String? courierId;
  final String? courierName;
  final String? courierPhotoUrl;
  final String? proofSignature;
  final String? proofPhotoUrl;
  final String? proofReceivedBy;
  final String? recipient;
  final String? deliveredTime;
  final String? createdTime;
  final String? companyId;
  final String? customerEmail;

  OrderModel({
    required this.id,
    required this.customerName,
    required this.customerPhone,
    required this.deliveryAddress,
    this.deliveryNotes,
    required this.branchName,
    required this.branchAddress,
    required this.status,
    required this.paymentMethod,
    required this.isPaid,
    required this.items,
    required this.subtotal,
    required this.deliveryFee,
    double? shippingCost,
    required this.total,
    required this.estimatedDeliveryTime,
    required this.deliveryPin,
    required this.lat,
    required this.lng,
    required this.branchLat,
    required this.branchLng,
    required this.createdAt,
    this.courierId,
    this.courierName,
    this.courierPhotoUrl,
    this.proofSignature,
    this.proofPhotoUrl,
    this.proofReceivedBy,
    this.recipient,
    this.deliveredTime,
    this.createdTime,
    this.companyId,
    this.customerEmail,
  }) : shippingCost = shippingCost ?? deliveryFee;

  /// Distancia en kilómetros desde la sucursal/origen hasta las coordenadas del repartidor
  double distanceToBranch(double courierLat, double courierLng) {
    const p = 0.017453292519943295;
    final a = 0.5 -
        cos((branchLat - courierLat) * p) / 2 +
        cos(courierLat * p) * cos(branchLat * p) * (1 - cos((branchLng - courierLng) * p)) / 2;
    return 12742 * asin(sqrt(a));
  }

  /// Distancia en kilómetros desde el destino del cliente hasta las coordenadas del repartidor
  double distanceToCustomer(double courierLat, double courierLng) {
    const p = 0.017453292519943295;
    final a = 0.5 -
        cos((lat - courierLat) * p) / 2 +
        cos(courierLat * p) * cos(lat * p) * (1 - cos((lng - courierLng) * p)) / 2;
    return 12742 * asin(sqrt(a));
  }

  /// Indica si el pedido se encuentra activo / en vivo (pendiente, preparación o en camino)
  bool get isActive {
    final s = status.toLowerCase();
    return s != 'delivered' &&
        s != 'entregado' &&
        s != 'entregada' &&
        s != 'canceled' &&
        s != 'cancelado' &&
        s != 'cancelada';
  }

  /// Indica si el pedido ya fue asignado manualmente o por aceptación y está activo con un repartidor
  bool get isAssigned {
    final s = status.toLowerCase();
    return s == 'assigned' || s == 'asignado' || s == 'asignada';
  }

  /// Indica si el repartidor llegó a la tienda / está recolectando el pedido
  bool get isPickingUp {
    final s = status.toLowerCase();
    return s == 'picking_up' ||
        s == 'recolectando' ||
        s == 'en_tienda' ||
        s == 'llegando_tienda';
  }

  /// Indica si el repartidor ya llegó al punto de entrega del cliente
  bool get isArrived {
    final s = status.toLowerCase();
    return s == 'arrived' ||
        s == 'ya_llego' ||
        s == 'llego' ||
        s == 'en_destino' ||
        s == 'en_el_punto';
  }

  /// Índice numérico del avance manual del repartidor (0..4)
  int get courierStepIndex {
    final s = status.toLowerCase();
    if (s == 'delivered' || s == 'entregado' || s == 'entregada') return 4;
    if (isArrived) return 3;
    if (s == 'in_route' || s == 'transit' || s == 'en_camino' || s == 'en_ruta') return 2;
    if (isPickingUp) return 1;
    return 0;
  }

  /// Indica si el pedido ya fue asignado o recogido y está en curso con repartidor
  bool get isInRoute {
    final s = status.toLowerCase();
    return s == 'assigned' ||
        s == 'asignado' ||
        s == 'asignada' ||
        isPickingUp ||
        s == 'in_route' ||
        s == 'transit' ||
        s == 'en_camino' ||
        s == 'en_ruta' ||
        isArrived;
  }

  /// Indica si el pedido acaba de llegar recientemente (últimos 5 minutos)
  bool get isRecentArrival =>
      DateTime.now().difference(createdAt).inMinutes.abs() <= 5;

  /// Etiqueta amigable de tiempo transcurrido desde el alta del servicio
  String get arrivalElapsedLabel {
    final diff = DateTime.now().difference(createdAt);
    if (diff.isNegative || diff.inSeconds < 60) return 'Recién llegado';
    if (diff.inMinutes < 60) return 'Hace ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'Hace ${diff.inHours} h';
    return 'Reciente';
  }

  /// Indica si el pedido ha caducado por antigüedad (más de 45 minutos sin asignar o de días anteriores)
  bool get isExpired {
    final now = DateTime.now();
    final localCreated = createdAt.isUtc ? createdAt.toLocal() : createdAt;
    // Si fue creado en una fecha diferente a hoy en hora local
    if (now.year != localCreated.year || now.month != localCreated.month || now.day != localCreated.day) {
      return true;
    }
    final difference = now.difference(localCreated);
    // Si han pasado más de 45 minutos desde su creación (tolerando leve desfase de reloj)
    return difference.inMinutes > 45 || difference.inMinutes < -5;
  }

  /// Minutos restantes antes de caducar la solicitud de entrega (máximo 45 minutos)
  int get minutesRemainingUntilExpiry {
    final now = DateTime.now();
    final localCreated = createdAt.isUtc ? createdAt.toLocal() : createdAt;
    if (now.year != localCreated.year || now.month != localCreated.month || now.day != localCreated.day) {
      return 0;
    }
    final elapsedMinutes = now.difference(localCreated).inMinutes;
    final remaining = 45 - elapsedMinutes;
    return remaining > 0 ? remaining : 0;
  }

  /// Texto legible de antigüedad y caducidad para el repartidor
  String get expiryStatusText {
    if (isExpired) return 'Caducado';
    final elapsed = DateTime.now().difference(createdAt).inMinutes;
    final remaining = minutesRemainingUntilExpiry;
    if (elapsed <= 0) return 'Recién creado • Caduca en 45 min';
    return 'Hace $elapsed min • Caduca en $remaining min';
  }

  /// Título contextual del estado en español
  String get statusDisplayTitle {
    switch (status.toLowerCase()) {
      case 'pending':
      case 'pendiente':
      case 'creada':
        return 'Pedido Pendiente';
      case 'preparing':
      case 'preparando':
        return 'En Preparación';
      case 'ready':
      case 'listo':
      case 'listo_para_entregar':
        return 'Listo para Recolectar';
      case 'assigned':
      case 'asignado':
      case 'asignada':
        return 'Repartidor Asignado';
      case 'picking_up':
      case 'recolectando':
      case 'en_tienda':
      case 'llegando_tienda':
        return 'Recolectando en Tienda';
      case 'in_route':
      case 'transit':
      case 'en_camino':
      case 'en_ruta':
        return 'En Camino a tu Ubicación';
      case 'arrived':
      case 'ya_llego':
      case 'llego':
      case 'en_destino':
      case 'en_el_punto':
        return '¡Tu Pedido Ya Llegó!';
      case 'delivered':
      case 'entregado':
      case 'entregada':
        return 'Entregado';
      case 'canceled':
      case 'cancelado':
      case 'cancelada':
        return 'Cancelado';
      default:
        return 'En Proceso';
    }
  }

  /// Descripción detallada para el cliente
  String get statusDescription {
    switch (status.toLowerCase()) {
      case 'pending':
      case 'pendiente':
      case 'creada':
        return 'Tu orden ha sido registrada y estamos asignando tu entrega.';
      case 'preparing':
      case 'preparando':
        return 'El comercio está preparando tus productos cuidadosamente.';
      case 'ready':
      case 'listo':
      case 'listo_para_entregar':
        return 'Tu pedido está empacado y listo para ser recolectado.';
      case 'assigned':
      case 'asignado':
      case 'asignada':
        return 'Un repartidor ya tiene asignado este servicio y se dirige a la tienda.';
      case 'picking_up':
      case 'recolectando':
      case 'en_tienda':
      case 'llegando_tienda':
        return 'El repartidor está en la sucursal recolectando tu pedido.';
      case 'in_route':
      case 'transit':
      case 'en_camino':
      case 'en_ruta':
        return 'El repartidor va en camino a tu domicilio. ¡Síguelo en el mapa!';
      case 'arrived':
      case 'ya_llego':
      case 'llego':
      case 'en_destino':
      case 'en_el_punto':
        return 'El repartidor ya llegó a tu domicilio y te envió aviso para entregar tu pedido.';
      case 'delivered':
      case 'entregado':
      case 'entregada':
        return 'El pedido ha sido entregado exitosamente.';
      case 'canceled':
      case 'cancelado':
      case 'cancelada':
        return 'El pedido fue cancelado.';
      default:
        return 'Seguimiento en tiempo real activado.';
    }
  }

  String get displayId => id.length > 8 ? id.substring(0, 8) : id;

  String get itemsSummary {
    if (items.isEmpty) return 'Entrega de pedido';
    return items.map((e) => e.name).join(', ');
  }

  OrderModel copyWith({
    String? status,
    String? courierId,
    String? courierName,
    String? courierPhotoUrl,
    String? proofSignature,
    String? proofPhotoUrl,
    String? proofReceivedBy,
    String? recipient,
    String? deliveredTime,
    String? createdTime,
    String? companyId,
    String? customerEmail,
    double? shippingCost,
  }) {
    return OrderModel(
      id: id,
      customerName: customerName,
      customerPhone: customerPhone,
      deliveryAddress: deliveryAddress,
      deliveryNotes: deliveryNotes,
      branchName: branchName,
      branchAddress: branchAddress,
      status: status ?? this.status,
      paymentMethod: paymentMethod,
      isPaid: isPaid,
      items: items,
      subtotal: subtotal,
      deliveryFee: deliveryFee,
      shippingCost: shippingCost ?? this.shippingCost,
      total: total,
      estimatedDeliveryTime: estimatedDeliveryTime,
      deliveryPin: deliveryPin,
      lat: lat,
      lng: lng,
      branchLat: branchLat,
      branchLng: branchLng,
      createdAt: createdAt,
      courierId: courierId ?? this.courierId,
      courierName: courierName ?? this.courierName,
      courierPhotoUrl: courierPhotoUrl ?? this.courierPhotoUrl,
      proofSignature: proofSignature ?? this.proofSignature,
      proofPhotoUrl: proofPhotoUrl ?? this.proofPhotoUrl,
      proofReceivedBy: proofReceivedBy ?? this.proofReceivedBy,
      recipient: recipient ?? this.recipient,
      deliveredTime: deliveredTime ?? this.deliveredTime,
      createdTime: createdTime ?? this.createdTime,
      companyId: companyId ?? this.companyId,
      customerEmail: customerEmail ?? this.customerEmail,
    );
  }

  factory OrderModel.fromJson(Map<String, dynamic> json) {
    // Normalizar estado
    String rawStatus = (json['status'] ?? json['estado'] ?? 'pending').toString().toLowerCase();
    String normalizedStatus = 'pending';
    if (rawStatus == 'creada' || rawStatus == 'pending' || rawStatus == 'pendiente') {
      normalizedStatus = 'pending';
    } else if (rawStatus == 'preparando' || rawStatus == 'preparing') {
      normalizedStatus = 'preparing';
    } else if (rawStatus == 'listo' || rawStatus == 'ready' || rawStatus == 'listo_para_entregar') {
      normalizedStatus = 'ready';
    } else if (rawStatus == 'assigned' || rawStatus == 'asignado' || rawStatus == 'asignada') {
      normalizedStatus = 'assigned';
    } else if (rawStatus == 'picking_up' ||
        rawStatus == 'recolectando' ||
        rawStatus == 'en_tienda' ||
        rawStatus == 'llegando_tienda') {
      normalizedStatus = 'picking_up';
    } else if (rawStatus == 'en_camino' || rawStatus == 'en_ruta' || rawStatus == 'in_route' || rawStatus == 'transit') {
      normalizedStatus = 'in_route';
    } else if (rawStatus == 'arrived' ||
        rawStatus == 'ya_llego' ||
        rawStatus == 'llego' ||
        rawStatus == 'en_destino' ||
        rawStatus == 'en_el_punto') {
      normalizedStatus = 'arrived';
    } else if (rawStatus == 'entregada' || rawStatus == 'delivered' || rawStatus == 'entregado') {
      normalizedStatus = 'delivered';
    } else if (rawStatus == 'cancelada' || rawStatus == 'canceled') {
      normalizedStatus = 'canceled';
    }

    // Normalizar items/productos
    final rawItems = json['items'] ?? json['productos'] ?? json['order_carrito'];
    List<OrderItem> itemsList = [];
    if (rawItems is List) {
      itemsList = rawItems
          .map((e) => OrderItem.fromJson(
              e is Map<String, dynamic> ? e : Map<String, dynamic>.from(e as Map)))
          .toList();
    } else if (rawItems is String && rawItems.isNotEmpty) {
      itemsList = [
        OrderItem(
          name: rawItems,
          quantity: 1,
          unitPrice: _parseDouble(json['monto_envio'] ?? json['total'], 0.0),
        ),
      ];
    } else {
      itemsList = [
        OrderItem(
          name: 'Pedido de Entrega',
          quantity: 1,
          unitPrice: _parseDouble(json['monto_envio'] ?? json['total'], 0.0),
        ),
      ];
    }

    // 1. Determinar el monto de envío real (costo del servicio de entrega)
    double parsedShipping = _parseDouble(
      json['monto_envio'] ?? json['costo_envio'] ?? json['shipping_fee'] ?? json['deliveryFee'],
      65.0,
    );

    // 2. Determinar la comisión/ganancia del repartidor por la entrega
    double parsedCommission = _parseDouble(
      json['comision'] ?? json['deliveryFee'],
      parsedShipping > 0 && parsedShipping <= 150 ? parsedShipping : 65.0,
    );

    // Si monto_envio traía el total del pedido completo (ej. $295.00) en lugar del envío, normalizar
    if (parsedShipping > 150.0 && parsedCommission <= 150.0 && parsedCommission > 0) {
      parsedShipping = parsedCommission;
    } else if (parsedShipping > 150.0 && parsedCommission > 150.0) {
      parsedShipping = 65.0;
      parsedCommission = 65.0;
    }

    final subtotalVal = _parseDouble(json['subtotal'], 0.0);
    final totalVal = _parseDouble(json['total'] ?? json['monto_total'], subtotalVal > 0 ? (subtotalVal + parsedShipping) : parsedShipping);

    DateTime parsedCreatedAt;
    if (json['created_at'] != null) {
      parsedCreatedAt = DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now();
    } else if (json['createdAt'] != null) {
      parsedCreatedAt = DateTime.tryParse(json['createdAt'].toString()) ?? DateTime.now();
    } else if (json['id'] != null && json['id'].toString().startsWith('del-')) {
      final idPart = json['id'].toString().replaceFirst('del-', '');
      final epoch = int.tryParse(idPart);
      if (epoch != null && epoch > 1000000000000) {
        parsedCreatedAt = DateTime.fromMillisecondsSinceEpoch(epoch);
      } else {
        // Registro estático antiguo de prueba (del-1, del-4, etc.) -> marcar como caducado
        parsedCreatedAt = DateTime.now().subtract(const Duration(days: 7));
      }
    } else if (json['id'] != null && json['id'].toString().startsWith('ord-')) {
      final idPart = json['id'].toString().replaceFirst('ord-', '');
      final epoch = int.tryParse(idPart);
      if (epoch != null && epoch > 1000000000000) {
        parsedCreatedAt = DateTime.fromMillisecondsSinceEpoch(epoch);
      } else {
        parsedCreatedAt = DateTime.now().subtract(const Duration(days: 7));
      }
    } else {
      parsedCreatedAt = DateTime.now();
    }

    final double destLat = _parseDouble(json['lat'] ?? json['latitud'], 19.4185);
    final double destLng = _parseDouble(json['lng'] ?? json['longitud'], -99.1620);

    // Coordenadas de la sucursal / origen (soporta Sucursales y deliveries de Supabase)
    final double bLat = _parseDouble(
      json['branch_lat'] ??
          json['sucursal_lat'] ??
          json['latitud_sucursal'] ??
          json['lat_sucursal'] ??
          json['pickup_lat'] ??
          json['origen_lat'] ??
          json['Latitud'],
      destLat + 0.0035,
    );
    final double bLng = _parseDouble(
      json['branch_lng'] ??
          json['sucursal_lng'] ??
          json['longitud_sucursal'] ??
          json['lng_sucursal'] ??
          json['pickup_lng'] ??
          json['origen_lng'] ??
          json['Longitud'],
      destLng - 0.0025,
    );

    final courierIdVal = (json['id_repartidor'] ?? json['driver_id'] ?? json['repartidor_id'] ?? json['courierId'])?.toString();

    final branchNameVal = (json['NombreSucursal'] ??
            json['branchName'] ??
            json['sucursal_nombre'] ??
            json['sucursal'] ??
            (json['idEmpresa'] != null ? 'Sucursal ${json['idEmpresa']}' : 'Pizzería Roma Artesanal'))
        .toString();

    final branchAddressVal = (json['DireccionSucursal'] ??
            json['branchAddress'] ??
            json['sucursal_direccion'] ??
            'Calle Colima 180, Cuauhtémoc')
        .toString();

    final customerVal = (json['name'] ?? json['nombre'] ?? json['customer'] ?? json['customerName'] ?? json['cliente_nombre'] ?? 'Cliente').toString();
    final recipientVal = (json['customer'] ?? json['customerName'] ?? json['name'] ?? json['nombre'] ?? '').toString();
    final deliveredTimeVal = json['delivered_time']?.toString();
    final createdTimeVal = json['created_time']?.toString();
    final companyIdVal = (json['idEmpresa'] ?? json['id_empresa'] ?? json['companyId'])?.toString();
    final rawEmail = json['cliente_email'] ??
        json['customerEmail'] ??
        json['customer_email'] ??
        json['email'] ??
        json['mail'] ??
        json['correo'];
    final customerEmailVal = rawEmail != null && rawEmail.toString().trim().contains('@')
        ? rawEmail.toString().trim().toLowerCase()
        : null;

    return OrderModel(
      id: (json['id'] ?? '').toString(),
      customerName: customerVal,
      customerPhone: (json['phone'] ?? json['numero'] ?? json['customerPhone'] ?? json['telefono'] ?? '').toString(),
      deliveryAddress: (json['address'] ?? json['deliveryAddress'] ?? json['direccion'] ?? 'Dirección en CDMX').toString(),
      deliveryNotes: (json['deliveryNotes'] ?? json['notas'] ?? json['instrucciones'])?.toString(),
      branchName: branchNameVal,
      branchAddress: branchAddressVal,
      status: normalizedStatus,
      paymentMethod: (json['paymentMethod'] ?? json['metodo_pago'] ?? 'online').toString(),
      isPaid: json['isPaid'] ?? (json['pagado'] == true || json['estado_pago'] == 'pagado' || true),
      items: itemsList,
      subtotal: subtotalVal,
      deliveryFee: parsedCommission,
      shippingCost: parsedShipping,
      total: totalVal,
      estimatedDeliveryTime: (json['created_time'] ?? json['estimatedDeliveryTime'] ?? json['tiempo_estimado'] ?? '25-35 min').toString(),
      deliveryPin: (json['deliveryPin'] ?? json['pin_entrega'] ?? '4821').toString(),
      lat: destLat,
      lng: destLng,
      branchLat: bLat,
      branchLng: bLng,
      createdAt: parsedCreatedAt,
      courierId: courierIdVal,
      courierName: (json['courierName'] ?? json['repartidor_nombre'])?.toString(),
      courierPhotoUrl: (json['courierPhotoUrl'] ?? json['repartidor_foto'])?.toString(),
      proofSignature: (json['proofSignature'] ?? json['firma_entrega'])?.toString(),
      proofPhotoUrl: (json['proofPhotoUrl'] ?? json['foto_entrega'])?.toString(),
      proofReceivedBy: (json['proofReceivedBy'] ?? json['recibido_por'])?.toString(),
      recipient: recipientVal.isNotEmpty ? recipientVal : null,
      deliveredTime: deliveredTimeVal,
      createdTime: createdTimeVal,
      companyId: companyIdVal,
      customerEmail: customerEmailVal,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'customerName': customerName,
        'customerPhone': customerPhone,
        'deliveryAddress': deliveryAddress,
        'deliveryNotes': deliveryNotes,
        'branchName': branchName,
        'branchAddress': branchAddress,
        'status': status,
        'paymentMethod': paymentMethod,
        'isPaid': isPaid,
        'items': items.map((e) => e.toJson()).toList(),
        'subtotal': subtotal,
        'deliveryFee': deliveryFee,
        'shippingCost': shippingCost,
        'monto_envio': shippingCost,
        'comision': deliveryFee,
        'total': total,
        'estimatedDeliveryTime': estimatedDeliveryTime,
        'deliveryPin': deliveryPin,
        'lat': lat,
        'lng': lng,
        'branchLat': branchLat,
        'branchLng': branchLng,
        'createdAt': createdAt.toIso8601String(),
        'id_repartidor': courierId,
        'courierName': courierName,
        'courierPhotoUrl': courierPhotoUrl,
        'idEmpresa': companyId,
        'cliente_email': customerEmail,
        'proofSignature': proofSignature,
        'proofPhotoUrl': proofPhotoUrl,
        'proofReceivedBy': proofReceivedBy,
      };
}

