List<String> _parsePhotoList(dynamic raw) {
  if (raw == null) return [];
  if (raw is List) {
    return raw.map((e) => (e ?? '').toString()).where((e) => e.trim().isNotEmpty).toList();
  }
  if (raw is String && raw.isNotEmpty) return [raw];
  return [];
}

double _parseCourierDouble(dynamic val, double fallback) {
  if (val is num) return val.toDouble();
  if (val is String) return double.tryParse(val) ?? fallback;
  return fallback;
}

int _parseCourierInt(dynamic val, int fallback) {
  if (val is num) return val.toInt();
  if (val is String) return int.tryParse(val) ?? double.tryParse(val)?.toInt() ?? fallback;
  return fallback;
}

class CourierModel {
  final String id;
  final String name;
  final String phone;
  final String email;
  final String vehicleType; // Modelo / tipo de vehículo
  final String vehicleYear;
  final String vehicleColor;
  final String vehiclePlate;
  final String bankName;
  final String clabe;
  final double rating;
  final int totalDeliveries;
  final bool isOnline;
  final double currentLat;
  final double currentLng;
  final double todayEarnings;
  final double todayTips;
  final int completedToday;
  final List<String> driverPhotos;
  final List<String> vehiclePhotos;
  final String? inePhoto;
  final String? brokerId;

  String? get profilePhotoUrl {
    for (final p in driverPhotos) {
      final trimmed = p.trim();
      if (trimmed.isNotEmpty) return trimmed;
    }
    return null;
  }

  CourierModel({
    required this.id,
    required this.name,
    required this.phone,
    required this.email,
    required this.vehicleType,
    this.vehicleYear = '',
    this.vehicleColor = '',
    required this.vehiclePlate,
    this.bankName = '',
    this.clabe = '',
    required this.rating,
    required this.totalDeliveries,
    required this.isOnline,
    required this.currentLat,
    required this.currentLng,
    required this.todayEarnings,
    required this.todayTips,
    required this.completedToday,
    this.driverPhotos = const [],
    this.vehiclePhotos = const [],
    this.inePhoto,
    this.brokerId,
  });

  CourierModel copyWith({
    String? id,
    String? name,
    String? phone,
    String? email,
    String? vehicleType,
    String? vehicleYear,
    String? vehicleColor,
    String? vehiclePlate,
    String? bankName,
    String? clabe,
    double? rating,
    bool? isOnline,
    double? currentLat,
    double? currentLng,
    double? todayEarnings,
    double? todayTips,
    int? completedToday,
    int? totalDeliveries,
    List<String>? driverPhotos,
    List<String>? vehiclePhotos,
    String? inePhoto,
    String? brokerId,
  }) {
    return CourierModel(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      vehicleType: vehicleType ?? this.vehicleType,
      vehicleYear: vehicleYear ?? this.vehicleYear,
      vehicleColor: vehicleColor ?? this.vehicleColor,
      vehiclePlate: vehiclePlate ?? this.vehiclePlate,
      bankName: bankName ?? this.bankName,
      clabe: clabe ?? this.clabe,
      rating: rating ?? this.rating,
      totalDeliveries: totalDeliveries ?? this.totalDeliveries,
      isOnline: isOnline ?? this.isOnline,
      currentLat: currentLat ?? this.currentLat,
      currentLng: currentLng ?? this.currentLng,
      todayEarnings: todayEarnings ?? this.todayEarnings,
      todayTips: todayTips ?? this.todayTips,
      completedToday: completedToday ?? this.completedToday,
      driverPhotos: driverPhotos ?? this.driverPhotos,
      vehiclePhotos: vehiclePhotos ?? this.vehiclePhotos,
      inePhoto: inePhoto ?? this.inePhoto,
      brokerId: brokerId ?? this.brokerId,
    );
  }

  factory CourierModel.fromSupabase(Map<String, dynamic> json) {
    return CourierModel(
      id: (json['id_repartidor'] ?? json['id'] ?? '').toString(),
      name: (json['name'] ?? json['nombre'] ?? 'Repartidor').toString(),
      phone: (json['phone'] ?? json['telefono'] ?? '').toString(),
      email: (json['email'] ?? json['correo'] ?? '').toString(),
      vehicleType: (json['vehicle_model'] ?? json['vehicle'] ?? json['vehicleType'] ?? json['tipo_vehiculo'] ?? '').toString(),
      vehicleYear: (json['vehicle_year'] ?? json['anio'] ?? '').toString(),
      vehicleColor: (json['vehicle_color'] ?? json['color'] ?? '').toString(),
      vehiclePlate: (json['vehicle_plate'] ?? json['vehiclePlate'] ?? json['placa'] ?? '').toString(),
      bankName: (json['bank_name'] ?? json['banco'] ?? '').toString(),
      clabe: (json['clabe'] ?? json['clabe_interbancaria'] ?? '').toString(),
      rating: _parseCourierDouble(json['rating'], 4.9),
      totalDeliveries: _parseCourierInt(json['totalDeliveries'] ?? json['entregas_totales'], 24),
      isOnline: json['isOnline'] == true || json['is_online'] == true || json['activo'] == true,
      currentLat: _parseCourierDouble(json['lat'], 19.4194),
      currentLng: _parseCourierDouble(json['lng'], -99.1601),
      todayEarnings: _parseCourierDouble(json['todayEarnings'], 640.0),
      todayTips: _parseCourierDouble(json['todayTips'], 85.0),
      completedToday: _parseCourierInt(json['completedToday'], 6),
      driverPhotos: _parsePhotoList(json['driver_photos']),
      vehiclePhotos: _parsePhotoList(json['vehicle_photos']),
      inePhoto: json['ine_photos']?.toString(),
      brokerId: json['broker_id']?.toString(),
    );
  }

  factory CourierModel.fromJson(Map<String, dynamic> json) {
    return CourierModel(
      id: (json['id'] ?? json['id_repartidor'] ?? '').toString(),
      name: (json['name'] ?? json['nombre'] ?? 'Repartidor').toString(),
      phone: (json['phone'] ?? json['telefono'] ?? '').toString(),
      email: (json['email'] ?? json['correo'] ?? '').toString(),
      vehicleType: (json['vehicleType'] ?? json['vehicle_model'] ?? json['vehicle'] ?? '').toString(),
      vehicleYear: (json['vehicleYear'] ?? json['vehicle_year'] ?? '').toString(),
      vehicleColor: (json['vehicleColor'] ?? json['vehicle_color'] ?? '').toString(),
      vehiclePlate: (json['vehiclePlate'] ?? json['vehicle_plate'] ?? '').toString(),
      bankName: (json['bankName'] ?? json['bank_name'] ?? '').toString(),
      clabe: (json['clabe'] ?? '').toString(),
      rating: _parseCourierDouble(json['rating'], 4.9),
      totalDeliveries: _parseCourierInt(json['totalDeliveries'], 0),
      isOnline: json['isOnline'] == true,
      currentLat: _parseCourierDouble(json['currentLat'] ?? json['lat'], 19.4194),
      currentLng: _parseCourierDouble(json['currentLng'] ?? json['lng'], -99.1601),
      todayEarnings: _parseCourierDouble(json['todayEarnings'], 0.0),
      todayTips: _parseCourierDouble(json['todayTips'], 0.0),
      completedToday: _parseCourierInt(json['completedToday'], 0),
      driverPhotos: _parsePhotoList(json['driver_photos']),
      vehiclePhotos: _parsePhotoList(json['vehicle_photos']),
      inePhoto: json['ine_photos']?.toString(),
      brokerId: json['broker_id']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'phone': phone,
        'email': email,
        'vehicleType': vehicleType,
        'vehicleYear': vehicleYear,
        'vehicleColor': vehicleColor,
        'vehiclePlate': vehiclePlate,
        'bankName': bankName,
        'clabe': clabe,
        'rating': rating,
        'totalDeliveries': totalDeliveries,
        'isOnline': isOnline,
        'currentLat': currentLat,
        'currentLng': currentLng,
        'todayEarnings': todayEarnings,
        'todayTips': todayTips,
        'completedToday': completedToday,
      };
}
