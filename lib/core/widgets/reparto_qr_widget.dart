import 'package:flutter/material.dart';
import 'package:qr/qr.dart';

/// Widget de alta precisión para proyectar códigos QR de negocios o URLs de Reparto.mx
/// Utiliza el paquete oficial [qr] v4.0.1 y renderizado nativo en [CustomPainter]
/// con soporte para esquinas suavizadas, paleta adaptable y logotipo central embebido.
class RepartoQrWidget extends StatelessWidget {
  /// URL o texto a codificar en el QR
  final String data;

  /// Dimensión cuadrada exterior del widget
  final double size;

  /// Color de los módulos oscuros del QR
  final Color darkColor;

  /// Color de fondo del contenedor del QR
  final Color lightColor;

  /// Padding interior entre el borde y los módulos del QR
  final double padding;

  /// Radio de curvatura del contenedor exterior
  final double borderRadius;

  /// Widget o logotipo a embeber en el centro del QR
  final Widget? embeddedCenterWidget;

  /// Tamaño del logotipo embebido (por defecto ~22% del ancho)
  final double? centerWidgetSize;

  /// Si es true, renderiza módulos con esquinas sutilmente redondeadas para estética moderna
  final bool roundModules;

  const RepartoQrWidget({
    super.key,
    required this.data,
    this.size = 220,
    this.darkColor = const Color(0xFF111111),
    this.lightColor = Colors.white,
    this.padding = 16,
    this.borderRadius = 22,
    this.embeddedCenterWidget,
    this.centerWidgetSize,
    this.roundModules = true,
  });

  @override
  Widget build(BuildContext context) {
    // Generar la matriz QR usando qr: ^4.0.1
    final qrCode = QrCode(
      payload: QrPayload.fromString(data.trim()),
      errorCorrectLevel: QrErrorCorrectLevel.high,
    );
    final qrImage = QrImage(qrCode);

    final actualCenterSize = centerWidgetSize ?? (size * 0.22);
    final qrPaintSize = size - (padding * 2);

    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: lightColor,
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
        border: Border.all(
          color: Colors.black.withValues(alpha: 0.06),
          width: 1.2,
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size.square(qrPaintSize),
            painter: _RepartoQrPainter(
              qrImage: qrImage,
              color: darkColor,
              roundModules: roundModules,
            ),
          ),
          if (embeddedCenterWidget != null)
            Container(
              width: actualCenterSize,
              height: actualCenterSize,
              decoration: BoxDecoration(
                color: lightColor,
                shape: BoxShape.circle,
                border: Border.all(
                  color: lightColor,
                  width: 3.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.14),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: ClipOval(
                child: Center(child: embeddedCenterWidget!),
              ),
            ),
        ],
      ),
    );
  }
}

class _RepartoQrPainter extends CustomPainter {
  final QrImage qrImage;
  final Color color;
  final bool roundModules;

  _RepartoQrPainter({
    required this.qrImage,
    required this.color,
    required this.roundModules,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final moduleCount = qrImage.moduleCount;
    final pixelSize = size.width / moduleCount;

    for (int r = 0; r < moduleCount; r++) {
      for (int c = 0; c < moduleCount; c++) {
        if (qrImage.isDark(r, c)) {
          final rect = Rect.fromLTWH(
            c * pixelSize,
            r * pixelSize,
            pixelSize,
            pixelSize,
          );

          if (roundModules) {
            // Suavizado premium de esquinas
            canvas.drawRRect(
              RRect.fromRectAndRadius(rect, Radius.circular(pixelSize * 0.28)),
              paint,
            );
          } else {
            canvas.drawRect(rect, paint);
          }
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RepartoQrPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.roundModules != roundModules ||
        oldDelegate.qrImage != qrImage;
  }
}
