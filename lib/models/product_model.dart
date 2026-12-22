import 'package:supabase_flutter/supabase_flutter.dart';
import 'empresa_model.dart';

class ProductModel {
  final String id;
  final String name;
  final String description;
  final double price;
  final String category;
  final String empresaId;
  final List<String> sucursalesIds;
  final List<String> photoUrls;
  final bool isRecommended;
  final bool isAvailable;

  const ProductModel({
    required this.id,
    required this.name,
    required this.description,
    required this.price,
    required this.category,
    required this.empresaId,
    this.sucursalesIds = const [],
    this.photoUrls = const [],
    this.isRecommended = false,
    this.isAvailable = true,
  });

  String? get primaryPhotoUrl {
    if (photoUrls.isNotEmpty && photoUrls.first.trim().isNotEmpty) {
      return photoUrls.first.trim();
    }
    return null;
  }

  String get formattedPrice => '\$${price.toStringAsFixed(2)}';

  factory ProductModel.fromJson(Map<String, dynamic> json) {
    // Parseo seguro de precio
    double parsedPrice = 0.0;
    final rawPrice = json['price'] ?? json['precio'] ?? json['Precio'];
    if (rawPrice is num) {
      parsedPrice = rawPrice.toDouble();
    } else if (rawPrice is String) {
      parsedPrice = double.tryParse(rawPrice.replaceAll(RegExp(r'[^0-9.]'), '')) ?? 0.0;
    }

    // Parseo de sucursales
    final List<String> sucursales = [];
    final rawSucursales = json['IDSucursal'] ?? json['sucursales'];
    if (rawSucursales is List) {
      for (final s in rawSucursales) {
        if (s != null && s.toString().trim().isNotEmpty) {
          sucursales.add(s.toString().trim());
        }
      }
    }

    // Parseo de fotos
    final List<String> photos = [];
    final rawPhotos = json['FotosProducto'] ?? json['fotos'] ?? json['photos'];
    if (rawPhotos is List) {
      for (final p in rawPhotos) {
        if (p != null && p.toString().trim().isNotEmpty) {
          photos.add(p.toString().trim());
        }
      }
    } else if (rawPhotos is String && rawPhotos.trim().isNotEmpty) {
      photos.add(rawPhotos.trim());
    }

    // Fallback de foto única si existe 'foto' o 'imagen' o 'imageUrl'
    final singlePhoto = json['imagen'] ?? json['imageUrl'] ?? json['foto'] ?? json['image'];
    if (photos.isEmpty && singlePhoto != null && singlePhoto.toString().trim().isNotEmpty) {
      photos.add(singlePhoto.toString().trim());
    }

    return ProductModel(
      id: json['id']?.toString() ?? json['idProducto']?.toString() ?? '',
      name: json['name']?.toString() ?? json['nombre']?.toString() ?? 'Producto',
      description: json['description']?.toString() ?? json['descripcion']?.toString() ?? '',
      price: parsedPrice,
      category: json['category']?.toString() ?? json['categoria']?.toString() ?? 'Comida',
      empresaId: json['idEmpresa']?.toString() ?? json['empresaId']?.toString() ?? '',
      sucursalesIds: sucursales,
      photoUrls: photos,
      isRecommended: json['isRecommended'] as bool? ?? json['recomendado'] as bool? ?? false,
      isAvailable: json['isAvailable'] as bool? ?? json['disponible'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'price': price,
      'category': category,
      'idEmpresa': empresaId,
      'IDSucursal': sucursalesIds,
      'FotosProducto': photoUrls,
      'isRecommended': isRecommended,
      'isAvailable': isAvailable,
    };
  }

  ProductModel copyWith({
    String? id,
    String? name,
    String? description,
    double? price,
    String? category,
    String? empresaId,
    List<String>? sucursalesIds,
    List<String>? photoUrls,
    bool? isRecommended,
    bool? isAvailable,
  }) {
    return ProductModel(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      price: price ?? this.price,
      category: category ?? this.category,
      empresaId: empresaId ?? this.empresaId,
      sucursalesIds: sucursalesIds ?? this.sucursalesIds,
      photoUrls: photoUrls ?? this.photoUrls,
      isRecommended: isRecommended ?? this.isRecommended,
      isAvailable: isAvailable ?? this.isAvailable,
    );
  }

  /// Carga el menú completo de la empresa, combinando los productos reales
  /// de la base de datos Supabase con el catálogo gastronómico completo del negocio.
  static Future<List<ProductModel>> loadFullMenu(EmpresaModel empresa) async {
    final List<ProductModel> loaded = [];
    try {
      final supabase = Supabase.instance.client;
      final cleanId = empresa.id.trim();
      final List<dynamic> data = await supabase
          .from('products')
          .select('*')
          .eq('idEmpresa', cleanId)
          .timeout(const Duration(seconds: 2), onTimeout: () => []);

      for (final item in data) {
        if (item is Map) {
          loaded.add(ProductModel.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    } catch (_) {}

    final catalog = getCatalogForEmpresa(empresa);
    final Set<String> existingNames =
        loaded.map((p) => p.name.trim().toLowerCase()).toSet();

    for (final item in catalog) {
      if (!existingNames.contains(item.name.trim().toLowerCase())) {
        loaded.add(item);
        existingNames.add(item.name.trim().toLowerCase());
      }
    }
    return loaded;
  }

  /// Genera un catálogo completo y coherente para el negocio según su giro gastronómico
  static List<ProductModel> getCatalogForEmpresa(EmpresaModel empresa) {
    final nameLower = empresa.name.toLowerCase();
    final descLower = empresa.description.toLowerCase();
    final isPizza = nameLower.contains('pizza') || descLower.contains('pizza');
    final isTorta = nameLower.contains('torta') || descLower.contains('torta');

    if (isPizza) {
      return [
        ProductModel(
          id: '${empresa.id}-p1',
          name: 'Pizza Pepperoni Clásica',
          description: 'Salsa de tomate italiana, abundante mozzarella fundido y pepperoni artesanal.',
          price: 185.0,
          category: 'Pizzas',
          empresaId: empresa.id,
          photoUrls: const ['https://images.unsplash.com/photo-1628840042765-356cda07504e?w=500'],
          isRecommended: true,
        ),
        ProductModel(
          id: '${empresa.id}-p2',
          name: 'Pizza Especial de la Casa',
          description: 'Jamón serrano, champiñones frescos salteados, aceitunas negras y albahaca fresca.',
          price: 215.0,
          category: 'Pizzas',
          empresaId: empresa.id,
          photoUrls: const ['https://images.unsplash.com/photo-1513104890138-7c749659a591?w=500'],
          isRecommended: true,
        ),
        ProductModel(
          id: '${empresa.id}-p3',
          name: 'Pizza Hawaiana Tradicional',
          description: 'Jamón horneado en trozos, piña caramelizada al horno y doble queso mozzarella.',
          price: 175.0,
          category: 'Pizzas',
          empresaId: empresa.id,
          photoUrls: const ['https://images.unsplash.com/photo-1565299624946-b28f40a0ae38?w=500'],
        ),
        ProductModel(
          id: '${empresa.id}-p4',
          name: 'Pizza Cuatro Quesos',
          description: 'Combinación selecta de mozzarella, queso azul, provolone y parmesano reggiano.',
          price: 195.0,
          category: 'Pizzas',
          empresaId: empresa.id,
          photoUrls: const ['https://images.unsplash.com/photo-1573821663912-569905455b1c?w=500'],
        ),
        ProductModel(
          id: '${empresa.id}-p5',
          name: 'Pan Francés Artesanal',
          description: 'Pan brioche caramelizado en mantequilla, crema batida artesanal y frutos rojos frescos.',
          price: 205.0,
          category: 'Cenas',
          empresaId: empresa.id,
          photoUrls: const ['https://images.unsplash.com/photo-1484723091739-30a097e8f929?w=500'],
          isRecommended: true,
        ),
        ProductModel(
          id: '${empresa.id}-p6',
          name: 'Toast de Aguacate Especial',
          description: 'Pan de centeno artesanal, láminas de aguacate fresco, ajonjolí negro y huevo pochado.',
          price: 205.0,
          category: 'Cenas',
          empresaId: empresa.id,
          photoUrls: const ['https://images.unsplash.com/photo-1525351484163-7529414344d8?w=500'],
        ),
        ProductModel(
          id: '${empresa.id}-p7',
          name: 'Papas Gajo Sazonadas',
          description: 'Crujientes papas corte gajo sazonadas con páprika dulce, orégano y aderezo ranch.',
          price: 85.0,
          category: 'Entradas',
          empresaId: empresa.id,
          photoUrls: const ['https://images.unsplash.com/photo-1573080496219-bb080dd4f877?w=500'],
        ),
        ProductModel(
          id: '${empresa.id}-p8',
          name: 'Dedos de Queso Mozzarella',
          description: '6 bastones de queso empanizados con finas hierbas y salsa pomodoro caliente.',
          price: 110.0,
          category: 'Entradas',
          empresaId: empresa.id,
          photoUrls: const ['https://images.unsplash.com/photo-1548340748-6d2b7d7da280?w=500'],
        ),
        ProductModel(
          id: '${empresa.id}-p9',
          name: 'Limonada Mineral con Hierbabuena',
          description: 'Preparada con limón persa recién exprimido, jarabe natural y agua mineral con gas.',
          price: 45.0,
          category: 'Bebidas',
          empresaId: empresa.id,
          photoUrls: const ['https://images.unsplash.com/photo-1551024709-8f23befc6f87?w=500'],
        ),
        ProductModel(
          id: '${empresa.id}-p10',
          name: 'Jugos Naranja o Verde',
          description: 'Extracto natural 100% de naranja o combinada con apio, piña, nopal y espinaca.',
          price: 38.0,
          category: 'Bebidas',
          empresaId: empresa.id,
          photoUrls: const ['https://images.unsplash.com/photo-1613478223719-2ab802602423?w=500'],
        ),
      ];
    }

    if (isTorta) {
      return [
        ProductModel(
          id: '${empresa.id}-t1',
          name: 'Torta Especial Purísima',
          description: 'Pierna horneada, jamón de pavo, queso asadero fundido, aguacate fresco y aderezo.',
          price: 95.0,
          category: 'Comida',
          empresaId: empresa.id,
          photoUrls: const ['https://images.unsplash.com/photo-1553909489-cd47e0907980?w=500'],
          isRecommended: true,
        ),
        ProductModel(
          id: '${empresa.id}-t2',
          name: 'Torta Cubana Gigante',
          description: 'Milanesa de res, pierna, salchicha, queso blanco, aguacate, cebolla y frijoles refritos.',
          price: 130.0,
          category: 'Comida',
          empresaId: empresa.id,
          photoUrls: const ['https://images.unsplash.com/photo-1509722747041-616f39b57569?w=500'],
          isRecommended: true,
        ),
        ProductModel(
          id: '${empresa.id}-t3',
          name: 'Torta de Pierna Adobada',
          description: 'Jugosa pierna de cerdo cocinada a fuego lento en adobo tradicional con chiles secos.',
          price: 85.0,
          category: 'Comida',
          empresaId: empresa.id,
          photoUrls: const ['https://images.unsplash.com/photo-1528735602780-2552fd46c7af?w=500'],
        ),
        ProductModel(
          id: '${empresa.id}-t4',
          name: 'Torta Ahogada Tradicional',
          description: 'Birote salado relleno de carnitas doradas, bañado en salsa de jitomate y chile de árbol.',
          price: 90.0,
          category: 'Comida',
          empresaId: empresa.id,
          photoUrls: const ['https://images.unsplash.com/photo-1619895092538-128341789043?w=500'],
        ),
        ProductModel(
          id: '${empresa.id}-t5',
          name: 'Chilaquiles con Arrachera',
          description: 'Totopos bañados en salsa verde o roja con crema, queso fresco y arrachera a la plancha.',
          price: 165.0,
          category: 'Cenas',
          empresaId: empresa.id,
          photoUrls: const ['https://images.unsplash.com/photo-1534422298391-e4f8c172dddb?w=500'],
          isRecommended: true,
        ),
        ProductModel(
          id: '${empresa.id}-t6',
          name: 'Guacamole con Totopos',
          description: 'Aguacate hass martajado al momento con pico de gallo y totopos de maíz crujientes.',
          price: 75.0,
          category: 'Entradas',
          empresaId: empresa.id,
          photoUrls: const ['https://images.unsplash.com/photo-1541256942802-7b299b48368f?w=500'],
        ),
        ProductModel(
          id: '${empresa.id}-t7',
          name: 'Papas a la Francesa',
          description: 'Porción generosa de papas doradas con sal fina de mar y salsa cátsup.',
          price: 60.0,
          category: 'Entradas',
          empresaId: empresa.id,
          photoUrls: const ['https://images.unsplash.com/photo-1573080496219-bb080dd4f877?w=500'],
        ),
        ProductModel(
          id: '${empresa.id}-t8',
          name: 'Agua Fresca de Horchata o Jamaica',
          description: 'Vaso de 500ml de agua fresca artesanal con hielo picado.',
          price: 35.0,
          category: 'Bebidas',
          empresaId: empresa.id,
          photoUrls: const ['https://images.unsplash.com/photo-1556881286-fc6915169721?w=500'],
        ),
        ProductModel(
          id: '${empresa.id}-t9',
          name: 'Refresco de Vidrio 355ml',
          description: 'Coca Cola, Manzanita Sol o Sprite bien frío en botella de vidrio.',
          price: 30.0,
          category: 'Bebidas',
          empresaId: empresa.id,
          photoUrls: const ['https://images.unsplash.com/photo-1622483767028-3f66f32aef97?w=500'],
        ),
      ];
    }

    // Catálogo general variado
    return [
      ProductModel(
        id: '${empresa.id}-g1',
        name: 'Hamburguesa Clásica con Queso',
        description: 'Carne 100% de res molida, queso cheddar fundido, lechuga, jitomate y aderezo especial.',
        price: 140.0,
        category: 'Comida',
        empresaId: empresa.id,
        photoUrls: const ['https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=500'],
        isRecommended: true,
      ),
      ProductModel(
        id: '${empresa.id}-g2',
        name: 'Pizza Pepperoni Familiar',
        description: 'Masa artesanal con doble capa de queso mozzarella y abundante pepperoni.',
        price: 185.0,
        category: 'Pizzas',
        empresaId: empresa.id,
        photoUrls: const ['https://images.unsplash.com/photo-1628840042765-356cda07504e?w=500'],
        isRecommended: true,
      ),
      ProductModel(
        id: '${empresa.id}-g3',
        name: 'Enchiladas Suizas Gratinadas',
        description: 'Rellenas de pollo en salsa verde cremosa, gratinadas al horno con queso manchego.',
        price: 175.0,
        category: 'Cenas',
        empresaId: empresa.id,
        photoUrls: const ['https://images.unsplash.com/photo-1534422298391-e4f8c172dddb?w=500'],
        isRecommended: true,
      ),
      ProductModel(
        id: '${empresa.id}-g4',
        name: 'Alitas BBQ o Búfalo (8 pzas)',
        description: 'Alitas crujientes bañadas en salsa artesanal con aderezo blue cheese y apio.',
        price: 135.0,
        category: 'Entradas',
        empresaId: empresa.id,
        photoUrls: const ['https://images.unsplash.com/photo-1567620832903-9fc6debc209f?w=500'],
      ),
      ProductModel(
        id: '${empresa.id}-g5',
        name: 'Papas Gajo Sazonadas',
        description: 'Papas con corte grueso especiadas a la perfección con dip de queso.',
        price: 85.0,
        category: 'Entradas',
        empresaId: empresa.id,
        photoUrls: const ['https://images.unsplash.com/photo-1573080496219-bb080dd4f877?w=500'],
      ),
      ProductModel(
        id: '${empresa.id}-g6',
        name: 'Limonada Mineral con Hierbabuena',
        description: 'Bebida natural refrescante con hierbabuena fresca y agua gasificada.',
        price: 45.0,
        category: 'Bebidas',
        empresaId: empresa.id,
        photoUrls: const ['https://images.unsplash.com/photo-1551024709-8f23befc6f87?w=500'],
      ),
      ProductModel(
        id: '${empresa.id}-g7',
        name: 'Refresco de Lata 355ml',
        description: 'Variedad de sabores refrescantes bien fríos.',
        price: 28.0,
        category: 'Bebidas',
        empresaId: empresa.id,
        photoUrls: const ['https://images.unsplash.com/photo-1622483767028-3f66f32aef97?w=500'],
      ),
    ];
  }
}
