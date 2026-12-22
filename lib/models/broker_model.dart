class BrokerModel {
  final String id;
  final String name;
  final String email;
  final String phone;

  const BrokerModel({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
  });

  factory BrokerModel.fromJson(Map<String, dynamic> json) {
    return BrokerModel(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Broker sin nombre',
      email: json['email']?.toString() ?? '',
      phone: json['phone']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'phone': phone,
    };
  }
}

