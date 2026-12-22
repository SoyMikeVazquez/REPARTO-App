import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/reparto_card.dart';
import '../../models/order_model.dart';
import '../../providers/cart_provider.dart';
import '../../providers/orders_provider.dart';
import '../orders/order_detail_screen.dart';

class CartCheckoutSheet extends StatefulWidget {
  const CartCheckoutSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const CartCheckoutSheet(),
    );
  }

  @override
  State<CartCheckoutSheet> createState() => _CartCheckoutSheetState();
}

class _CartCheckoutSheetState extends State<CartCheckoutSheet> {
  final _addressController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _nameController = TextEditingController();
  final _notesController = TextEditingController();
  final _cashAmountController = TextEditingController();

  static const Color _terracotta = RepartoColors.primaryOrange;
  static const Color _darkBg = RepartoColors.darkBg;
  static const Color _darkCard = RepartoColors.darkCard;

  @override
  void initState() {
    super.initState();
    final cart = Provider.of<CartProvider>(context, listen: false);
    _addressController.text = cart.deliveryAddress;
    _phoneController.text = cart.customerPhone;
    _emailController.text = cart.customerEmail;
    _nameController.text = cart.customerName;
    _notesController.text = cart.deliveryNotes;
    if (cart.cashChangeFor != null) {
      _cashAmountController.text = cart.cashChangeFor!.toStringAsFixed(0);
    }
  }

  @override
  void dispose() {
    _addressController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _nameController.dispose();
    _notesController.dispose();
    _cashAmountController.dispose();
    super.dispose();
  }

  void _confirmClearCart(BuildContext context) {
    HapticFeedback.mediumImpact();
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          '¿Vaciar canasta?',
          style: GoogleFonts.outfit(fontWeight: FontWeight.w800, fontSize: 18),
        ),
        content: Text(
          'Se eliminarán todos los productos de tu carrito.',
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
                Provider.of<CartProvider>(context, listen: false).clearCart();
                Navigator.pop(context); // Cierra el modal de carrito
              },
              child: Text(
                'Vaciar',
                style: GoogleFonts.inter(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handlePlaceOrder() async {
    final cart = Provider.of<CartProvider>(context, listen: false);
    final ordersProv = Provider.of<OrdersProvider>(context, listen: false);

    final cleanPhone = _phoneController.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (cleanPhone.length < 10) {
      HapticFeedback.heavyImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Ingresa un número de teléfono válido a 10 dígitos para contactarte y rastrear tu pedido.',
            style: GoogleFonts.inter(),
          ),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    if (_addressController.text.trim().isEmpty) {
      HapticFeedback.heavyImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Por favor ingresa tu dirección de entrega.',
            style: GoogleFonts.inter(),
          ),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    // Actualizar datos en el carrito
    cart.setCustomerPhone(cleanPhone);
    cart.setCustomerEmail(_emailController.text.trim());
    cart.setDeliveryAddress(_addressController.text.trim());
    cart.setCustomerName(_nameController.text.trim().isNotEmpty ? _nameController.text.trim() : 'Cliente Reparto');
    cart.setDeliveryNotes(_notesController.text.trim());
    if (cart.paymentMethod == 'efectivo' && _cashAmountController.text.isNotEmpty) {
      cart.setCashChangeFor(double.tryParse(_cashAmountController.text));
    }

    HapticFeedback.mediumImpact();

    try {
      final createdOrder = await cart.placeOrder(ordersProvider: ordersProv);

      if (!mounted) return;

      // Cerrar la hoja de checkout
      Navigator.pop(context);

      // Mostrar celebración y opción directa de seguimiento en vivo
      _showOrderSuccessDialog(context, createdOrder);
    } catch (e) {
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al enviar pedido: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  void _showOrderSuccessDialog(BuildContext context, OrderModel? order) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
        backgroundColor: Theme.of(ctx).brightness == Brightness.dark ? _darkCard : Colors.white,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AuraIconCircle(
                icon: Icons.check_circle_outlined,
                size: 72,
                iconSize: 40,
                customColor: Color(0xFF10B981),
              ),
              const SizedBox(height: 18),
              Text(
                '¡Pedido Confirmado!',
                style: GoogleFonts.outfit(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: Theme.of(ctx).brightness == Brightness.dark ? Colors.white : const Color(0xFF111111),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Tu orden ya fue enviada a la tienda y los repartidores cercanos han sido notificados.',
                style: GoogleFonts.inter(
                  fontSize: 13.5,
                  color: Theme.of(ctx).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF737373),
                  height: 1.4,
                ),
                textAlign: TextAlign.center,
              ),
              if (order != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: Theme.of(ctx).brightness == Brightness.dark
                        ? const Color(0xFF262626).withValues(alpha: 0.4)
                        : const Color(0xFFF5F5F5),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'ID de Orden:',
                        style: GoogleFonts.inter(
                          fontSize: 12.5,
                          color: Theme.of(ctx).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF737373),
                        ),
                      ),
                      Text(
                        '#${order.displayId}',
                        style: GoogleFonts.outfit(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: _terracotta,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: const StadiumBorder(),
                        side: BorderSide(
                          color: Theme.of(ctx).brightness == Brightness.dark ? Colors.white24 : const Color(0xFFD4D4D4),
                        ),
                      ),
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(
                        'Entendido',
                        style: GoogleFonts.outfit(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Theme.of(ctx).brightness == Brightness.dark ? Colors.white : const Color(0xFF262626),
                        ),
                      ),
                    ),
                  ),
                  if (order != null) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: _terracotta,
                          borderRadius: BorderRadius.circular(9999),
                        ),
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            surfaceTintColor: Colors.transparent,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: const StadiumBorder(),
                            elevation: 0,
                          ),
                          onPressed: () {
                            Navigator.pop(ctx);
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => OrderDetailScreen(order: order),
                              ),
                            );
                          },
                          child: Text(
                            'Rastrear en Vivo',
                            style: GoogleFonts.outfit(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cart = Provider.of<CartProvider>(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    if (cart.isEmpty) {
      return Container(
        decoration: BoxDecoration(
          color: isDark ? _darkBg : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.all(32),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: isDark ? Colors.grey.shade700 : const Color(0xFFE5E5E5),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              const SizedBox(height: 24),
              Icon(
                Icons.shopping_basket_outlined,
                size: 64,
                color: isDark ? Colors.grey.shade600 : const Color(0xFFA3A3A3),
              ),
              const SizedBox(height: 14),
              Text(
                'Tu canasta está vacía',
                style: GoogleFonts.outfit(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : const Color(0xFF111111),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Explora los platillos de nuestros negocios afiliados y agrégalos a tu pedido.',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: isDark ? Colors.grey.shade400 : const Color(0xFF737373),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              Container(
                width: double.infinity,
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
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    'Ver Menú',
                    style: GoogleFonts.outfit(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      decoration: BoxDecoration(
        color: isDark ? _darkBg : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 24,
            offset: Offset(0, -6),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            // Handle superior
            const SizedBox(height: 10),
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
            const SizedBox(height: 8),

            // Encabezado de la Canasta (Rappi / Uber Eats style)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
              child: Row(
                children: [
                  // Logo / avatar del negocio
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: isDark ? _darkCard : const Color(0xFFF5F5F5),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isDark ? const Color(0xFF262626) : const Color(0xFFE5E5E5),
                      ),
                    ),
                    child: ClipOval(
                      child: (cart.empresa?.logoUrl != null && cart.empresa!.logoUrl!.isNotEmpty)
                          ? Image.network(
                              cart.empresa!.logoUrl!,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const Icon(
                                Icons.restaurant_outlined,
                                size: 20,
                                color: _terracotta,
                              ),
                            )
                          : const Icon(Icons.restaurant_outlined, size: 20, color: _terracotta),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Canasta en ${cart.empresa?.name ?? "Negocio Afiliado"}',
                          style: GoogleFonts.outfit(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: isDark ? Colors.white : const Color(0xFF111111),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          '${cart.totalItemsCount} ${cart.totalItemsCount == 1 ? "producto" : "productos"} seleccionados',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            color: isDark ? Colors.grey.shade400 : const Color(0xFF737373),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Vaciar canasta',
                    onPressed: () => _confirmClearCart(context),
                    icon: const Icon(Icons.delete_outline),
                    color: isDark ? Colors.grey.shade400 : const Color(0xFF737373),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_outlined),
                    color: isDark ? Colors.white70 : const Color(0xFF737373),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            // Contenido deslizable del carrito
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
                children: [
                  // Banner de Entrega Estimada (Uber Eats style)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: isDark ? _darkCard : const Color(0xFFFAFAFA),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isDark ? const Color(0xFF262626) : const Color(0xFFE5E5E5),
                      ),
                    ),
                    child: Row(
                      children: [
                        const AuraIconCircle(
                          icon: Icons.delivery_dining_outlined,
                          size: 38,
                          iconSize: 20,
                          customColor: Color(0xFF10B981),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Entrega estimada: 25 - 35 min',
                                style: GoogleFonts.outfit(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: isDark ? Colors.white : const Color(0xFF111111),
                                ),
                              ),
                              Text(
                                'Repartidor verificado • Pídelo Seguro',
                                style: GoogleFonts.inter(
                                  fontSize: 11.5,
                                  color: const Color(0xFF10B981),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Sección: Lista de productos en la canasta
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Productos',
                        style: GoogleFonts.outfit(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: isDark ? Colors.white : const Color(0xFF111111),
                        ),
                      ),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(50, 30),
                        ),
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.add_circle_outline, size: 16, color: _terracotta),
                        label: Text(
                          'Agregar más',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _terracotta,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  ...cart.itemsList.map((item) {
                    final photo = item.product.primaryPhotoUrl;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isDark ? _darkCard : Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isDark ? const Color(0xFF262626) : const Color(0xFFE5E5E5),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              width: 54,
                              height: 54,
                              color: isDark ? const Color(0xFF262626) : const Color(0xFFF5F5F5),
                              child: (photo != null && photo.isNotEmpty)
                                  ? Image.network(
                                      photo,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => const Icon(
                                        Icons.fastfood_outlined,
                                        size: 24,
                                        color: _terracotta,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.fastfood_outlined,
                                      size: 24,
                                      color: _terracotta,
                                    ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.product.name,
                                  style: GoogleFonts.outfit(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    color: isDark ? Colors.white : const Color(0xFF111111),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '\$${item.unitPrice.toStringAsFixed(2)} c/u',
                                  style: GoogleFonts.inter(
                                    fontSize: 12,
                                    color: isDark ? Colors.grey.shade400 : const Color(0xFF737373),
                                  ),
                                ),
                                if (item.notes != null && item.notes!.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      const Icon(Icons.edit_note_outlined, size: 14, color: _terracotta),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: Text(
                                          item.notes!,
                                          style: GoogleFonts.inter(
                                            fontSize: 11,
                                            fontStyle: FontStyle.italic,
                                            color: isDark ? Colors.white70 : const Color(0xFF525252),
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),

                          // Control [-] [qty] [+] estilo pill máximo border radius
                          Container(
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF111111) : const Color(0xFFF5F5F5),
                              borderRadius: BorderRadius.circular(9999),
                              border: Border.all(
                                color: isDark ? const Color(0xFF262626) : const Color(0xFFE5E5E5),
                              ),
                            ),
                            child: Row(
                              children: [
                                InkWell(
                                  onTap: () {
                                    HapticFeedback.lightImpact();
                                    cart.decrementQuantity(item.product.id);
                                  },
                                  borderRadius: BorderRadius.circular(20),
                                  child: Padding(
                                    padding: const EdgeInsets.all(6),
                                    child: Icon(
                                      item.quantity == 1 ? Icons.delete_outline : Icons.remove_outlined,
                                      size: 16,
                                      color: item.quantity == 1 ? Colors.redAccent : _terracotta,
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 6),
                                  child: Text(
                                    '${item.quantity}',
                                    style: GoogleFonts.outfit(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: isDark ? Colors.white : const Color(0xFF111111),
                                    ),
                                  ),
                                ),
                                InkWell(
                                  onTap: () {
                                    HapticFeedback.lightImpact();
                                    cart.incrementQuantity(item.product.id);
                                  },
                                  borderRadius: BorderRadius.circular(20),
                                  child: const Padding(
                                    padding: EdgeInsets.all(6),
                                    child: Icon(
                                      Icons.add_outlined,
                                      size: 16,
                                      color: _terracotta,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 14),

                  // Datos de entrega del cliente
                  Text(
                    'Información de Entrega',
                    style: GoogleFonts.outfit(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: isDark ? Colors.white : const Color(0xFF111111),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Dirección de entrega
                  _buildInputField(
                    controller: _addressController,
                    label: 'Dirección completa',
                    icon: Icons.location_on_outlined,
                    isDark: isDark,
                    hint: 'Calle, número, colonia y ciudad',
                  ),
                  const SizedBox(height: 10),

                  // Teléfono de contacto
                  _buildInputField(
                    controller: _phoneController,
                    label: 'Teléfono de contacto (10 dígitos)',
                    icon: Icons.phone_outlined,
                    isDark: isDark,
                    keyboardType: TextInputType.phone,
                    hint: 'Ej. 5519553333',
                  ),
                  const SizedBox(height: 10),

                  // Correo para notificación cuando llegue el pedido
                  _buildInputField(
                    controller: _emailController,
                    label: 'Correo electrónico (aviso al llegar tu pedido)',
                    icon: Icons.alternate_email_outlined,
                    isDark: isDark,
                    keyboardType: TextInputType.emailAddress,
                    hint: 'Ej. cliente@correo.com',
                  ),
                  const SizedBox(height: 10),

                  // Nombre de quien recibe
                  _buildInputField(
                    controller: _nameController,
                    label: 'Nombre de quien recibe',
                    icon: Icons.person_outline,
                    isDark: isDark,
                    hint: 'Nombre y apellido',
                  ),
                  const SizedBox(height: 10),

                  // Instrucciones adicionales para el repartidor
                  _buildInputField(
                    controller: _notesController,
                    label: 'Instrucciones para el repartidor (opcional)',
                    icon: Icons.note_alt_outlined,
                    isDark: isDark,
                    hint: 'Ej. Casa blanca con portón negro, timbre 2B',
                  ),
                  const SizedBox(height: 18),

                  // Método de Pago (Rappi style)
                  Text(
                    'Método de Pago',
                    style: GoogleFonts.outfit(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: isDark ? Colors.white : const Color(0xFF111111),
                    ),
                  ),
                  const SizedBox(height: 8),

                  Row(
                    children: [
                      Expanded(
                        child: _buildPaymentMethodOption(
                          title: 'Efectivo al recibir',
                          icon: Icons.payments_outlined,
                          isSelected: cart.paymentMethod == 'efectivo',
                          isDark: isDark,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            cart.setPaymentMethod('efectivo');
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildPaymentMethodOption(
                          title: 'Tarjeta / Digital',
                          icon: Icons.credit_card_outlined,
                          isSelected: cart.paymentMethod == 'tarjeta',
                          isDark: isDark,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            cart.setPaymentMethod('tarjeta');
                          },
                        ),
                      ),
                    ],
                  ),
                  if (cart.paymentMethod == 'efectivo') ...[
                    const SizedBox(height: 10),
                    _buildInputField(
                      controller: _cashAmountController,
                      label: '¿Con cuánto vas a pagar? (Opcional para cambio)',
                      icon: Icons.attach_money_outlined,
                      isDark: isDark,
                      keyboardType: TextInputType.number,
                      hint: 'Ej. 500',
                    ),
                  ],
                  const SizedBox(height: 20),

                  // Desglose de Costos — Sculpted Aura Container alineado a REPARTO-Dashboard
                  AuraBlackBlurCard(
                    borderRadius: 22,
                    silhouette: AuraSilhouette.kite,
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Resumen de Pago',
                                  style: GoogleFonts.outfit(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white.withValues(alpha: 0.94),
                                  ),
                                ),
                                Text(
                                  'Desglose total de tu pedido',
                                  style: GoogleFonts.inter(
                                    fontSize: 11.5,
                                    color: const Color(0xFFFFE8DC).withValues(alpha: 0.76),
                                  ),
                                ),
                              ],
                            ),
                            const AuraIconCircle(
                              icon: Icons.receipt_long_outlined,
                              size: 36,
                              iconSize: 17,
                              isDark: true,
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Subtotal productos',
                              style: GoogleFonts.inter(
                                fontSize: 12.5,
                                color: const Color(0xFFFFE8DC).withValues(alpha: 0.80),
                              ),
                            ),
                            Text(
                              '\$${cart.subtotal.toStringAsFixed(2)} MXN',
                              style: GoogleFonts.outfit(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Tarifa de entrega (Pídelo Seguro)',
                              style: GoogleFonts.inter(
                                fontSize: 12.5,
                                color: const Color(0xFFFFE8DC).withValues(alpha: 0.80),
                              ),
                            ),
                            Text(
                              '\$${cart.deliveryFee.toStringAsFixed(2)} MXN',
                              style: GoogleFonts.outfit(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF6EE7B7),
                              ),
                            ),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Divider(
                            height: 1,
                            color: Colors.white.withValues(alpha: 0.16),
                          ),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Total a pagar',
                              style: GoogleFonts.outfit(
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                              ),
                            ),
                            Text(
                              '\$${cart.total.toStringAsFixed(2)} MXN',
                              style: GoogleFonts.outfit(
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                                shadows: const [
                                  Shadow(
                                    color: Color(0x731C0602),
                                    blurRadius: 12,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Barra inferior con botón "Hacer Pedido" pill máximo
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: BoxDecoration(
                color: isDark ? _darkCard : Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.08),
                    blurRadius: 16,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: Container(
                  width: double.infinity,
                  height: 52,
                  decoration: BoxDecoration(
                    color: cart.isPlacingOrder
                        ? _terracotta.withValues(alpha: 0.55)
                        : _terracotta,
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      disabledBackgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      surfaceTintColor: Colors.transparent,
                      elevation: 0,
                      shape: const StadiumBorder(),
                    ),
                    onPressed: cart.isPlacingOrder ? null : _handlePlaceOrder,
                    child: cart.isPlacingOrder
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.5,
                            ),
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.22),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '${cart.totalItemsCount}',
                                  style: GoogleFonts.outfit(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              Text(
                                'Hacer Pedido',
                                style: GoogleFonts.outfit(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                ),
                              ),
                              Text(
                                '\$${cart.total.toStringAsFixed(2)}',
                                style: GoogleFonts.outfit(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInputField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required bool isDark,
    String? hint,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.grey.shade400 : const Color(0xFF737373),
          ),
        ),
        const SizedBox(height: 4),
        Container(
          decoration: BoxDecoration(
            color: isDark ? _darkCard : Colors.white,
            borderRadius: BorderRadius.circular(9999),
            border: Border.all(
              color: isDark ? const Color(0xFF262626) : RepartoColors.lightBorder,
            ),
          ),
          child: TextField(
            controller: controller,
            keyboardType: keyboardType,
            style: GoogleFonts.inter(
              fontSize: 13.5,
              color: isDark ? Colors.white : const Color(0xFF111111),
            ),
            decoration: InputDecoration(
              isDense: true,
              hintText: hint,
              hintStyle: GoogleFonts.inter(
                fontSize: 12.5,
                color: isDark ? Colors.grey.shade500 : const Color(0xFFA3A3A3),
              ),
              prefixIcon: Icon(icon, size: 18, color: _terracotta),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPaymentMethodOption({
    required String title,
    required IconData icon,
    required bool isSelected,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark ? RepartoColors.primaryOrange : RepartoColors.slateInk)
              : (isDark ? _darkCard : Colors.white),
          borderRadius: BorderRadius.circular(9999),
          border: Border.all(
            color: isSelected
                ? (isDark ? RepartoColors.primaryOrange : RepartoColors.slateInk)
                : (isDark ? const Color(0xFF262626) : RepartoColors.lightBorder),
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 18,
              color: isSelected
                  ? const Color(0xFFFF7438)
                  : (isDark ? Colors.white70 : const Color(0xFF737373)),
            ),
            const SizedBox(width: 6),
            Text(
              title,
              style: GoogleFonts.outfit(
                fontSize: 12.5,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isSelected
                    ? Colors.white
                    : (isDark ? Colors.white : const Color(0xFF111111)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
