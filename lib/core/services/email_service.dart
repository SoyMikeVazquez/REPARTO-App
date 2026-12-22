import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import '../../env.dart';
import '../../models/order_model.dart';

/// Servicio para envío automático de correo al cliente cuando su pedido llega al domicilio.
class EmailService {
  EmailService._();
  static final EmailService instance = EmailService._();

  final Set<String> _sentArrivalOrderIds = <String>{};
  final List<String> debugSentEmails = <String>[];

  bool get _isRunningInTest {
    if (kIsWeb) return false;
    try {
      final bindingName = WidgetsBinding.instance.runtimeType.toString();
      return bindingName.contains('TestWidgetsFlutterBinding') ||
          bindingName.contains('AutomatedTestWidgetsFlutterBinding');
    } catch (_) {
      return true;
    }
  }

  bool hasSentArrivalEmail(String orderId) => _sentArrivalOrderIds.contains(orderId);

  void resetTestState() {
    _sentArrivalOrderIds.clear();
    debugSentEmails.clear();
  }

  /// Envía un correo al cliente informando que el repartidor llegó con su pedido.
  /// Retorna `true` si el correo fue enviado (o registrado en modo test) y `false` si no hay correo válido.
  Future<bool> sendCustomerArrivalEmail(OrderModel order) async {
    final targetEmail = order.customerEmail?.trim();
    if (targetEmail == null || targetEmail.isEmpty || !targetEmail.contains('@')) {
      return false;
    }

    if (_sentArrivalOrderIds.contains(order.id)) {
      return true;
    }

    if (_isRunningInTest) {
      _sentArrivalOrderIds.add(order.id);
      debugSentEmails.add('${order.id}:$targetEmail');
      return true;
    }

    final apiKey = Env.resendApiKey.trim();
    final fromEmail = Env.resendFromEmail.trim().isNotEmpty
        ? Env.resendFromEmail.trim()
        : 'onboarding@resend.dev';

    final subject = 'Tu pedido #${order.displayId} de ${order.branchName} ya llegó';
    final html = '''
      <div style="font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif; padding: 24px; border: 1px solid #e5e5e5; border-radius: 16px; max-width: 600px; margin: 0 auto; color: #111111; background: #ffffff;">
        <div style="border-bottom: 2px solid #F7340C; padding-bottom: 14px; margin-bottom: 18px;">
          <h2 style="color: #F7340C; margin: 0; font-size: 20px;">¡Tu pedido ya llegó!</h2>
          <p style="margin: 6px 0 0; color: #525252; font-size: 14px;">
            Hola <strong>${order.customerName}</strong>, el repartidor se encuentra en tu punto de entrega.
          </p>
        </div>

        <div style="background: #fafafa; border: 1px solid #e5e5e5; border-radius: 12px; padding: 16px; margin-bottom: 16px; font-size: 14px; line-height: 1.6;">
          <div><strong>Pedido:</strong> #${order.displayId}</div>
          <div><strong>Negocio:</strong> ${order.branchName}</div>
          <div><strong>Dirección:</strong> ${order.deliveryAddress}</div>
          <div><strong>Artículos:</strong> ${order.itemsSummary}</div>
          <div><strong>PIN de seguridad:</strong> <span style="color: #F7340C; font-weight: 700;">${order.deliveryPin}</span></div>
        </div>

        <p style="font-size: 13px; color: #737373; margin: 0;">
          Por favor acércate para recibir tu entrega. Notificación automática de Pídelo Seguro.
        </p>
      </div>
    ''';

    Future<bool> sendViaResend(String sender) async {
      final response = await http
          .post(
            Uri.parse('https://api.resend.com/emails'),
            headers: {
              'Authorization': 'Bearer $apiKey',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'from': 'Pídelo Seguro <$sender>',
              'to': [targetEmail],
              'subject': subject,
              'html': html,
            }),
          )
          .timeout(const Duration(seconds: 8));
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return true;
      }
      debugPrint('Resend response (${response.statusCode}, $sender): ${response.body}');
      return false;
    }

    if (apiKey.isNotEmpty) {
      try {
        var sent = await sendViaResend(fromEmail);
        if (!sent && fromEmail != 'onboarding@resend.dev') {
          sent = await sendViaResend('onboarding@resend.dev');
        }
        if (sent) {
          _sentArrivalOrderIds.add(order.id);
          return true;
        }
      } catch (e) {
        debugPrint('EmailService Resend error: $e');
      }
    }

    // Fallback a endpoint local/dashboard si está disponible en desarrollo
    try {
      final fallbackRes = await http
          .post(
            Uri.parse('http://localhost:3000/api/send-email'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'to': targetEmail,
              'subject': subject,
              'html': html,
            }),
          )
          .timeout(const Duration(seconds: 4));
      final ok = fallbackRes.statusCode >= 200 && fallbackRes.statusCode < 300;
      if (ok) {
        _sentArrivalOrderIds.add(order.id);
      }
      return ok;
    } catch (_) {
      return false;
    }
  }
}
