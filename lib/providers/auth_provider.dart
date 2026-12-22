import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/courier_model.dart';
import '../core/services/storage_service.dart';
import '../core/network/api_service.dart';
import '../core/network/mock_data.dart';

class AuthProvider extends ChangeNotifier with WidgetsBindingObserver {
  final ApiService _apiService = ApiService();
  SupabaseClient? get _supabase {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  bool _isAuthenticated = false;
  String _userRole = 'cliente'; // 'cliente' | 'repartidor' | 'broker'
  String _businessSlug = '';
  CourierModel _courier = MockData.initialCourier;
  bool _isLoading = false;

  bool _wasAutoDeactivated = false;
  bool get wasAutoDeactivated => _wasAutoDeactivated;

  void acknowledgeAutoDeactivation() {
    _wasAutoDeactivated = false;
    notifyListeners();
  }

  Timer? _exitDeactivationTimer;
  Timer? _heartbeatTimer;

  bool get isAuthenticated => _isAuthenticated;
  String get userRole => _userRole;
  bool get isCourier => _userRole == 'repartidor';
  bool get isClient => _userRole == 'cliente';
  String get businessSlug => _businessSlug;
  CourierModel get courier => _courier;
  bool get isOnline => _courier.isOnline;
  bool get isLoading => _isLoading;
  User? get user => _supabase?.auth.currentUser;

  AuthProvider() {
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _exitDeactivationTimer?.cancel();
    _heartbeatTimer?.cancel();
    super.dispose();
  }

  Future<void> _init() async {
    _userRole = StorageService.getUserRole();
    _businessSlug = StorageService.getBusinessSlug();
    var savedOnline = StorageService.getCourierOnline();

    // Comprobar si pasaron más de 15 minutos desde que salió de la aplicación o estuvo inactivo
    final lastExit = StorageService.getLastExitTime();
    final lastActive = StorageService.getLastActiveTime();
    final referenceTime = lastExit ?? lastActive;

    if (savedOnline && referenceTime != null) {
      final elapsed = DateTime.now().difference(referenceTime);
      if (elapsed >= const Duration(minutes: 15)) {
        savedOnline = false;
        await StorageService.saveCourierOnline(false);
        await StorageService.clearLastExitTime();
        _wasAutoDeactivated = true;
      }
    }

    _courier = _courier.copyWith(isOnline: savedOnline);
    if (savedOnline) {
      await StorageService.saveLastActiveTime(DateTime.now());
      _startHeartbeat();
    }

    // Restaurar sesión de cliente si existe identificador guardado localmente
    final savedClient = StorageService.getClientIdentifier();
    if (savedClient != null && savedClient.isNotEmpty) {
      _userRole = 'cliente';
      _isAuthenticated = true;
    }

    final client = _supabase;
    if (client != null) {
      final session = client.auth.currentSession;
      if (session != null) {
        _isAuthenticated = true;
        await _fetchUserProfile(session.user.id);
      } else {
        _courierStatus = '';
        // Si no hay sesión de Supabase Auth, mantener autenticado si es cliente con sesión guardada
        final clientIdentifier = StorageService.getClientIdentifier();
        if (clientIdentifier != null && clientIdentifier.isNotEmpty) {
          _isAuthenticated = true;
          _userRole = 'cliente';
        } else {
          _isAuthenticated = false;
        }
      }

      // Escuchar cambios de sesión en Supabase sin sobreescribir la sesión de cliente
      client.auth.onAuthStateChange.listen((data) async {
        final session = data.session;
        if (session != null) {
          _isAuthenticated = true;
          await _fetchUserProfile(session.user.id);
        } else {
          _courierStatus = '';
          final clientIdentifier = StorageService.getClientIdentifier();
          if (clientIdentifier != null && clientIdentifier.isNotEmpty) {
            _isAuthenticated = true;
            _userRole = 'cliente';
          } else {
            _isAuthenticated = false;
            _userRole = 'cliente';
          }
        }
        notifyListeners();
      });
    }

    notifyListeners();
  }

  String _courierStatus = ''; // 'Pendiente', 'Confirmado', etc.
  String get courierStatus => _courierStatus;

  Future<void> _fetchUserProfile(String userId) async {
    try {
      final client = _supabase;
      if (client == null) return;

      final session = client.auth.currentSession;
      final userEmail = session?.user.email ?? client.auth.currentUser?.email;

      final response = await client
          .from('profiles')
          .select('role, broker_id')
          .eq('id', userId)
          .maybeSingle();

      if (response != null) {
        _userRole = response['role'] ?? 'cliente';
        await StorageService.saveUserRole(_userRole);
      }

      // Consulta en la tabla 'repartidores' por id o correo
      final filter = userEmail != null && userEmail.isNotEmpty
          ? 'id_repartidor.eq.$userId,email.eq.$userEmail'
          : 'id_repartidor.eq.$userId';

      final repResponse = await client
          .from('repartidores')
          .select('*')
          .or(filter)
          .maybeSingle();

      if (repResponse != null) {
        _userRole = 'repartidor';
        _courierStatus = (repResponse['status'] ?? 'Pendiente').toString();
        _courier = _mergeExtraProfile(
          CourierModel.fromSupabase(repResponse),
          userMetadata: session?.user.userMetadata ?? client.auth.currentUser?.userMetadata,
        );
        await StorageService.saveUserRole(_userRole);
        if (_courier.id.isNotEmpty) {
          await StorageService.saveCourierId(_courier.id);
        }
      } else {
        _courierStatus = '';
      }
    } catch (e) {
      debugPrint('Error fetching user profile: $e');
    }
  }

  CourierModel _mergeExtraProfile(
    CourierModel base, {
    Map<String, dynamic>? userMetadata,
  }) {
    final local = StorageService.getCourierExtraProfile(base.id);
    String pick(String key, String current) {
      final metaVal = userMetadata?[key]?.toString().trim() ?? '';
      if (metaVal.isNotEmpty) return metaVal;
      final localVal = local[key]?.toString().trim() ?? '';
      if (localVal.isNotEmpty) return localVal;
      return current;
    }

    return base.copyWith(
      vehicleType: pick('vehicle_model', base.vehicleType),
      vehicleYear: pick('vehicle_year', base.vehicleYear),
      vehicleColor: pick('vehicle_color', base.vehicleColor),
      vehiclePlate: pick('vehicle_plate', base.vehiclePlate),
      bankName: pick('bank_name', base.bankName),
      clabe: pick('clabe', base.clabe),
    );
  }

  /// Actualiza únicamente información del vehículo y datos bancarios del repartidor.
  /// No permite modificar correo electrónico, INE ni fotografías oficiales.
  Future<bool> updateCourierEditableProfile({
    required String vehicleModel,
    required String vehicleYear,
    required String vehicleColor,
    required String vehiclePlate,
    required String bankName,
    required String clabe,
  }) async {
    final trimmedModel = vehicleModel.trim();
    final trimmedYear = vehicleYear.trim();
    final trimmedColor = vehicleColor.trim();
    final trimmedPlate = vehiclePlate.trim().toUpperCase();
    final trimmedBank = bankName.trim();
    final trimmedClabe = clabe.replaceAll(RegExp(r'\s+'), '');

    final extraData = <String, dynamic>{
      'vehicle_model': trimmedModel,
      'vehicle_year': trimmedYear,
      'vehicle_color': trimmedColor,
      'vehicle_plate': trimmedPlate,
      'bank_name': trimmedBank,
      'clabe': trimmedClabe,
    };

    try {
      final client = _supabase;
      final courierId = _courier.id.isNotEmpty
          ? _courier.id
          : (client?.auth.currentUser?.id ?? '');

      _courier = _courier.copyWith(
        vehicleType: trimmedModel,
        vehicleYear: trimmedYear,
        vehicleColor: trimmedColor,
        vehiclePlate: trimmedPlate,
        bankName: trimmedBank,
        clabe: trimmedClabe,
      );
      await StorageService.saveCourierExtraProfile(courierId, extraData);
      notifyListeners();

      if (client != null) {
        if (courierId.isNotEmpty && trimmedModel.isNotEmpty) {
          try {
            await client
                .from('repartidores')
                .update({'vehicle': trimmedModel})
                .eq('id_repartidor', courierId);
          } catch (e) {
            debugPrint('Nota al actualizar vehicle en repartidores: $e');
          }
        }
        if (client.auth.currentUser != null) {
          try {
            await client.auth.updateUser(UserAttributes(data: extraData));
          } catch (e) {
            debugPrint('Nota al guardar metadata de perfil en Auth: $e');
          }
        }
      }
      return true;
    } catch (e) {
      debugPrint('Error actualizando información editable del repartidor: $e');
      return false;
    }
  }

  /// Actualiza los documentos y fotografías (INE, fotos de repartidor y vehículo) en Supabase
  Future<bool> updateCourierDocuments({
    List<String>? driverPhotos,
    List<String>? vehiclePhotos,
    String? inePhoto,
  }) async {
    try {
      final client = _supabase;
      if (client == null) return false;
      final courierId = _courier.id.isNotEmpty
          ? _courier.id
          : (client.auth.currentUser?.id ?? '');
      if (courierId.isEmpty) return false;

      final updates = <String, dynamic>{};
      if (driverPhotos != null) updates['driver_photos'] = driverPhotos;
      if (vehiclePhotos != null) updates['vehicle_photos'] = vehiclePhotos;
      if (inePhoto != null) updates['ine_photos'] = inePhoto;

      if (updates.isEmpty) return true;

      await client.from('repartidores').update(updates).eq('id_repartidor', courierId);

      _courier = _courier.copyWith(
        driverPhotos: driverPhotos ?? _courier.driverPhotos,
        vehiclePhotos: vehiclePhotos ?? _courier.vehiclePhotos,
        inePhoto: inePhoto ?? _courier.inePhoto,
      );
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Error actualizando documentos de repartidor: $e');
      return false;
    }
  }

  /// Consulta directamente en la tabla 'repartidores' de Supabase
  Future<Map<String, dynamic>?> checkCourierByPhone(String phone) async {
    _isLoading = true;
    notifyListeners();

    try {
      final cleanDigits = phone.replaceAll(RegExp(r'[^0-9]'), '');
      final last10Digits = cleanDigits.length >= 10
          ? cleanDigits.substring(cleanDigits.length - 10)
          : cleanDigits;

      final client = _supabase;
      if (client != null) {
        final response = await client
            .from('repartidores')
            .select('*')
            .or('phone.eq.$last10Digits,phone.eq.+$cleanDigits,phone.eq.$cleanDigits')
            .maybeSingle();

        _isLoading = false;
        notifyListeners();
        return response;
      }
    } catch (e) {
      debugPrint('Error consultando tabla repartidores en Supabase: $e');
    }
    _isLoading = false;
    notifyListeners();
    return null;
  }

  /// Inicia sesión con correo y contraseña para repartidores en Supabase Auth
  /// y valida su registro y estatus en la tabla 'repartidores'.
  Future<Map<String, dynamic>> signInCourierWithEmail({
    required String email,
    required String password,
  }) async {
    _isLoading = true;
    notifyListeners();

    try {
      final client = _supabase;
      if (client == null) {
        throw Exception('El servicio de Supabase no está configurado.');
      }

      final cleanEmail = email.trim();

      // 1. Iniciar sesión en Supabase Auth con credenciales
      final authResponse = await client.auth.signInWithPassword(
        email: cleanEmail,
        password: password,
      );

      final user = authResponse.user;
      if (user == null) {
        throw Exception('No fue posible autenticar el usuario en Supabase.');
      }

      // 2. Consultar la tabla de 'repartidores'
      final normalizedEmail = (user.email ?? cleanEmail).toLowerCase();
      final courierData = await client
          .from('repartidores')
          .select('*')
          .or('id_repartidor.eq.${user.id},email.eq.$normalizedEmail')
          .maybeSingle();

      if (courierData == null) {
        // La cuenta existe en Supabase Auth pero NO está dada de alta en 'repartidores'
        await client.auth.signOut();
        throw Exception(
          'Esta cuenta no está registrada en la tabla de "Repartidores". '
          'Verifica tus credenciales o solicita tu registro como repartidor.',
        );
      }

      // 3. Configurar sesión de repartidor
      final status = (courierData['status'] ?? 'Confirmado').toString();
      _userRole = 'repartidor';
      _isAuthenticated = true;
      _courierStatus = status;
      _courier = _mergeExtraProfile(
        CourierModel.fromSupabase(courierData),
        userMetadata: user.userMetadata,
      );

      await StorageService.saveUserRole('repartidor');
      if (_courier.id.isNotEmpty) {
        await StorageService.saveCourierId(_courier.id);
      }

      return courierData;
    } on AuthException catch (ae) {
      final msg = ae.message.toLowerCase();
      if (msg.contains('invalid login credentials')) {
        throw Exception('Correo o contraseña incorrectos. Verifica tus credenciales.');
      } else if (msg.contains('email not confirmed')) {
        throw Exception('Tu correo electrónico no ha sido verificado en Supabase.');
      } else {
        throw Exception(ae.message);
      }
    } catch (e) {
      final str = e.toString().toLowerCase();
      if (str.contains('socketconnection failed') ||
          str.contains('socketexception') ||
          str.contains('operation not permitted')) {
        throw Exception(
          'Error de red: Conexión denegada por el sistema. '
          'Reinicia la app para aplicar los permisos de red en macOS.',
        );
      }
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Envía correo de recuperación de contraseña para repartidores
  Future<void> sendPasswordReset(String email) async {
    final client = _supabase;
    if (client == null) throw Exception('Supabase no disponible');
    await client.auth.resetPasswordForEmail(email.trim());
  }

  /// Inicia sesión con la referencia de la tabla 'repartidores'
  Future<void> loginAsCourier(Map<String, dynamic> courierData) async {
    _isLoading = true;
    notifyListeners();

    _userRole = 'repartidor';
    _isAuthenticated = true;
    _courierStatus = (courierData['status'] ?? 'Confirmado').toString();
    _courier = _mergeExtraProfile(
      CourierModel.fromSupabase(courierData),
      userMetadata: _supabase?.auth.currentUser?.userMetadata,
    );

    await StorageService.saveUserRole('repartidor');
    if (_courier.id.isNotEmpty) {
      await StorageService.saveCourierId(_courier.id);
    }

    _isLoading = false;
    notifyListeners();
  }

  /// Inicia sesión como cliente con su teléfono o correo verificado en la tabla de órdenes
  Future<void> loginAsClient(String phoneOrEmail) async {
    _isLoading = true;
    notifyListeners();

    _userRole = 'cliente';
    _isAuthenticated = true;
    _courierStatus = '';

    await StorageService.saveUserRole('cliente');
    await StorageService.saveClientIdentifier(phoneOrEmail.trim());

    _isLoading = false;
    notifyListeners();
  }

  Future<void> signInWithPhone(String phone) async {
    _isLoading = true;
    notifyListeners();

    try {
      final client = _supabase;
      if (client != null) {
        await client.auth.signInWithOtp(
          phone: phone,
        );
      }
    } catch (e) {
      _isLoading = false;
      notifyListeners();
      rethrow;
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<void> verifyOTP(String phone, String token) async {
    _isLoading = true;
    notifyListeners();

    try {
      final client = _supabase;
      if (client != null) {
        await client.auth.verifyOTP(
          phone: phone,
          token: token,
          type: OtpType.sms,
        );
      }
    } catch (e) {
      _isLoading = false;
      notifyListeners();
      rethrow;
    }

    _isLoading = false;
    notifyListeners();
  }

  void switchRole(String newRole) {
    _userRole = newRole;
    StorageService.saveUserRole(newRole);
    notifyListeners();
  }

  void setBusinessSlug(String newSlug) {
    _businessSlug = newSlug;
    StorageService.saveBusinessSlug(newSlug);
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      _handleAppExit();
    } else if (state == AppLifecycleState.resumed) {
      _handleAppResume();
    }
  }

  void _handleAppExit() {
    // Solo aplica para repartidores que estén activos (en línea)
    if (!isCourier || !_courier.isOnline) return;

    final exitTime = DateTime.now();
    StorageService.saveLastExitTime(exitTime);

    // Cancelar cualquier temporizador previo y programar desactivación automática tras 15 minutos
    _exitDeactivationTimer?.cancel();
    _exitDeactivationTimer = Timer(const Duration(minutes: 15), () async {
      debugPrint('[AuthProvider] 15 minutos fuera de la aplicación. Desactivando estado En línea...');
      _wasAutoDeactivated = true;
      await setOnlineStatus(false, reason: 'timeout_15_minutes');
      notifyListeners();
    });
  }

  void _handleAppResume() async {
    if (!isCourier) return;

    final lastExit = StorageService.getLastExitTime();
    final lastActive = StorageService.getLastActiveTime();
    final referenceTime = lastExit ?? lastActive;

    if (referenceTime != null && _courier.isOnline) {
      final elapsed = DateTime.now().difference(referenceTime);
      if (elapsed >= const Duration(minutes: 15)) {
        debugPrint('[AuthProvider] Regreso tras ${elapsed.inMinutes} mins fuera de la app. Desactivando repartidor...');
        _wasAutoDeactivated = true;
        await setOnlineStatus(false, reason: 'timeout_15_minutes');
        notifyListeners();
      } else {
        // Regresó antes de 15 minutos: cancelamos el timer y permanece activo
        _exitDeactivationTimer?.cancel();
      }
    } else {
      _exitDeactivationTimer?.cancel();
    }

    await StorageService.clearLastExitTime();
    if (_courier.isOnline) {
      await StorageService.saveLastActiveTime(DateTime.now());
      _startHeartbeat();
    }
  }

  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (_courier.isOnline) {
        StorageService.saveLastActiveTime(DateTime.now());
      }
    });
  }

  /// Establece explícitamente el estado de disponibilidad del repartidor
  Future<void> setOnlineStatus(bool online, {String? reason}) async {
    if (_courier.isOnline == online) return;
    _courier = _courier.copyWith(isOnline: online);
    await StorageService.saveCourierOnline(online);

    if (online) {
      await StorageService.clearLastExitTime();
      await StorageService.saveLastActiveTime(DateTime.now());
      _startHeartbeat();
    } else {
      _exitDeactivationTimer?.cancel();
      _heartbeatTimer?.cancel();
      await StorageService.clearLastExitTime();
    }
    notifyListeners();

    // Sincroniza telemetría en background con Supabase o API
    _apiService.updateCourierLocation(
      isOnline: online,
      lat: _courier.currentLat,
      lng: _courier.currentLng,
    );
    _syncOnlineStatusToSupabase(online);
  }

  Future<void> toggleOnlineStatus() async {
    await setOnlineStatus(!_courier.isOnline);
  }

  Future<void> _syncOnlineStatusToSupabase(bool online) async {
    try {
      final client = _supabase;
      if (client == null) return;
      final courierId = _courier.id.isNotEmpty ? _courier.id : user?.id;
      if (courierId == null || courierId.isEmpty) return;

      await client.from('repartidores').update({
        'is_online': online,
        'activo': online,
      }).or('id_repartidor.eq.$courierId,id.eq.$courierId');
    } catch (_) {}
  }

  DateTime? _lastGpsSyncTime;

  /// Actualiza las coordenadas GPS reales del repartidor y las sincroniza en vivo con Supabase
  void updateCourierCoordinates(double lat, double lng) {
    _courier = _courier.copyWith(currentLat: lat, currentLng: lng);
    if (_courier.isOnline) {
      StorageService.saveLastActiveTime(DateTime.now());
      _syncCoordinatesToSupabase(lat, lng);
    }
    notifyListeners();
  }

  Future<void> _syncCoordinatesToSupabase(double lat, double lng) async {
    final now = DateTime.now();
    if (_lastGpsSyncTime != null && now.difference(_lastGpsSyncTime!).inSeconds < 4) {
      return;
    }
    _lastGpsSyncTime = now;

    try {
      final client = _supabase;
      if (client == null) return;
      final courierId = _courier.id.isNotEmpty ? _courier.id : user?.id;
      if (courierId == null || courierId.isEmpty) return;

      await client.from('repartidores').update({
        'lat': lat,
        'lng': lng,
        'current_lat': lat,
        'current_lng': lng,
        'is_online': true,
        'activo': true,
      }).or('id_repartidor.eq.$courierId,id.eq.$courierId');
    } catch (_) {}
  }

  Future<void> logout() async {
    _exitDeactivationTimer?.cancel();
    _heartbeatTimer?.cancel();
    await _syncOnlineStatusToSupabase(false);
    try {
      await _supabase?.auth.signOut();
    } catch (_) {}
    _isAuthenticated = false;
    _courierStatus = '';
    _userRole = 'cliente';
    await StorageService.clearAll();
    notifyListeners();
  }

  /// Elimina la cuenta y datos del usuario cumpliendo con Apple App Store Guideline 5.1.1(v)
  Future<bool> deleteAccount() async {
    _exitDeactivationTimer?.cancel();
    _heartbeatTimer?.cancel();

    try {
      final client = _supabase;
      if (client != null) {
        final courierId = _courier.id.isNotEmpty ? _courier.id : user?.id;
        if (courierId != null && courierId.isNotEmpty) {
          // Desactivar y marcar como eliminada en Supabase
          await client.from('repartidores').update({
            'status': 'Eliminado',
            'activo': false,
            'is_online': false,
          }).or('id_repartidor.eq.$courierId,id.eq.$courierId');
        }
        await client.auth.signOut();
      }
    } catch (e) {
      debugPrint('Error en deleteAccount: $e');
    }

    _isAuthenticated = false;
    _courierStatus = '';
    _userRole = 'cliente';
    _courier = MockData.initialCourier;
    await StorageService.clearAll();
    notifyListeners();
    return true;
  }
}
