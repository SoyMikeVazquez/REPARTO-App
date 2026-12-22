import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/reparto_animations.dart';
import '../../core/widgets/reparto_card.dart';
import '../../core/widgets/reparto_qr_widget.dart';
import '../../models/empresa_model.dart';
import '../../models/product_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/orders_provider.dart';
import '../../providers/cart_provider.dart';
import 'cart_checkout_sheet.dart';

/// Pantalla de Menú Digital y Productos de un Negocio Afiliado
/// Réplica hiper-fiel de cada segundo del video de referencia (hdhdh.mp4):
/// - 00:00-00:03: Portada gastronómica con logo circular blanco flotante y subtítulo espaciado
/// - 00:05: Top bar con badge "Código #6159", carrusel de promos con dots, buscador pill "¿Qué se te antoja?"
/// - 00:05-00:07: Chips de categorías ("🍴 Cenas", "🥤 Bebidas", "🥗 Entradas"), sección "🍴 Cenas",
///   platillos (Pan Francés, Toast de Aguacate, Enchiladas, Enchiladas Suizas, Jugos) con botón "+" terracota
/// - 00:06: Toast flotante animado idéntico ("✓ Enchiladas / Agregadas a tu pedido")
/// - 00:07: Barra de navegación inferior ("🍴 Menú", "🛍️ Mi pedido", "🪑 Mi mesa / Sucursales", "💬 Ayuda")
/// - 00:08: Modal "Los imperdibles" con badge "⭐ Recomendado", sugerencia automática y botón "Agregar y enviar pedido +"
class BusinessMenuScreen extends StatefulWidget {
  final EmpresaModel empresa;

  const BusinessMenuScreen({super.key, required this.empresa});

  @override
  State<BusinessMenuScreen> createState() => _BusinessMenuScreenState();
}

class _BusinessMenuScreenState extends State<BusinessMenuScreen> {
  // Paleta unificada con REPARTO-Dashboard
  static const Color _terracotta = RepartoColors.primaryOrange;
  static const Color _warmBg = RepartoColors.lightBg;
  static const Color _cardBorder = RepartoColors.lightBorder;

  final TextEditingController _searchController = TextEditingController();
  final PageController _promoPageController = PageController();
  int _currentPromoIndex = 0;
  Timer? _promoAutoScrollTimer;

  bool _isLoading = true;
  List<ProductModel> _allProducts = [];
  String _selectedCategory = 'Todo';
  String _searchQuery = '';
  int _currentBottomNavIndex = 0; // 0: Menú, 1: Mi pedido, 2: Sucursales, 3: Ayuda

  // Carrito de compras local (idProducto -> cantidad)
  final Map<String, int> _cart = {};

  // Estado para la notificación flotante del video (00:06)
  String? _toastProductName;

  @override
  void initState() {
    super.initState();
    // 1. Cargar catálogo inmediatamente para renderizado instantáneo (0ms)
    _allProducts = ProductModel.getCatalogForEmpresa(widget.empresa);
    _isLoading = false;

    // 2. Consultar en segundo plano productos de Supabase
    _fetchProducts();

    // Sincronizar carrito local con CartProvider si ya contiene productos de este negocio
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final cartProv = _getCartProvider(context);
      if (cartProv != null && cartProv.empresa?.id == widget.empresa.id) {
        setState(() {
          for (final item in cartProv.itemsList) {
            _cart[item.product.id] = item.quantity;
          }
        });
      }
    });

    // Auto-scroll del carrusel de promociones
    _promoAutoScrollTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted || !_promoPageController.hasClients) return;
      final nextIndex = (_currentPromoIndex + 1) % 3;
      _promoPageController.animateToPage(
        nextIndex,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
      );
    });
  }

  CartProvider? _getCartProvider(BuildContext context, {bool listen = false}) {
    try {
      return Provider.of<CartProvider>(context, listen: listen);
    } catch (_) {
      return null;
    }
  }

  void _showDifferentBusinessDialog(BuildContext context, ProductModel product, int quantity) {
    final cartProv = _getCartProvider(context);
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(
          '¿Iniciar nueva canasta?',
          style: GoogleFonts.outfit(fontWeight: FontWeight.w800, fontSize: 18),
        ),
        content: Text(
          'Ya tienes productos de ${cartProv?.empresa?.name ?? "otro negocio"}. Si agregas productos de ${widget.empresa.name}, se vaciará tu carrito actual.',
          style: GoogleFonts.inter(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text('Cancelar', style: GoogleFonts.inter(color: Colors.grey)),
          ),
          Container(
            decoration: BoxDecoration(
              color: _terracotta,
              borderRadius: BorderRadius.circular(9999),
            ),
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                shape: const StadiumBorder(),
              ),
              onPressed: () {
                Navigator.pop(dialogCtx);
                cartProv?.addItem(
                  product,
                  quantity: quantity,
                  empresa: widget.empresa,
                  replaceIfDifferent: true,
                );
                setState(() {
                  _cart.clear();
                  _cart[product.id] = quantity;
                });
                _showAddedToast(product.name);
              },
              child: Text(
                'Iniciar nueva canasta',
                style: GoogleFonts.inter(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    _promoPageController.dispose();
    _promoAutoScrollTimer?.cancel();
    super.dispose();
  }

  Future<void> _fetchProducts() async {
    try {
      final loaded = await ProductModel.loadFullMenu(widget.empresa)
          .timeout(const Duration(seconds: 3));

      if (mounted && loaded.isNotEmpty) {
        setState(() {
          _allProducts = loaded;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Carga secundaria de menú: $e');
      if (mounted && _isLoading) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _showAddedToast(String productName) {
    HapticFeedback.lightImpact();
    setState(() {
      _toastProductName = productName;
    });
  }

  void _addToCart(ProductModel product) {
    final cartProv = _getCartProvider(context);
    if (cartProv != null && cartProv.isFromDifferentEmpresa(widget.empresa)) {
      _showDifferentBusinessDialog(context, product, 1);
      return;
    }
    cartProv?.addItem(product, empresa: widget.empresa);
    setState(() {
      _cart[product.id] = (_cart[product.id] ?? 0) + 1;
    });
    _showAddedToast(product.name);
  }

  void _removeFromCart(ProductModel product) {
    final cartProv = _getCartProvider(context);
    cartProv?.decrementQuantity(product.id);
    setState(() {
      final current = _cart[product.id] ?? 0;
      if (current <= 1) {
        _cart.remove(product.id);
      } else {
        _cart[product.id] = current - 1;
      }
    });
  }

  int get _totalCartItems => _cart.values.fold(0, (sum, qty) => sum + qty);

  double get _totalCartAmount {
    double total = 0.0;
    for (final entry in _cart.entries) {
      final p = _allProducts.firstWhere(
        (prod) => prod.id == entry.key,
        orElse: () => ProductModel(
          id: entry.key,
          name: '',
          description: '',
          price: 0,
          category: '',
          empresaId: '',
        ),
      );
      total += (p.price * entry.value);
    }
    return total;
  }

  List<String> get _categories {
    final set = <String>{'Todo'};
    for (final p in _allProducts) {
      if (p.category.trim().isNotEmpty) {
        set.add(p.category.trim());
      }
    }
    return set.toList();
  }

  List<ProductModel> get _filteredProducts {
    return _allProducts.where((p) {
      final matchesCategory =
          _selectedCategory == 'Todo' || p.category.toLowerCase() == _selectedCategory.toLowerCase();
      final matchesSearch = _searchQuery.isEmpty ||
          p.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          p.description.toLowerCase().contains(_searchQuery.toLowerCase());
      return matchesCategory && matchesSearch;
    }).toList();
  }

  String _getCuisineSubtitle() {
    final nameLower = widget.empresa.name.toLowerCase();
    if (nameLower.contains('pizza')) return 'PIZZERÍA ARTESANAL & TRATTORIA';
    if (nameLower.contains('torta')) return 'COCINA MEXICANA & ANTOJITOS';
    return 'RESTAURANTE & MENÚ DIGITAL';
  }

  String _getHeroCoverPhoto() {
    final nameLower = widget.empresa.name.toLowerCase();
    if (nameLower.contains('pizza')) {
      return 'https://images.unsplash.com/photo-1513104890138-7c749659a591?w=900';
    }
    if (nameLower.contains('torta')) {
      return 'https://images.unsplash.com/photo-1504674900247-0877df9cc836?w=900';
    }
    return 'https://images.unsplash.com/photo-1555396273-367ea4eb4db5?w=900';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasLogo = widget.empresa.logoUrl != null && widget.empresa.logoUrl!.isNotEmpty;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF111111) : _warmBg,
      body: Stack(
        children: [
          CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              // =============================================================
              // 1. ENCABEZADO COMPLETO: PORTADA, LOGO, TÍTULO, PROMOS Y CATEGORÍAS
              // =============================================================
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    // Portada panorámica con logo flotante solapado sobre el borde inferior
                    Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.bottomCenter,
                      children: [
                        // Foto de comida panorámica de alta calidad
                        Image.network(
                          _getHeroCoverPhoto(),
                          height: 175,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Container(
                            height: 175,
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  RepartoColors.primaryOrangeGradientStart,
                                  RepartoColors.primaryOrange,
                                ],
                              ),
                            ),
                          ),
                        ),

                        // Sombra degradada para profundidad
                        Container(
                          height: 175,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.black.withValues(alpha: 0.35),
                                Colors.black.withValues(alpha: 0.08),
                                Colors.transparent,
                              ],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                          ),
                        ),

                        // Logo circular flotante blanco con borde fino y sombra (100% sobre la foto)
                        Positioned(
                          bottom: -36,
                          child: Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white,
                              border: Border.all(color: Colors.white, width: 3.5),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.15),
                                  blurRadius: 16,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: ClipOval(
                              child: hasLogo
                                  ? Image.network(
                                      widget.empresa.logoUrl!,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => const Icon(
                                        Icons.restaurant_outlined,
                                        size: 34,
                                        color: _terracotta,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.restaurant_outlined,
                                      size: 34,
                                      color: _terracotta,
                                    ),
                            ),
                          ),
                        ),
                      ],
                    ),

                    // Espacio exacto para los 36px inferiores del logo + 8px hacia el título
                    const SizedBox(height: 44),

                    // Título del restaurante (Outfit Bold) y botón interactivo para proyectar QR
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              widget.empresa.name,
                              style: GoogleFonts.outfit(
                                fontSize: 21,
                                fontWeight: FontWeight.w800,
                                color: isDark ? Colors.white : const Color(0xFF1A1A1A),
                                letterSpacing: -0.3,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                          const SizedBox(width: 8),
                          BouncingTap(
                            onTap: () => _showBusinessQrModal(context, isDark),
                            child: const AuraIconCircle(
                              icon: Icons.qr_code_2_outlined,
                              size: 30,
                              iconSize: 16,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 2),

                    // Subtítulo mayúscula espaciado ("COCINA MEXICANA", "TRATTORIA", etc.)
                    Text(
                      _getCuisineSubtitle(),
                      style: GoogleFonts.inter(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.grey.shade400 : const Color(0xFF8A8A8A),
                        letterSpacing: 1.5,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),

                    SizedBox(
                      height: 110,
                      child: PageView(
                        controller: _promoPageController,
                        onPageChanged: (idx) => setState(() => _currentPromoIndex = idx),
                        children: [
                          _buildPromoBanner(
                            title: 'Configura tus comidas',
                            subtitle: 'Aprovecha promociones exclusivas a tu hora',
                            tag: 'Lunes a Jueves',
                            bgColor: const Color(0xFFFFF4EE),
                            textColor: const Color(0xFF8C341C),
                            imageUrl:
                                'https://images.unsplash.com/photo-1544025162-d76694265947?w=400',
                          ),
                          _buildPromoBanner(
                            title: 'Lunes 2x1 en Limonadas',
                            subtitle: 'Bebidas refrescantes en tu orden hoy',
                            tag: 'Ver ahora ›',
                            bgColor: const Color(0xFFF0FDF4),
                            textColor: const Color(0xFF166534),
                            imageUrl:
                                'https://images.unsplash.com/photo-1613478223719-2ab802602423?w=400',
                          ),
                          _buildPromoBanner(
                            title: 'Entrega con Pídelo Seguro',
                            subtitle: 'Rastreo directo y seguro hasta tu ubicación',
                            tag: 'Express',
                            bgColor: const Color(0xFFFEF3C7),
                            textColor: const Color(0xFF92400E),
                            imageUrl:
                                'https://images.unsplash.com/photo-1528735602780-2552fd46c7af?w=400',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),

                    // Indicador de 3 puntos (Pill activa + círculos)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(3, (index) {
                        final isActive = _currentPromoIndex == index;
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 260),
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          width: isActive ? 16 : 5,
                          height: 5,
                          decoration: BoxDecoration(
                            color: isActive
                                ? _terracotta
                                : (isDark ? Colors.grey.shade700 : const Color(0xFFD8D2CB)),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 10),

                    // Buscador pill "¿Qué se te antoja?" (Máximo border radius)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Container(
                        height: 46,
                        decoration: BoxDecoration(
                          color: isDark ? RepartoColors.darkCard : Colors.white,
                          borderRadius: BorderRadius.circular(9999),
                          border: Border.all(
                            color: isDark ? const Color(0xFF262626) : RepartoColors.lightBorder,
                            width: 1,
                          ),
                          boxShadow: isDark
                              ? null
                              : [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.04),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            Icon(
                              Icons.search_outlined,
                              size: 19,
                              color: isDark ? Colors.grey.shade400 : const Color(0xFF8E8A85),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _searchController,
                                onChanged: (val) {
                                  setState(() => _searchQuery = val.trim());
                                },
                                style: GoogleFonts.inter(
                                  fontSize: 13.5,
                                  color: isDark ? Colors.white : const Color(0xFF1A1A1A),
                                ),
                                decoration: InputDecoration(
                                  hintText: '¿Qué se te antoja?',
                                  hintStyle: GoogleFonts.inter(
                                    fontSize: 13.5,
                                    color: isDark ? Colors.grey.shade500 : const Color(0xFF8E8A85),
                                  ),
                                  border: InputBorder.none,
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                                ),
                              ),
                            ),
                            if (_searchQuery.isNotEmpty)
                              GestureDetector(
                                onTap: () {
                                  _searchController.clear();
                                  setState(() => _searchQuery = '');
                                },
                                child: const Icon(Icons.close_outlined,
                                    size: 18, color: Color(0xFF8E8A85)),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Chips de categorías (Horizontal scroll)
                    SizedBox(
                      height: 38,
                      child: ListView.separated(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        scrollDirection: Axis.horizontal,
                        itemCount: _categories.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, index) {
                          final cat = _categories[index];
                          final isSelected = _selectedCategory == cat;

                          return BouncingTap(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _selectedCategory = cat);
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? RepartoColors.slateInk
                                    : (isDark ? const Color(0xFF171717) : Colors.white),
                                borderRadius: BorderRadius.circular(9999),
                                border: Border.all(
                                  color: isSelected
                                      ? RepartoColors.slateInk
                                      : (isDark ? const Color(0xFF262626) : RepartoColors.lightBorder),
                                  width: 1.2,
                                ),
                                boxShadow: isSelected
                                    ? [
                                        BoxShadow(
                                          color: Colors.black.withValues(alpha: 0.16),
                                          blurRadius: 10,
                                          offset: const Offset(0, 3),
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    _getCategoryIconData(cat),
                                    size: 14,
                                    color: isSelected
                                        ? const Color(0xFFFF7438)
                                        : (isDark ? Colors.white70 : const Color(0xFF333333)),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    cat,
                                    style: GoogleFonts.outfit(
                                      fontSize: 12.5,
                                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                                      color: isSelected
                                          ? Colors.white
                                          : (isDark ? Colors.white70 : const Color(0xFF2B2B2B)),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),

              // =============================================================
              // 4. ENCABEZADO DE SECCIÓN (VIDEO 00:05: "Cenas")
              // =============================================================
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
                  child: Row(
                    children: [
                      Icon(
                        _getCategoryIconData(_selectedCategory),
                        size: 18,
                        color: isDark ? Colors.white : const Color(0xFF1A1A1A),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _selectedCategory == 'Todo' ? 'Menú y Especialidades' : _selectedCategory,
                        style: GoogleFonts.outfit(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: isDark ? Colors.white : const Color(0xFF1A1A1A),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${_filteredProducts.length} ${_filteredProducts.length == 1 ? 'opción' : 'opciones'}',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: isDark ? Colors.grey.shade400 : const Color(0xFF8A8A8A),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // =============================================================
              // 5. LISTA DE PRODUCTOS (EXACTA AL VIDEO 00:05 - 00:07)
              // =============================================================
              if (_isLoading)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: Center(
                      child: CircularProgressIndicator(color: _terracotta),
                    ),
                  ),
                )
              else if (_filteredProducts.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AuraIconCircle(
                          icon: _searchQuery.isNotEmpty
                              ? Icons.search_off_outlined
                              : Icons.restaurant_menu_outlined,
                          size: 64,
                          iconSize: 30,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          _searchQuery.isNotEmpty
                              ? 'Sin resultados para "$_searchQuery"'
                              : 'Aún no hay productos en este negocio',
                          style: GoogleFonts.outfit(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: isDark ? Colors.white : const Color(0xFF1A1A1A),
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _searchQuery.isNotEmpty
                              ? 'Prueba buscando con otra palabra o revisa otra categoría.'
                              : 'Los productos dados de alta en la base de datos para este negocio aparecerán aquí.',
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            color: isDark ? Colors.grey.shade400 : const Color(0xFF8A8A8A),
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 2, 18, 90),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final product = _filteredProducts[index];
                        final qtyInCart = _cart[product.id] ?? 0;

                        return FadeSlideEntrance(
                          delay: Duration(milliseconds: 30 + (index * 30)),
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _buildVideoAccurateProductCard(
                              context: context,
                              product: product,
                              qtyInCart: qtyInCart,
                              isDark: isDark,
                            ),
                          ),
                        );
                      },
                      childCount: _filteredProducts.length,
                    ),
                  ),
                ),
            ],
          ),

          // =================================================================
          // NOTIFICACIÓN FLOTANTE ANIMADA (IDÉNTICA A VIDEO 00:06)
          // =================================================================
          if (_toastProductName != null)
            Positioned(
              top: MediaQuery.of(context).padding.top + 16,
              left: 20,
              right: 20,
              child: AnimatedOrderToast(
                key: ValueKey(_toastProductName! + DateTime.now().millisecondsSinceEpoch.toString()),
                productName: _toastProductName!,
                subtitle: 'Agregadas a tu pedido',
                onDismissed: () {
                  if (mounted) setState(() => _toastProductName = null);
                },
              ),
            ),

          // =================================================================
          // BARRA INFERIOR DE NAVEGACIÓN (IDÉNTICA A VIDEO 00:05, 00:06, 00:07)
          // =================================================================
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _buildBottomNavigationAndCartBar(isDark),
          ),

          // =================================================================
          // BOTONES SUPERIORES FLOTANTES (Regresar y Código #6159 en Liquid Glass)
          // =================================================================
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            left: 14,
            child: BouncingTap(
              onTap: () => Navigator.pop(context),
              child: GlassContainer(
                shape: const LiquidOval(),
                settings: const LiquidGlassSettings(
                  thickness: 20,
                  blur: 14,
                  glassColor: Color(0xD4121212),
                ),
                padding: const EdgeInsets.all(9),
                child: const Icon(
                  Icons.arrow_back_ios_new_outlined,
                  size: 16,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            right: 14,
            child: BouncingTap(
              onTap: () => _showBusinessQrModal(context, isDark),
              child: GlassContainer(
                shape: const LiquidRoundedSuperellipse(borderRadius: 9999),
                settings: const LiquidGlassSettings(
                  thickness: 20,
                  blur: 14,
                  glassColor: Color(0xD4121212),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.qr_code_2_outlined,
                      size: 14,
                      color: Color(0xFFFF7438),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Código #${widget.empresa.displayCode}',
                      style: GoogleFonts.outfit(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================================
  // TARJETA DE PRODUCTO (RÉPLICA EXACTA DEL VIDEO 00:05 - 00:07)
  // =========================================================================
  Widget _buildVideoAccurateProductCard({
    required BuildContext context,
    required ProductModel product,
    required int qtyInCart,
    required bool isDark,
  }) {
    final photo = product.primaryPhotoUrl;

    return BouncingTap(
      onTap: () => _showProductDetailModal(context, product, isDark),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF171717) : Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: isDark ? const Color(0xFF262626) : _cardBorder,
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.035),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Foto cuadrada redondeada a la izquierda (76x76)
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Container(
                width: 76,
                height: 76,
                color: isDark ? const Color(0xFF262626) : const Color(0xFFF6F3EE),
                child: (photo != null && photo.isNotEmpty)
                    ? Image.network(
                        photo,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => _buildPlaceholderPhoto(product),
                      )
                    : _buildPlaceholderPhoto(product),
              ),
            ),
            const SizedBox(width: 14),

            // Contenido central: Nombre, Ingredientes, Precio
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    style: GoogleFonts.outfit(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : const Color(0xFF1A1A1A),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    product.description.isNotEmpty
                        ? product.description
                        : 'Preparado al momento con ingredientes frescos.',
                    style: GoogleFonts.inter(
                      fontSize: 11.5,
                      color: isDark ? Colors.grey.shade400 : const Color(0xFF757575),
                      height: 1.25,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '\$${product.price.toStringAsFixed(2)}',
                    style: GoogleFonts.outfit(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: _terracotta,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(width: 8),

            // Botón circular terracota con "+" (Exacto al video de referencia)
            Align(
              alignment: Alignment.center,
              child: qtyInCart == 0
                  ? BouncingTap(
                      onTap: () => _addToCart(product),
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: _terracotta,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: _terracotta.withValues(alpha: 0.35),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.add_outlined,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    )
                  : Container(
                      decoration: BoxDecoration(
                        color: _terracotta.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(9999),
                        border: Border.all(color: _terracotta, width: 1.2),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          BouncingTap(
                            onTap: () => _removeFromCart(product),
                            child: const Padding(
                              padding: EdgeInsets.all(4.0),
                              child: Icon(Icons.remove_outlined, size: 16, color: _terracotta),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Text(
                              '$qtyInCart',
                              style: GoogleFonts.outfit(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: _terracotta,
                              ),
                            ),
                          ),
                          BouncingTap(
                            onTap: () => _addToCart(product),
                            child: const Padding(
                              padding: EdgeInsets.all(4.0),
                              child: Icon(Icons.add_outlined, size: 16, color: _terracotta),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlaceholderPhoto(ProductModel product, {bool isDark = false}) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF262626) : const Color(0xFFF5F5F5),
      ),
      child: Center(
        child: Icon(
          _getCategoryIconData(product.category),
          size: 28,
          color: isDark ? Colors.grey.shade400 : const Color(0xFFA3A3A3),
        ),
      ),
    );
  }

  // =========================================================================
  // BANNER DE PROMOCIONES (PAGEVIEW)
  // =========================================================================
  Widget _buildPromoBanner({
    required String title,
    required String subtitle,
    required String tag,
    required Color bgColor,
    required Color textColor,
    required String imageUrl,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 18),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: textColor.withValues(alpha: 0.15)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  title,
                  style: GoogleFonts.outfit(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: GoogleFonts.inter(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    color: textColor.withValues(alpha: 0.85),
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  tag,
                  style: GoogleFonts.inter(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: _terracotta,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(
              imageUrl,
              fit: BoxFit.cover,
              width: 70,
              height: 70,
              errorBuilder: (_, _, _) => const SizedBox(width: 70, height: 70),
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================================
  // BARRA DE NAVEGACIÓN Y CARRITO EN LIQUID GLASS (ESTÉTICA VIDRIO LÍQUIDO)
  // =========================================================================
  Widget _buildBottomNavigationAndCartBar(bool isDark) {
    final cartProv = _getCartProvider(context, listen: true);
    final count = cartProv?.totalItemsCount ?? _totalCartItems;
    final totalAmt = cartProv?.total ?? (_totalCartAmount + 35.0);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 1. Barra flotante de carrito en Liquid Glass (si hay artículos)
        if (count > 0)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: FadeSlideEntrance(
              offset: const Offset(0, 0.4),
              child: BouncingTap(
                onTap: () => _showCartSummarySheet(context, isDark),
                child: GlassContainer(
                  shape: const LiquidRoundedSuperellipse(borderRadius: 9999),
                  glowIntensity: 0.35,
                  settings: const LiquidGlassSettings(
                    thickness: 24,
                    blur: 18,
                    glassColor: Color(0xE0121212),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              RepartoColors.primaryOrangeGradientStart,
                              RepartoColors.primaryOrange,
                            ],
                          ),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '$count',
                          style: GoogleFonts.outfit(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        count == 1 ? "1 artículo" : "$count artículos",
                        style: GoogleFonts.inter(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFFD4D4D4),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        'Ver Pedido • \$${totalAmt.toStringAsFixed(2)} MXN',
                        style: GoogleFonts.outfit(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.arrow_forward_ios_outlined, color: Color(0xFFFF7438), size: 13),
                    ],
                  ),
                ),
              ),
            ),
          ),

        // 2. Barra de Navegación Flotante Dark Blur (GlassTabBar.bottom)
        GlassTabBar.bottom(
          horizontalPadding: 16,
          verticalPadding: 12,
          barHeight: 64,
          barBorderRadius: 9999,
          settings: const LiquidGlassSettings(
            thickness: 24,
            blur: 16,
            glassColor: Color(0xDE121212),
          ),
          tabs: [
            const GlassTab(
              icon: Icon(Icons.restaurant_menu_outlined, size: 22),
              activeIcon: Icon(Icons.restaurant_menu_outlined, size: 24),
              label: 'Menú',
              glowColor: RepartoColors.primaryOrange,
            ),
            GlassTab(
              icon: count > 0
                  ? Badge(
                      label: Text('$count'),
                      backgroundColor: _terracotta,
                      child: const Icon(Icons.receipt_long_outlined, size: 22),
                    )
                  : const Icon(Icons.receipt_long_outlined, size: 22),
              activeIcon: count > 0
                  ? Badge(
                      label: Text('$count'),
                      backgroundColor: _terracotta,
                      child: const Icon(Icons.receipt_long_outlined, size: 24),
                    )
                  : const Icon(Icons.receipt_long_outlined, size: 24),
              label: 'Mi pedido',
              glowColor: RepartoColors.primaryOrange,
            ),
            const GlassTab(
              icon: Icon(Icons.storefront_outlined, size: 22),
              activeIcon: Icon(Icons.storefront_outlined, size: 24),
              label: 'Sucursales',
              glowColor: RepartoColors.primaryOrange,
            ),
          ],
          extraButton: GlassTabBarExtraButton(
            icon: const Icon(Icons.chat_bubble_outline, size: 22),
            label: 'Ayuda',
            onTap: () => _handleHelpOrLogout(context, isDark),
            iconColor: const Color(0xFF10B981),
          ),
          selectedIndex: _currentBottomNavIndex.clamp(0, 2),
          onTabSelected: (index) {
            setState(() => _currentBottomNavIndex = index);
            if (index == 0) {
              // Menú
            } else if (index == 1) {
              // Mi pedido
              if (count > 0) {
                _showCartSummarySheet(context, isDark);
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Aún no has agregado platillos a tu canasta.'),
                    duration: Duration(seconds: 2),
                  ),
                );
              }
            } else if (index == 2) {
              // Sucursales
              _showBranchesModal(context, isDark);
            }
          },
          indicatorColor: RepartoColors.primaryOrange,
          selectedIconColor: Colors.white,
          unselectedIconColor: const Color(0xFFD4D4D4),
          selectedLabelColor: Colors.white,
          unselectedLabelColor: const Color(0xFFD4D4D4),
        ),
      ],
    );
  }

  void _handleHelpOrLogout(BuildContext context, bool isDark) {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF111111) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.grey.shade700 : const Color(0xFFE5E5E5),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Centro de Atención y Sesión',
                style: GoogleFonts.outfit(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : const Color(0xFF111111),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '¿En qué podemos apoyarte con tu pedido o tu cuenta?',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: isDark ? Colors.grey.shade400 : const Color(0xFF737373),
                ),
              ),
              const SizedBox(height: 20),
              // Opción 1: WhatsApp
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                tileColor: const Color(0xFF10B981).withValues(alpha: 0.1),
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: const BoxDecoration(
                    color: Color(0xFF10B981),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.chat_outlined, color: Colors.white, size: 20),
                ),
                title: Text(
                  'Ayuda por WhatsApp',
                  style: GoogleFonts.outfit(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: isDark ? Colors.white : const Color(0xFF111111),
                  ),
                ),
                subtitle: Text(
                  'Contacta directamente a soporte o al negocio',
                  style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF10B981)),
                ),
                trailing: const Icon(Icons.arrow_forward_ios_outlined, size: 14, color: Color(0xFF10B981)),
                onTap: () async {
                  Navigator.pop(sheetCtx);
                  String phone = '528116508445';
                  if (widget.empresa.phones.isNotEmpty) {
                    final clean = widget.empresa.phones.first.replaceAll(RegExp(r'[^0-9]'), '');
                    if (clean.isNotEmpty) phone = clean;
                  }
                  final uri = Uri.parse('https://wa.me/$phone?text=Hola,%20tengo%20una%20duda%20sobre%20mi%20pedido%20en%20${Uri.encodeComponent(widget.empresa.name)}');
                  if (await canLaunchUrl(uri)) {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                },
              ),
              const SizedBox(height: 10),
              // Opción 2: Cerrar Sesión
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                tileColor: isDark ? const Color(0xFF171717) : const Color(0xFFF5F5F5),
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.grey.shade700 : const Color(0xFFE5E5E5),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.logout_outlined,
                    color: isDark ? Colors.white70 : const Color(0xFF525252),
                    size: 20,
                  ),
                ),
                title: Text(
                  'Cerrar Sesión de Cliente',
                  style: GoogleFonts.outfit(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: isDark ? Colors.white : const Color(0xFF111111),
                  ),
                ),
                subtitle: Text(
                  'Desconectar sesión y volver a la pantalla de acceso',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: isDark ? Colors.grey.shade400 : const Color(0xFF737373),
                  ),
                ),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _confirmLogout(context);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _confirmLogout(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('¿Cerrar Sesión?', style: GoogleFonts.outfit(fontWeight: FontWeight.w800)),
        content: Text('Se cerrará tu sesión activa de cliente.', style: GoogleFonts.inter()),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text('Cancelar', style: GoogleFonts.inter(color: Colors.grey)),
          ),
          Container(
            decoration: BoxDecoration(
              color: _terracotta,
              borderRadius: BorderRadius.circular(9999),
            ),
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                shape: const StadiumBorder(),
              ),
              onPressed: () {
                Navigator.pop(dialogCtx);
                try {
                  Provider.of<AuthProvider>(context, listen: false).logout();
                  Provider.of<OrdersProvider>(context, listen: false).clearClientSession();
                  Provider.of<CartProvider>(context, listen: false).clearCart();
                } catch (_) {}
                Navigator.of(context).popUntil((route) => route.isFirst);
              },
              child: Text('Cerrar Sesión', style: GoogleFonts.inter(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================================
  // MODAL DE PROYECCIÓN DE CÓDIGO QR (qr: ^4.0.1)
  // =========================================================================
  void _showBusinessQrModal(BuildContext context, bool isDark) {
    HapticFeedback.mediumImpact();
    final url = widget.empresa.landingPageUrl;
    final displayCode = widget.empresa.displayCode;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        bool copied = false;

        return StatefulBuilder(
          builder: (modalCtx, setModalState) {
            return Container(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 14,
                bottom: MediaQuery.of(modalCtx).padding.bottom + 24,
              ),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF111111) : Colors.white,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
                border: Border(
                  top: BorderSide(
                    color: isDark ? const Color(0xFF262626) : const Color(0xFFE5E5E5),
                    width: 1.2,
                  ),
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x40000000),
                    blurRadius: 30,
                    offset: Offset(0, -8),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Handle pill
                  Container(
                    width: 44,
                    height: 5,
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF262626) : const Color(0xFFD4D4D4),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Encabezado
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: _terracotta.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.qr_code_scanner_outlined,
                              color: _terracotta,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Código QR del Menú',
                                style: GoogleFonts.outfit(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: isDark ? Colors.white : const Color(0xFF111111),
                                ),
                              ),
                              Text(
                                widget.empresa.name,
                                style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: _terracotta,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      BouncingTap(
                        onTap: () => Navigator.pop(modalCtx),
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF171717) : const Color(0xFFF5F5F5),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.close_outlined,
                            size: 18,
                            color: isDark ? Colors.white70 : const Color(0xFF737373),
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 20),

                  // Proyección del Código QR con RepartoQrWidget nativo
                  Center(
                    child: RepartoQrWidget(
                      data: url,
                      size: 230,
                      darkColor: const Color(0xFF111111),
                      lightColor: Colors.white,
                      embeddedCenterWidget: widget.empresa.logoUrl != null &&
                              widget.empresa.logoUrl!.isNotEmpty
                          ? Image.network(
                              widget.empresa.logoUrl!,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) => const Icon(
                                Icons.restaurant_outlined,
                                color: _terracotta,
                                size: 24,
                              ),
                            )
                          : const Icon(
                              Icons.restaurant_outlined,
                              color: _terracotta,
                              size: 24,
                            ),
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Badge de código de mesa/negocio
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF171717) : const Color(0xFFFAFAFA),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isDark ? const Color(0xFF262626) : const Color(0xFFE5E5E5),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.tag_outlined,
                          size: 14,
                          color: _terracotta,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Código #$displayCode',
                          style: GoogleFonts.outfit(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: isDark ? Colors.white : const Color(0xFF171717),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),

                  // URL Pill interactiva con botón Copiar
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF171717) : const Color(0xFFF5F5F5),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isDark ? const Color(0xFF262626) : const Color(0xFFE5E5E5),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.link_outlined,
                          size: 18,
                          color: Color(0xFF737373),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            url,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.grey.shade300 : const Color(0xFF262626),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        BouncingTap(
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: url));
                            HapticFeedback.lightImpact();
                            setModalState(() => copied = true);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('✓ Enlace copiado: $url'),
                                behavior: SnackBarBehavior.floating,
                                duration: const Duration(seconds: 2),
                              ),
                            );
                            Future.delayed(const Duration(seconds: 2), () {
                              if (modalCtx.mounted) {
                                setModalState(() => copied = false);
                              }
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: copied
                                  ? const Color(0xFF10B981)
                                  : _terracotta.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  copied ? Icons.check_outlined : Icons.copy_outlined,
                                  size: 13,
                                  color: copied ? Colors.white : _terracotta,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  copied ? 'Copiado' : 'Copiar',
                                  style: GoogleFonts.inter(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: copied ? Colors.white : _terracotta,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Botones de acción (Abrir en Navegador & Compartir)
                  Row(
                    children: [
                      Expanded(
                        child: BouncingTap(
                          onTap: () async {
                            final uri = Uri.parse(url);
                            if (await canLaunchUrl(uri)) {
                              await launchUrl(uri, mode: LaunchMode.externalApplication);
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF171717) : const Color(0xFFF5F5F5),
                              borderRadius: BorderRadius.circular(9999),
                              border: Border.all(
                                color: isDark ? const Color(0xFF262626) : const Color(0xFFD4D4D4),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.open_in_browser_outlined,
                                  size: 18,
                                  color: isDark ? Colors.white : const Color(0xFF111111),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Abrir Menú Web',
                                  style: GoogleFonts.outfit(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: isDark ? Colors.white : const Color(0xFF111111),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: BouncingTap(
                          onTap: () async {
                            final shareText =
                                '¡Conoce el menú de ${widget.empresa.name} y haz tu pedido en línea aquí!\n$url';
                            final waUri = Uri.parse(
                                'https://wa.me/?text=${Uri.encodeComponent(shareText)}');
                            if (await canLaunchUrl(waUri)) {
                              await launchUrl(waUri, mode: LaunchMode.externalApplication);
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF25D366), Color(0xFF128C7E)],
                              ),
                              borderRadius: BorderRadius.circular(9999),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF25D366).withValues(alpha: 0.3),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.share_outlined,
                                  size: 18,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Compartir QR',
                                  style: GoogleFonts.outfit(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // =========================================================================
  // MODAL "LOS IMPERDIBLES" (RÉPLICA EXACTA DEL VIDEO 00:08)
  // =========================================================================
  void _showProductDetailModal(BuildContext context, ProductModel product, bool isDark) {
    int modalQuantity = _cart[product.id] ?? 1;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final photo = product.primaryPhotoUrl;

            return Container(
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF111111) : Colors.white,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x33000000),
                    blurRadius: 24,
                    offset: Offset(0, -6),
                  ),
                ],
              ),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Tirador de arrastre
                    Center(
                      child: Container(
                        width: 44,
                        height: 5,
                        decoration: BoxDecoration(
                          color: isDark ? Colors.grey.shade700 : const Color(0xFFE5E5E5),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Badge "Recomendado" (Video 00:08)
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF171717) : const Color(0xFFF5F5F5),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.star_outline,
                                size: 14,
                                color: isDark ? Colors.white : const Color(0xFF171717),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Recomendado',
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: isDark ? Colors.white : const Color(0xFF171717),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          onPressed: () => Navigator.pop(ctx),
                          icon: const Icon(Icons.close_outlined),
                          color: isDark ? Colors.white70 : const Color(0xFF737373),
                        ),
                      ],
                    ),

                    // Título de la sección "Los imperdibles" (Video 00:08)
                    Text(
                      'Los imperdibles',
                      style: GoogleFonts.outfit(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: isDark ? Colors.white : const Color(0xFF1A1A1A),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Foto grande del platillo con badge flotante "Sugerencia automática"
                    Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: Container(
                            height: 190,
                            width: double.infinity,
                            color: isDark ? const Color(0xFF171717) : const Color(0xFFFAFAFA),
                            child: (photo != null && photo.isNotEmpty)
                                ? Image.network(
                                    photo,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => _buildPlaceholderPhoto(product),
                                  )
                                : _buildPlaceholderPhoto(product),
                          ),
                        ),

                        // Badge "⭐ Sugerencia automática / En el momento justo" (Video 00:08)
                        Positioned(
                          left: 12,
                          bottom: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.92),
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: const [
                                BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 2))
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.auto_awesome_outlined, size: 14, color: _terracotta),
                                const SizedBox(width: 6),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Sugerencia automática',
                                      style: GoogleFonts.inter(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: const Color(0xFF1A1A1A),
                                      ),
                                    ),
                                    Text(
                                      'En el momento justo',
                                      style: GoogleFonts.inter(
                                        fontSize: 9.5,
                                        color: const Color(0xFF757575),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Título y Precio Grande
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            product.name,
                            style: GoogleFonts.outfit(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: isDark ? Colors.white : const Color(0xFF1A1A1A),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          '\$${product.price.toStringAsFixed(2)}',
                          style: GoogleFonts.outfit(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: _terracotta,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    // Descripción del platillo
                    Text(
                      product.description.isNotEmpty
                          ? product.description
                          : 'Preparado al momento con ingredientes seleccionados de primera calidad.',
                      style: GoogleFonts.inter(
                        fontSize: 13.5,
                        color: isDark ? Colors.grey.shade300 : const Color(0xFF737373),
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Selector de Cantidad
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        BouncingTap(
                          onTap: () {
                            if (modalQuantity > 1) {
                              setModalState(() => modalQuantity--);
                            }
                          },
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF262626) : const Color(0xFFF5F5F5),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.remove_outlined,
                              size: 18,
                              color: isDark ? Colors.white : const Color(0xFF111111),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Text(
                            '$modalQuantity',
                            style: GoogleFonts.outfit(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: isDark ? Colors.white : const Color(0xFF111111),
                            ),
                          ),
                        ),
                        BouncingTap(
                          onTap: () {
                            setModalState(() => modalQuantity++);
                          },
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF262626) : const Color(0xFFF5F5F5),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.add_outlined,
                              size: 18,
                              color: isDark ? Colors.white : const Color(0xFF111111),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // Botón principal: "Agregar y enviar pedido +" (Exacto a video 00:08)
                    BouncingTap(
                      onTap: () {
                        final cartProv = _getCartProvider(context);
                        if (cartProv != null && cartProv.isFromDifferentEmpresa(widget.empresa)) {
                          Navigator.pop(ctx);
                          _showDifferentBusinessDialog(context, product, modalQuantity);
                          return;
                        }
                        cartProv?.addItem(
                          product,
                          quantity: modalQuantity,
                          empresa: widget.empresa,
                        );
                        setState(() {
                          _cart[product.id] = (_cart[product.id] ?? 0) + modalQuantity;
                        });
                        Navigator.pop(ctx);
                        _showAddedToast(product.name);
                      },
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [
                              RepartoColors.primaryOrangeGradientStart,
                              RepartoColors.primaryOrange,
                              RepartoColors.primaryOrangeGradientEnd,
                            ],
                          ),
                          borderRadius: BorderRadius.circular(9999),
                          boxShadow: [
                            BoxShadow(
                              color: _terracotta.withValues(alpha: 0.35),
                              blurRadius: 14,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Center(
                          child: Text(
                            'Agregar y enviar pedido • \$${(product.price * modalQuantity).toStringAsFixed(2)} +',
                            style: GoogleFonts.outfit(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),

                    // Opción secundaria: "No, gracias, enviar pedido" (Video 00:08)
                    Center(
                      child: TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: Text(
                          'No, gracias, enviar pedido',
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.grey.shade400 : const Color(0xFF757575),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // =========================================================================
  // HOJA DE RESUMEN DEL PEDIDO (CARRITO Y CHECKOUT ESTILO RAPPI & UBER EATS)
  // =========================================================================
  void _showCartSummarySheet(BuildContext context, bool isDark) {
    CartCheckoutSheet.show(context);
  }

  void _showBranchesModal(BuildContext context, bool isDark) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF111111) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 24,
                offset: Offset(0, -6),
              ),
            ],
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 44,
                    height: 5,
                    decoration: BoxDecoration(
                      color: isDark ? Colors.grey.shade700 : const Color(0xFFE5E5E5),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Sucursales y Ubicaciones',
                      style: GoogleFonts.outfit(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: isDark ? Colors.white : const Color(0xFF111111),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close_outlined),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (widget.empresa.sucursales.isNotEmpty) ...[
                  for (final s in widget.empresa.sucursales)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF171717) : const Color(0xFFFAFAFA),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isDark ? const Color(0xFF262626) : const Color(0xFFE5E5E5),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.name, style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 4),
                            Text(s.address,
                                style: GoogleFonts.inter(
                                    fontSize: 12, color: isDark ? Colors.grey.shade300 : const Color(0xFF737373))),
                            if (s.phones.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text('Tel: ${s.phones.first}',
                                  style: GoogleFonts.inter(
                                      fontSize: 11, fontWeight: FontWeight.w600, color: const Color(0xFF10B981))),
                            ],
                          ],
                        ),
                      ),
                    ),
                ] else ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF171717) : const Color(0xFFFAFAFA),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      widget.empresa.address,
                      style: GoogleFonts.inter(
                          fontSize: 13, color: isDark ? Colors.grey.shade300 : const Color(0xFF262626)),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                BouncingTap(
                  onTap: () {
                    Navigator.pop(ctx);
                    _showBusinessQrModal(context, isDark);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF171717) : const Color(0xFFF5F5F5),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isDark ? const Color(0xFF262626) : const Color(0xFFD4D4D4),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.qr_code_2_outlined, size: 18, color: _terracotta),
                        const SizedBox(width: 8),
                        Text(
                          'Ver Código QR del Menú Digital',
                          style: GoogleFonts.outfit(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: isDark ? Colors.white : const Color(0xFF111111),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  IconData _getCategoryIconData(String category) {
    final lower = category.toLowerCase();
    if (lower.contains('cenas') || lower.contains('cena')) return Icons.restaurant_menu_outlined;
    if (lower.contains('pizza')) return Icons.local_pizza_outlined;
    if (lower.contains('torta') || lower.contains('sandwich')) return Icons.lunch_dining_outlined;
    if (lower.contains('taco')) return Icons.dinner_dining_outlined;
    if (lower.contains('hamburguesa') || lower.contains('burger')) return Icons.lunch_dining_outlined;
    if (lower.contains('bebida') || lower.contains('jugo') || lower.contains('refresco')) return Icons.local_drink_outlined;
    if (lower.contains('cafe') || lower.contains('café')) return Icons.coffee_outlined;
    if (lower.contains('postre') || lower.contains('dulce')) return Icons.cake_outlined;
    if (lower.contains('entrada') || lower.contains('snack')) return Icons.eco_outlined;
    if (lower.contains('desayuno')) return Icons.breakfast_dining_outlined;
    if (lower.contains('sushi') || lower.contains('rollo')) return Icons.set_meal_outlined;
    if (lower.contains('pasta')) return Icons.ramen_dining_outlined;
    return Icons.restaurant_menu_outlined;
  }
}
