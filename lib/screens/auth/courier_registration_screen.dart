import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/reparto_button.dart';
import '../../core/widgets/reparto_logo.dart';
import '../../core/widgets/auth_error_dialog.dart';
import '../../models/broker_model.dart';
import 'login_screen.dart';

class CourierRegistrationScreen extends StatefulWidget {
  const CourierRegistrationScreen({super.key});

  @override
  State<CourierRegistrationScreen> createState() => _CourierRegistrationScreenState();
}

class _CourierRegistrationScreenState extends State<CourierRegistrationScreen> {
  final _formKey = GlobalKey<FormState>();

  // Controladores de texto
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _isLoading = false;
  bool _isLoadingBrokers = true;
  String _errorMessage = '';

  // Lista de Brokers y Broker seleccionado (Almacena el ID del broker)
  List<BrokerModel> _brokers = [];
  String? _selectedBrokerId;

  // Listas de fotos seleccionadas
  final List<XFile> _driverPhotos = [];
  final List<XFile> _vehiclePhotos = [];
  final List<XFile> _inePhotos = [];

  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _fetchBrokers();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  /// Carga la lista de brokers disponibles desde la tabla 'brokers' de Supabase
  Future<void> _fetchBrokers() async {
    setState(() {
      _isLoadingBrokers = true;
      _errorMessage = '';
    });
    try {
      final supabase = Supabase.instance.client;
      final List<dynamic> data = await supabase
          .from('brokers')
          .select('id, name, email, phone')
          .order('name', ascending: true);

      final loaded = data.map((item) => BrokerModel.fromJson(Map<String, dynamic>.from(item))).toList();

      if (mounted) {
        setState(() {
          _brokers = loaded;
          if (_brokers.isNotEmpty) {
            _selectedBrokerId = _brokers.first.id;
          }
          _isLoadingBrokers = false;
        });
      }
    } catch (e) {
      debugPrint('Error cargando brokers: $e');
      if (mounted) {
        setState(() {
          _isLoadingBrokers = false;
          // Fallback con broker conocido si hay problema de conexión
          if (_brokers.isEmpty) {
            _brokers = [
              const BrokerModel(
                id: '38d3334c-cc4b-44e4-af16-8b5b1b4f3c74',
                name: 'Miguel Broker',
                email: 'mike.vaz@hotmail.es',
                phone: '5519553555',
              ),
              const BrokerModel(
                id: '54ecd429-2942-469a-a5ae-c51789fc5e36',
                name: 'Vidal Cavazos',
                email: 'vidalcavazosbroker@gmail.com',
                phone: '5599999999',
              ),
            ];
            _selectedBrokerId = _brokers.first.id;
          }
        });
      }
    }
  }

  /// Abre selector de imágenes (cámara o galería)
  Future<void> _pickImage(List<XFile> targetList, {bool multi = false}) async {
    try {
      showModalBottomSheet(
        context: context,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (ctx) => SafeArea(
          child: Wrap(
            children: [
              ListTile(
                leading: const Icon(Icons.photo_library_outlined, color: RepartoColors.primaryOrange),
                title: Text('Elegir de la Galería', style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
                onTap: () async {
                  Navigator.pop(ctx);
                  if (multi) {
                    final files = await _picker.pickMultiImage(imageQuality: 70, maxWidth: 800, maxHeight: 800);
                    if (files.isNotEmpty) {
                      setState(() => targetList.addAll(files));
                    }
                  } else {
                    final file = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 70, maxWidth: 800, maxHeight: 800);
                    if (file != null) {
                      setState(() => targetList.add(file));
                    }
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined, color: RepartoColors.primaryOrange),
                title: Text('Tomar Foto con la Cámara', style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
                onTap: () async {
                  Navigator.pop(ctx);
                  final file = await _picker.pickImage(source: ImageSource.camera, imageQuality: 70, maxWidth: 800, maxHeight: 800);
                  if (file != null) {
                    setState(() => targetList.add(file));
                  }
                },
              ),
            ],
          ),
        ),
      );
    } catch (e) {
      debugPrint('Error al seleccionar imagen: $e');
    }
  }

  /// Convierte lista de XFiles a URLs base64 para guardarlas en la base de datos
  Future<List<String>> _encodePhotos(List<XFile> files) async {
    final List<String> encoded = [];
    for (final f in files) {
      try {
        final bytes = await f.readAsBytes();
        final base64Str = base64Encode(bytes);
        encoded.add('data:image/jpeg;base64,$base64Str');
      } catch (e) {
        debugPrint('Error codificando imagen: $e');
      }
    }
    return encoded;
  }

  /// Envía el formulario completo a Supabase Auth y a la tabla 'repartidores'
  Future<void> _submitRegistration() async {
    if (!_formKey.currentState!.validate()) return;

    if (_selectedBrokerId == null || _selectedBrokerId!.isEmpty) {
      setState(() => _errorMessage = 'Por favor selecciona un broker afiliado.');
      return;
    }

    if (_passwordController.text != _confirmPasswordController.text) {
      setState(() => _errorMessage = 'Las contraseñas no coinciden.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      final supabase = Supabase.instance.client;
      final email = _emailController.text.trim().toLowerCase();
      final password = _passwordController.text;
      final name = _nameController.text.trim();
      final phone = _phoneController.text.trim();

      // 1. Registro en Supabase Auth
      final authRes = await supabase.auth.signUp(
        email: email,
        password: password,
      );

      final userId = authRes.user?.id;
      if (userId == null) {
        throw Exception('No fue posible crear la cuenta de usuario en el servidor.');
      }

      // 2. Codificación de fotos a Data URIs
      final driverPhotosBase64 = await _encodePhotos(_driverPhotos);
      final vehiclePhotosBase64 = await _encodePhotos(_vehiclePhotos);
      final inePhotosBase64 = await _encodePhotos(_inePhotos);

      // 3. Inserción directa en la tabla 'repartidores' con id_repartidor y broker_id
      await supabase.from('repartidores').upsert({
        'id_repartidor': userId,
        'broker_id': _selectedBrokerId,
        'name': name,
        'email': email,
        'phone': phone,
        'driver_photos': driverPhotosBase64,
        'vehicle_photos': vehiclePhotosBase64,
        'ine_photos': inePhotosBase64.isNotEmpty ? inePhotosBase64.first : null,
        'status': 'Pendiente',
        'reviews': [],
      });

      // 4. Inserción opcional en tabla profiles si existe
      try {
        await supabase.from('profiles').upsert({
          'id': userId,
          'email': email,
          'role': 'repartidor',
          'broker_id': _selectedBrokerId,
        });
      } catch (_) {}

      if (!mounted) return;

      // Obtener nombre del broker seleccionado para mostrarlo al usuario
      final selectedBroker = _brokers.firstWhere(
        (b) => b.id == _selectedBrokerId,
        orElse: () => BrokerModel(id: _selectedBrokerId!, name: 'Broker Asignado', email: '', phone: ''),
      );

      // Cerrar sesión activa para que ingrese limpiamente una vez confirmado
      await supabase.auth.signOut();

      if (!mounted) return;

      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.check_circle_outlined, color: Color(0xFF10B981), size: 28),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '¡Solicitud Enviada!',
                  style: GoogleFonts.outfit(fontWeight: FontWeight.w800, fontSize: 18),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Tu información y documentación han sido registradas con éxito con estatus Pendiente.',
                style: GoogleFonts.inter(fontSize: 14, height: 1.4, color: const Color(0xFF262626)),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFAFAFA),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE5E5E5)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Broker Afiliado:',
                      style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF737373), fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      selectedBroker.name,
                      style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.w700, color: const Color(0xFF111111)),
                    ),
                    Text(
                      'ID: ${selectedBroker.id}',
                      style: GoogleFonts.robotoMono(fontSize: 10, color: const Color(0xFFA3A3A3)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Tu broker revisará tu documentación y te activará para comenzar a recibir entregas.',
                style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF737373)),
              ),
            ],
          ),
          actions: [
            Container(
              decoration: BoxDecoration(
                color: RepartoColors.primaryOrange,
                borderRadius: BorderRadius.circular(9999),
              ),
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  surfaceTintColor: Colors.transparent,
                  elevation: 0,
                  foregroundColor: Colors.white,
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                ),
                onPressed: () {
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(builder: (_) => const LoginScreen()),
                    (route) => false,
                  );
                },
                child: Text(
                  'Ir a Iniciar Sesión',
                  style: GoogleFonts.inter(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) {
        final info = AuthErrorHelper.parse(e);
        setState(() => _errorMessage = info.message);
        AuthErrorHelper.showErrorPopup(context, e);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Registro de Repartidor',
          style: GoogleFonts.outfit(fontWeight: FontWeight.w800, fontSize: 18),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Header con logo y títulos
                    const Center(child: RepartoLogo(size: 44)),
                    const SizedBox(height: 10),
                    Text(
                      'Únete al equipo',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.outfit(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: isDark ? Colors.white : const Color(0xFF111111),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Completa tu registro y afíliate con tu broker',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        color: isDark ? Colors.grey.shade400 : const Color(0xFF737373),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Alerta de Error si ocurre
                    if (_errorMessage.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 20),
                        decoration: BoxDecoration(
                          color: Colors.red.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline, color: Colors.red, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _errorMessage,
                                style: GoogleFonts.inter(color: Colors.red, fontSize: 13),
                              ),
                            ),
                          ],
                        ),
                      ),

                    // ==========================================
                    // 1. DATOS PERSONALES
                    // ==========================================
                    _buildSectionHeader('INFORMACIÓN PERSONAL'),
                    const SizedBox(height: 12),

                    _buildFieldLabel('NOMBRE COMPLETO *'),
                    TextFormField(
                      controller: _nameController,
                      textCapitalization: TextCapitalization.words,
                      style: GoogleFonts.inter(fontSize: 15),
                      decoration: _inputDecoration(
                        hintText: 'Ej. Juan Pérez García',
                        prefixIcon: Icons.person_outline,
                        isDark: isDark,
                      ),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return 'El nombre es obligatorio';
                        if (v.trim().length < 3) return 'Ingresa un nombre válido';
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    _buildFieldLabel('CORREO ELECTRÓNICO *'),
                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      style: GoogleFonts.inter(fontSize: 15),
                      decoration: _inputDecoration(
                        hintText: 'tu.correo@ejemplo.com',
                        prefixIcon: Icons.mail_outline,
                        isDark: isDark,
                      ),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return 'El correo es obligatorio';
                        if (!v.contains('@') || !v.contains('.')) return 'Ingresa un correo electrónico válido';
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    _buildFieldLabel('TELÉFONO *'),
                    TextFormField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      style: GoogleFonts.inter(fontSize: 15),
                      decoration: _inputDecoration(
                        hintText: '55 1966 3666',
                        prefixIcon: Icons.phone_outlined,
                        isDark: isDark,
                      ),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return 'El teléfono es obligatorio';
                        if (v.trim().length < 8) return 'Ingresa un número telefónico válido';
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    _buildFieldLabel('CONTRASEÑA DE ACCESO *'),
                    TextFormField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      style: GoogleFonts.inter(fontSize: 15),
                      decoration: _inputDecoration(
                        hintText: 'Mínimo 6 caracteres',
                        prefixIcon: Icons.lock_outline,
                        isDark: isDark,
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                            color: Colors.grey.shade500,
                            size: 20,
                          ),
                          onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                        ),
                      ),
                      validator: (v) {
                        if (v == null || v.isEmpty) return 'Ingresa una contraseña';
                        if (v.length < 6) return 'Debe tener al menos 6 caracteres';
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    _buildFieldLabel('CONFIRMAR CONTRASEÑA *'),
                    TextFormField(
                      controller: _confirmPasswordController,
                      obscureText: _obscureConfirmPassword,
                      style: GoogleFonts.inter(fontSize: 15),
                      decoration: _inputDecoration(
                        hintText: 'Repite tu contraseña',
                        prefixIcon: Icons.lock_outline,
                        isDark: isDark,
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscureConfirmPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                            color: Colors.grey.shade500,
                            size: 20,
                          ),
                          onPressed: () => setState(() => _obscureConfirmPassword = !_obscureConfirmPassword),
                        ),
                      ),
                      validator: (v) {
                        if (v != _passwordController.text) return 'Las contraseñas no coinciden';
                        return null;
                      },
                    ),
                    const SizedBox(height: 24),

                    // ==========================================
                    // 2. BROKER ASIGNADO (BROKER_ID)
                    // ==========================================
                    _buildSectionHeader('AFILIACIÓN A BROKER'),
                    const SizedBox(height: 14),

                    _buildFieldLabel('BROKER ASIGNADO (BROKER_ID) *'),
                    _isLoadingBrokers
                        ? Container(
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                            decoration: BoxDecoration(
                              color: isDark ? RepartoColors.darkCard : Colors.white,
                              borderRadius: BorderRadius.circular(9999),
                              border: Border.all(color: RepartoColors.lightBorder),
                            ),
                            child: const Row(
                              children: [
                                SizedBox(
                                  width: 18,
                                  height: 23,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: RepartoColors.primaryOrange),
                                ),
                                SizedBox(width: 14),
                                Text('Cargando lista de brokers...'),
                              ],
                            ),
                          )
                        : Container(
                            decoration: BoxDecoration(
                              color: isDark ? RepartoColors.darkCard : Colors.white,
                              borderRadius: BorderRadius.circular(9999),
                              border: Border.all(color: isDark ? RepartoColors.darkBorder : RepartoColors.lightBorder),
                            ),
                            child: DropdownButtonFormField<String>(
                              initialValue: _selectedBrokerId,
                              isExpanded: true,
                              itemHeight: 68,
                              decoration: const InputDecoration(
                                prefixIcon: Icon(Icons.people_alt_outlined, color: RepartoColors.primaryOrange),
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                filled: false,
                                contentPadding: EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                              ),
                              selectedItemBuilder: (context) => _brokers.map((broker) {
                                return Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    broker.name,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.outfit(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                      color: isDark ? Colors.white : const Color(0xFF111111),
                                    ),
                                  ),
                                );
                              }).toList(),
                              items: _brokers.map((broker) {
                                return DropdownMenuItem<String>(
                                  value: broker.id,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        broker.name,
                                        style: GoogleFonts.outfit(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14,
                                          color: isDark ? Colors.white : const Color(0xFF111111),
                                        ),
                                      ),
                                      Text(
                                        'ID: ${broker.id.substring(0, broker.id.length > 18 ? 18 : broker.id.length)}...',
                                        style: GoogleFonts.robotoMono(fontSize: 10, color: Colors.grey),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                              onChanged: (val) {
                                setState(() {
                                  _selectedBrokerId = val;
                                });
                              },
                              validator: (v) => v == null ? 'Selecciona un broker' : null,
                            ),
                          ),
                    const SizedBox(height: 24),

                    // ==========================================
                    // 3. FOTOS Y DOCUMENTACIÓN
                    // ==========================================
                    _buildSectionHeader('FOTOS Y DOCUMENTACIÓN'),
                    const SizedBox(height: 12),

                    // 1. Fotos del Repartidor / Identificación (driver_photos)
                    _buildFieldLabel('FOTOS DEL REPARTIDOR / IDENTIFICACIÓN (DRIVER_PHOTOS)'),
                    _buildPhotoPickerCard(
                      label: 'Fotos de Perfil / Rostro',
                      photos: _driverPhotos,
                      onTap: () => _pickImage(_driverPhotos),
                      isDark: isDark,
                    ),
                    const SizedBox(height: 16),

                    // 2. Fotos de Identificación INE (ine_photos)
                    _buildFieldLabel('FOTOS DE IDENTIFICACIÓN INE (INE_PHOTOS)'),
                    _buildPhotoPickerCard(
                      label: 'Foto de INE (Frente / Reverso)',
                      photos: _inePhotos,
                      onTap: () => _pickImage(_inePhotos),
                      isDark: isDark,
                    ),
                    const SizedBox(height: 16),

                    // 3. Fotos del Vehículo / Placas (vehicle_photos)
                    _buildFieldLabel('FOTOS DEL VEHÍCULO / PLACAS (VEHICLE_PHOTOS)'),
                    _buildPhotoPickerCard(
                      label: 'Fotos del Vehículo y Placas',
                      photos: _vehiclePhotos,
                      onTap: () => _pickImage(_vehiclePhotos, multi: true),
                      isDark: isDark,
                    ),
                    const SizedBox(height: 32),

                    // ==========================================
                    // BOTÓN DE ENVÍO
                    // ==========================================
                    RepartoButton(
                      label: 'Enviar Solicitud de Registro',
                      onPressed: _isLoading ? null : _submitRegistration,
                      isLoading: _isLoading,
                      width: double.infinity,
                    ),
                    const SizedBox(height: 20),

                    // Enlace a Login
                    Center(
                      child: TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: RichText(
                          text: TextSpan(
                            text: '¿Ya tienes una cuenta? ',
                            style: GoogleFonts.inter(
                              color: isDark ? Colors.grey.shade400 : const Color(0xFF737373),
                              fontSize: 14,
                            ),
                            children: const [
                              TextSpan(
                                text: 'Inicia Sesión',
                                style: TextStyle(
                                  color: RepartoColors.primaryOrange,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // =========================================================================
  // WIDGETS AUXILIARES DE DISEÑO
  // =========================================================================

  Widget _buildSectionHeader(String title) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 16,
          decoration: BoxDecoration(
            color: RepartoColors.primaryOrange,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          title,
          style: GoogleFonts.outfit(
            fontWeight: FontWeight.w800,
            fontSize: 12,
            letterSpacing: 0.8,
            color: RepartoColors.primaryOrange,
          ),
        ),
      ],
    );
  }

  Widget _buildFieldLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        label,
        style: GoogleFonts.inter(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
          color: const Color(0xFF737373),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String hintText,
    required IconData prefixIcon,
    required bool isDark,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: GoogleFonts.inter(
        color: isDark ? Colors.grey.shade600 : Colors.grey.shade400,
        fontSize: 14,
      ),
      prefixIcon: Icon(prefixIcon, color: RepartoColors.primaryOrange, size: 20),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: isDark ? RepartoColors.darkCard : Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(9999),
        borderSide: BorderSide(color: isDark ? RepartoColors.darkBorder : RepartoColors.lightBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(9999),
        borderSide: BorderSide(color: isDark ? RepartoColors.darkBorder : RepartoColors.lightBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(9999),
        borderSide: const BorderSide(color: RepartoColors.primaryOrange, width: 1.8),
      ),
    );
  }

  Widget _buildPhotoPickerCard({
    required String label,
    required List<XFile> photos,
    required VoidCallback onTap,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? RepartoColors.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: isDark ? RepartoColors.darkBorder : RepartoColors.lightBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                decoration: BoxDecoration(
                  color: RepartoColors.lightBg,
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: OutlinedButton.icon(
                  onPressed: onTap,
                  icon: const Icon(Icons.file_upload_outlined, size: 16, color: RepartoColors.primaryOrange),
                  label: Text(
                    'Seleccionar archivos',
                    style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFF111111)),
                  ),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    surfaceTintColor: Colors.transparent,
                    side: const BorderSide(color: RepartoColors.lightBorder),
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  photos.isEmpty
                      ? 'Ningún archivo seleccionado'
                      : '${photos.length} archivo${photos.length == 1 ? '' : 's'} seleccionado${photos.length == 1 ? '' : 's'}',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: photos.isEmpty ? const Color(0xFFA3A3A3) : RepartoColors.primaryOrange,
                    fontWeight: photos.isEmpty ? FontWeight.normal : FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (photos.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: photos.asMap().entries.map((entry) {
                final index = entry.key;
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFD4D4D4)),
                        color: Colors.grey.shade200,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Center(
                          child: Icon(Icons.image_outlined, size: 28, color: Colors.grey.shade600),
                        ),
                      ),
                    ),
                    Positioned(
                      top: -6,
                      right: -6,
                      child: GestureDetector(
                        onTap: () {
                          setState(() {
                            photos.removeAt(index);
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: const BoxDecoration(
                            color: Colors.red,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.close_outlined, size: 12, color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }
}
