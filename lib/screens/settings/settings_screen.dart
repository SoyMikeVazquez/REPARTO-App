import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_colors.dart';
import '../../core/constants/app_constants.dart';
import '../../core/widgets/custom_app_bar.dart';
import '../../core/widgets/reparto_animations.dart';
import '../../core/widgets/reparto_card.dart';
import '../../core/widgets/reparto_button.dart';
import '../../providers/auth_provider.dart';
import '../auth/login_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _openWebPlatform() async {
    final uri = Uri.parse(AppConstants.repartoBaseUrl);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _showDeleteAccountDialog(BuildContext context, AuthProvider auth) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.warning_amber_outlined, color: Color(0xFFDC2626), size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '¿Eliminar tu cuenta?',
                style: GoogleFonts.outfit(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        content: Text(
          'Esta acción es definitiva e irreversible. Se borrarán tus datos de repartidor, se revocarán tus accesos y se cerrará tu sesión de acuerdo con las normativas de privacidad.',
          style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF525252)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Cancelar',
              style: GoogleFonts.inter(color: Colors.grey[700], fontWeight: FontWeight.w600),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFFDC2626),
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
              ),
              onPressed: () async {
                Navigator.pop(ctx);
                await auth.deleteAccount();
                if (context.mounted) {
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(builder: (_) => const LoginScreen()),
                    (route) => false,
                  );
                }
              },
              child: Text(
                'Eliminar Cuenta',
                style: GoogleFonts.inter(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final auth = Provider.of<AuthProvider>(context);
    final courier = auth.courier;

    return Scaffold(
      appBar: const CustomAppBar(
        title: 'Configuración & Cuenta',
        showLogo: false,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // User Profile Card
            RepartoCard(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  AnimatedProfileAvatar(
                    name: auth.courier.name,
                    photoUrl: auth.courier.profilePhotoUrl,
                    size: 56,
                    isOnline: auth.isOnline,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          auth.courier.name,
                          style: GoogleFonts.outfit(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Repartidor de Comidas Autorizado',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            color: RepartoColors.primaryRed,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          auth.courier.email,
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            color: isDark
                                ? RepartoColors.darkTextMuted
                                : RepartoColors.lightTextMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Food Delivery Courier Profile & Equipment
            Text(
              'Equipo y Vehículo de Reparto',
              style: GoogleFonts.outfit(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            RepartoCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    children: [
                      const AuraIconCircle(
                        icon: Icons.two_wheeler_outlined,
                        size: 42,
                        iconSize: 21,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Vehículo Registrado',
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                color: isDark
                                    ? RepartoColors.darkTextSecondary
                                    : RepartoColors.lightTextSecondary,
                              ),
                            ),
                            Text(
                              '${courier.vehicleType.toUpperCase()} • Honda Cargo 150',
                              style: GoogleFonts.outfit(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: RepartoColors.statusDeliveredBg,
                          borderRadius: BorderRadius.circular(9999),
                        ),
                        child: Text(
                          'Activo',
                          style: GoogleFonts.outfit(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: RepartoColors.statusDelivered,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Divider(),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      const AuraIconCircle(
                        icon: Icons.backpack_outlined,
                        size: 42,
                        iconSize: 21,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Mochila Térmica Reparto',
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                color: isDark
                                    ? RepartoColors.darkTextSecondary
                                    : RepartoColors.lightTextSecondary,
                              ),
                            ),
                            Text(
                              'Verificada para Alimentos Calientes',
                              style: GoogleFonts.outfit(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.check_circle_outlined,
                        color: RepartoColors.statusDelivered,
                        size: 20,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Business Slug & Connection
            Text(
              'Conexión a Reparto.mx',
              style: GoogleFonts.outfit(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            RepartoCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Negocio Vinculado',
                        style: GoogleFonts.inter(fontSize: 13),
                      ),
                      Text(
                        '${auth.businessSlug}.reparto.mx',
                        style: GoogleFonts.outfit(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: RepartoColors.primaryRed,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Estado del Servidor',
                        style: GoogleFonts.inter(fontSize: 13),
                      ),
                      Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: RepartoColors.statusDelivered,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'En línea (18ms)',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: RepartoColors.statusDelivered,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Web Platform Button
            RepartoButton(
              label: 'Abrir Reparto.mx en Navegador',
              icon: Icons.open_in_new_outlined,
              type: RepartoButtonType.secondary,
              onPressed: _openWebPlatform,
            ),
            const SizedBox(height: 12),

            // Logout
            RepartoButton(
              label: 'Cerrar Sesión',
              icon: Icons.logout_outlined,
              type: RepartoButtonType.outline,
              customColor: RepartoColors.statusCanceled,
              onPressed: () async {
                await auth.logout();
                if (context.mounted) {
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(builder: (_) => const LoginScreen()),
                    (route) => false,
                  );
                }
              },
            ),
            const SizedBox(height: 12),

            // Delete Account (Guideline 5.1.1(v))
            RepartoButton(
              label: 'Eliminar Cuenta',
              icon: Icons.delete_forever_outlined,
              type: RepartoButtonType.outline,
              customColor: const Color(0xFFDC2626),
              onPressed: () => _showDeleteAccountDialog(context, auth),
            ),
            const SizedBox(height: 24),

            Center(
              child: Text(
                '${AppConstants.appName} • v${AppConstants.appVersion}',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: isDark
                      ? RepartoColors.darkTextMuted
                      : RepartoColors.lightTextMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
