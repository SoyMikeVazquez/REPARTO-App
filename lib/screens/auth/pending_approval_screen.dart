import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/reparto_button.dart';
import '../../core/widgets/reparto_card.dart';
import '../../core/widgets/reparto_photo_thumbnail.dart';
import '../../providers/auth_provider.dart';

class PendingApprovalScreen extends StatefulWidget {
  const PendingApprovalScreen({super.key});

  @override
  State<PendingApprovalScreen> createState() => _PendingApprovalScreenState();
}

class _PendingApprovalScreenState extends State<PendingApprovalScreen> {
  bool _isUploading = false;

  Future<void> _pickAndUploadPhoto({
    required String docType,
    List<String>? currentList,
  }) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final picker = ImagePicker();

    try {
      final source = await showModalBottomSheet<ImageSource>(
        context: context,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (ctx) => SafeArea(
          child: Wrap(
            children: [
              ListTile(
                leading: const Icon(Icons.photo_library_outlined, color: RepartoColors.primaryOrange),
                title: Text('Seleccionar de Galería / Archivos', style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined, color: RepartoColors.primaryOrange),
                title: Text('Tomar Foto con Cámara', style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
            ],
          ),
        ),
      );

      if (source == null) return;

      setState(() => _isUploading = true);

      final pickedFile = await picker.pickImage(
        source: source,
        imageQuality: 70,
        maxWidth: 800,
        maxHeight: 800,
      );

      if (pickedFile == null) {
        setState(() => _isUploading = false);
        return;
      }

      final bytes = await pickedFile.readAsBytes();
      final base64Str = 'data:image/jpeg;base64,${base64Encode(bytes)}';

      bool success = false;
      if (docType == 'ine') {
        success = await auth.updateCourierDocuments(inePhoto: base64Str);
      } else if (docType == 'driver') {
        final list = List<String>.from(currentList ?? [])..add(base64Str);
        success = await auth.updateCourierDocuments(driverPhotos: list);
      } else if (docType == 'vehicle') {
        final list = List<String>.from(currentList ?? [])..add(base64Str);
        success = await auth.updateCourierDocuments(vehiclePhotos: list);
      }

      if (!mounted) return;
      setState(() => _isUploading = false);

      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Documentación actualizada con éxito.'),
            backgroundColor: Color(0xFF10B981),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isUploading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al subir imagen: $e'),
            backgroundColor: RepartoColors.primaryRed,
          ),
        );
      }
    }
  }

  void _viewPhoto(String photoUri, String title) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: RepartoPhotoThumbnail(
                photoUri: photoUri,
                width: MediaQuery.of(context).size.width * 0.85,
                height: MediaQuery.of(context).size.height * 0.65,
              ),
            ),
            Positioned(
              top: 10,
              right: 10,
              child: CircleAvatar(
                backgroundColor: Colors.black54,
                child: IconButton(
                  icon: const Icon(Icons.close_outlined, color: Colors.white),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDocItem({
    required String title,
    required String subtitle,
    required bool isLoaded,
    required List<String> photos,
    required VoidCallback onAdd,
    required void Function(String) onDelete,
    required bool isDark,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF171717) : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: isDark ? const Color(0xFF262626) : RepartoColors.lightBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.outfit(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : const Color(0xFF111111),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(
                          isLoaded ? Icons.check_circle_outlined : Icons.info_outline,
                          size: 13,
                          color: isLoaded ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            subtitle,
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              color: isLoaded ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                decoration: BoxDecoration(
                  color: _isUploading
                      ? RepartoColors.primaryOrange.withValues(alpha: 0.45)
                      : RepartoColors.primaryOrange,
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    disabledBackgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    surfaceTintColor: Colors.transparent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: const StadiumBorder(),
                    elevation: 0,
                  ),
                  onPressed: _isUploading ? null : onAdd,
                  icon: const Icon(Icons.add_a_photo_outlined, size: 14),
                  label: Text(
                    isLoaded ? 'Actualizar' : 'Subir',
                    style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
          if (photos.isNotEmpty) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 68,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: photos.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (_, idx) {
                  final p = photos[idx];
                  return RepartoPhotoThumbnail(
                    photoUri: p,
                    width: 68,
                    height: 68,
                    onDelete: () => onDelete(p),
                    onTap: () => _viewPhoto(p, title),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final auth = Provider.of<AuthProvider>(context);
    final courier = auth.courier;

    final hasIne = courier.inePhoto != null && courier.inePhoto!.isNotEmpty;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 12),
              const Center(
                child: AuraIconCircle(
                  icon: Icons.hourglass_empty_outlined,
                  size: 86,
                  iconSize: 44,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Solicitud en Revisión',
                textAlign: TextAlign.center,
                style: GoogleFonts.outfit(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : const Color(0xFF111111),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Tu cuenta está en proceso de validación por tu broker asignado. Puedes verificar o subir tus documentos pendientes a continuación.',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: isDark ? RepartoColors.darkTextSecondary : const Color(0xFF737373),
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 24),

              // Sección: Documentos requeridos
              Text(
                'DOCUMENTOS Y FOTOGRAFÍAS',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: RepartoColors.primaryOrange,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 10),

              // 1. INE
              _buildDocItem(
                title: 'Identificación Oficial (INE / IFE)',
                subtitle: hasIne ? 'Documento cargado' : 'Pendiente de subir',
                isLoaded: hasIne,
                photos: hasIne ? [courier.inePhoto!] : [],
                onAdd: () => _pickAndUploadPhoto(docType: 'ine'),
                onDelete: (_) => auth.updateCourierDocuments(inePhoto: ''),
                isDark: isDark,
              ),

              // 2. Foto Repartidor
              _buildDocItem(
                title: 'Fotos del Repartidor / Rostro',
                subtitle: courier.driverPhotos.isNotEmpty
                    ? '${courier.driverPhotos.length} foto(s) cargada(s)'
                    : 'Pendiente de subir',
                isLoaded: courier.driverPhotos.isNotEmpty,
                photos: courier.driverPhotos,
                onAdd: () => _pickAndUploadPhoto(docType: 'driver', currentList: courier.driverPhotos),
                onDelete: (photo) {
                  final list = List<String>.from(courier.driverPhotos)..remove(photo);
                  auth.updateCourierDocuments(driverPhotos: list);
                },
                isDark: isDark,
              ),

              // 3. Foto Vehículo
              _buildDocItem(
                title: 'Fotos del Vehículo y Placas',
                subtitle: courier.vehiclePhotos.isNotEmpty
                    ? '${courier.vehiclePhotos.length} foto(s) cargada(s)'
                    : 'Pendiente de subir',
                isLoaded: courier.vehiclePhotos.isNotEmpty,
                photos: courier.vehiclePhotos,
                onAdd: () => _pickAndUploadPhoto(docType: 'vehicle', currentList: courier.vehiclePhotos),
                onDelete: (photo) {
                  final list = List<String>.from(courier.vehiclePhotos)..remove(photo);
                  auth.updateCourierDocuments(vehiclePhotos: list);
                },
                isDark: isDark,
              ),

              const SizedBox(height: 20),
              RepartoButton(
                label: 'Cerrar Sesión',
                type: RepartoButtonType.secondary,
                onPressed: () => auth.logout(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
