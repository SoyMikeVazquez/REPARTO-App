class TarifaRegla {
  final double? minKm;
  final double? maxKm;
  final double precio;
  final bool isKmExtra;
  final double? precioPorKm;

  const TarifaRegla({
    this.minKm,
    this.maxKm,
    required this.precio,
    this.isKmExtra = false,
    this.precioPorKm,
  });

  factory TarifaRegla.fromJson(Map<String, dynamic> json) {
    return TarifaRegla(
      minKm: (json['min_km'] as num?)?.toDouble(),
      maxKm: (json['max_km'] as num?)?.toDouble(),
      precio: (json['precio'] as num?)?.toDouble() ?? 0.0,
      isKmExtra: json['km_extra'] == true,
      precioPorKm: (json['precio_por_km'] as num?)?.toDouble(),
    );
  }
}

class SucursalModel {
  final String id;
  final String empresaId;
  final String name;
  final String address;
  final List<String> phones;
  final String? googleMapsUrl;
  final List<String> photos;
  final bool isAvailable;
  final double? lat;
  final double? lng;
  final List<TarifaRegla> tarifas;

  const SucursalModel({
    required this.id,
    required this.empresaId,
    required this.name,
    required this.address,
    required this.phones,
    this.googleMapsUrl,
    this.photos = const [],
    this.isAvailable = true,
    this.lat,
    this.lng,
    this.tarifas = const [],
  });

  /// Calcula el costo de envío de acuerdo al tabulador escalonado de esta sucursal
  double calculateDeliveryFee(double distanceKm) {
    if (tarifas.isEmpty) return 35.0; // Tarifa base estándar

    // 1. Buscar rango directo min_km <= distanceKm <= max_km
    for (final regla in tarifas) {
      if (!regla.isKmExtra && regla.minKm != null && regla.maxKm != null) {
        if (distanceKm >= regla.minKm! && distanceKm <= regla.maxKm!) {
          return regla.precio;
        }
      }
    }

    // 2. Si excede los rangos base, buscar el rango más alto y aplicar km_extra
    TarifaRegla? highestRange;
    TarifaRegla? extraRule;
    for (final regla in tarifas) {
      if (regla.isKmExtra) {
        extraRule = regla;
      } else if (regla.maxKm != null) {
        if (highestRange == null || regla.maxKm! > highestRange.maxKm!) {
          highestRange = regla;
        }
      }
    }

    if (highestRange != null && distanceKm > highestRange.maxKm!) {
      final basePrice = highestRange.precio;
      if (extraRule != null && extraRule.precioPorKm != null) {
        final extraKm = distanceKm - highestRange.maxKm!;
        return basePrice + (extraKm * extraRule.precioPorKm!);
      }
      return basePrice;
    }

    // Si la distancia es menor al rango mínimo del primer bracket
    final firstNormal = tarifas.where((r) => !r.isKmExtra);
    if (firstNormal.isNotEmpty) {
      return firstNormal.first.precio;
    }

    return 35.0;
  }

  factory SucursalModel.fromJson(Map<String, dynamic> json) {
    final rawPhones = json['Telefonos'];
    final List<String> phoneList = [];
    if (rawPhones is List) {
      for (final p in rawPhones) {
        if (p != null && p.toString().trim().isNotEmpty) {
          phoneList.add(p.toString().trim());
        }
      }
    }

    final rawPhotos = json['FotosSucursales'];
    final List<String> photoList = [];
    if (rawPhotos is List) {
      for (final ph in rawPhotos) {
        if (ph != null && ph.toString().trim().isNotEmpty) {
          photoList.add(ph.toString().trim());
        }
      }
    }

    final rawTarifas = json['Tarifas'] ?? json['tarifas'];
    final List<TarifaRegla> tarifas = [];
    if (rawTarifas is List) {
      for (final t in rawTarifas) {
        if (t is Map) {
          tarifas.add(TarifaRegla.fromJson(Map<String, dynamic>.from(t)));
        }
      }
    }

    return SucursalModel(
      id: json['IDSucursal']?.toString() ?? '',
      empresaId: json['IDEmpresa']?.toString() ?? '',
      name: json['NombreSucursal']?.toString() ?? 'Sucursal',
      address: json['DireccionSucursal']?.toString() ?? 'Dirección no disponible',
      phones: phoneList,
      googleMapsUrl: json['LinkGoogleMaps']?.toString(),
      photos: photoList,
      isAvailable: json['DisponibleSucursal'] as bool? ?? json['Disponibilidad'] as bool? ?? true,
      lat: (json['Latitud'] as num?)?.toDouble(),
      lng: (json['Longitud'] as num?)?.toDouble(),
      tarifas: tarifas,
    );
  }
}

class EmpresaModel {
  final String id;
  final String name;
  final String address;
  final String? logoUrl;
  final String description;
  final String urlSlug;
  final List<String> phones;
  final String? mail;
  final List<SucursalModel> sucursales;

  /// URL canónica para acceder al menú web o escanear mediante código QR
  String get landingPageUrl {
    if (urlSlug.trim().isNotEmpty) {
      return 'https://reparto.mx/${urlSlug.trim()}';
    }
    final fallback = name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return 'https://reparto.mx/${fallback.isNotEmpty ? fallback : id}';
  }

  /// Código de referencia para la mesa o negocio (ej. #6159 o #TDGNQ)
  String get displayCode {
    if (id.trim().isEmpty) return '6159';
    final clean = id.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toUpperCase();
    if (clean.length > 5) {
      return clean.substring(0, 5);
    }
    return clean.isNotEmpty ? clean : '6159';
  }

  const EmpresaModel({
    required this.id,
    required this.name,
    required this.address,
    this.logoUrl,
    required this.description,
    this.urlSlug = '',
    this.phones = const [],
    this.mail,
    this.sucursales = const [],
  });

  factory EmpresaModel.fromSupabase(
    Map<String, dynamic> json, {
    List<SucursalModel> sucursalesList = const [],
  }) {
    String addr = (json['DireccionEmpresa'] ?? '').toString().trim();
    if (addr.isEmpty && sucursalesList.isNotEmpty) {
      addr = sucursalesList.first.address;
    }
    if (addr.isEmpty) {
      addr = 'Dirección disponible en sucursales';
    }

    final rawPhones = json['TelefonosEmpresa'];
    final List<String> phoneList = [];
    if (rawPhones is List) {
      for (final p in rawPhones) {
        if (p != null && p.toString().trim().isNotEmpty) {
          phoneList.add(p.toString().trim());
        }
      }
    }
    if (phoneList.isEmpty && sucursalesList.isNotEmpty) {
      phoneList.addAll(sucursalesList.first.phones);
    }

    String name = json['NombreEmpresa']?.toString() ?? 'Negocio Afiliado';
    if (name.startsWith('PIzza') || name.startsWith('PIZZA') || name == 'PIzzas San juan') {
      name = name.replaceAll('PIzzas', 'Pizzas').replaceAll('PIzza', 'Pizza');
    }

    return EmpresaModel(
      id: json['idEmpresa']?.toString() ?? '',
      name: name,
      address: addr,
      logoUrl: json['logoEmpresa']?.toString(),
      description: json['DescripcionEmpresa']?.toString() ?? '',
      urlSlug: json['urlEmpresaUnico']?.toString() ?? '',
      phones: phoneList,
      mail: json['mailEmpresa']?.toString(),
      sucursales: sucursalesList,
    );
  }
}
