import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// Renderizador inteligente de imágenes de documentación para Reparto/Pídelo Seguro.
/// Soporta Data URIs en Base64, URLs remotas (HTTP/HTTPS) y archivos locales.
class RepartoPhotoThumbnail extends StatelessWidget {
  final String photoUri;
  final double width;
  final double height;
  final double borderRadius;
  final VoidCallback? onDelete;
  final VoidCallback? onTap;

  const RepartoPhotoThumbnail({
    super.key,
    required this.photoUri,
    this.width = 68,
    this.height = 68,
    this.borderRadius = 12,
    this.onDelete,
    this.onTap,
  });

  Widget _buildImage() {
    if (photoUri.startsWith('data:image/')) {
      try {
        final commaIdx = photoUri.indexOf(',');
        final base64Part = commaIdx != -1 ? photoUri.substring(commaIdx + 1) : photoUri;
        final bytes = base64Decode(base64Part);
        return Image.memory(
          bytes,
          width: width,
          height: height,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => _buildFallback(),
        );
      } catch (_) {
        return _buildFallback();
      }
    }

    if (photoUri.startsWith('http://') || photoUri.startsWith('https://')) {
      return Image.network(
        photoUri,
        width: width,
        height: height,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => _buildFallback(),
      );
    }

    // Archivo local
    try {
      final file = File(photoUri);
      if (file.existsSync()) {
        return Image.file(
          file,
          width: width,
          height: height,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => _buildFallback(),
        );
      }
    } catch (_) {}

    return _buildFallback();
  }

  Widget _buildFallback() {
    return Container(
      width: width,
      height: height,
      color: const Color(0xFFF5F5F5),
      child: const Center(
        child: Icon(Icons.image_not_supported_outlined, color: Color(0xFFA3A3A3), size: 24),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        GestureDetector(
          onTap: onTap,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(borderRadius),
            child: Container(
              width: width,
              height: height,
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFFD4D4D4), width: 1.2),
                borderRadius: BorderRadius.circular(borderRadius),
              ),
              child: _buildImage(),
            ),
          ),
        ),
        if (onDelete != null)
          Positioned(
            top: -6,
            right: -6,
            child: GestureDetector(
              onTap: onDelete,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(
                  color: RepartoColors.primaryRed,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.close_outlined, size: 13, color: Colors.white),
              ),
            ),
          ),
      ],
    );
  }
}

