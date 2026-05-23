import '../core/api_client.dart';
import '../models/payment_model.dart';

class PaymentService {
  final _dio = ApiClient().dio;

  /// Crea (o recupera) el link de checkout de Mercado Pago para un servicio.
  Future<PaymentModel> createMercadoPagoLink(String serviceId) async {
    try {
      final response = await _dio.post(
        '/payments/mercadopago/link',
        data: {'service_id': serviceId},
      );

      final data = response.data;
      if (data is! Map<String, dynamic>) {
        throw Exception('Respuesta inválida del servidor');
      }

      // El backend devuelve payment_id, checkout_url y status
      // Construimos un PaymentModel parcial con lo que tenemos
      final checkoutUrl = data['checkout_url']?.toString() ??
          data['checkoutUrl']?.toString() ??
          data['init_point']?.toString() ??
          '';

      if (checkoutUrl.isEmpty) {
        throw Exception('El backend no devolvió el link de pago');
      }

      return PaymentModel(
        id: data['payment_id']?.toString() ??
            data['paymentId']?.toString() ??
            data['id']?.toString() ??
            '',
        serviceId: serviceId,
        status: data['status']?.toString() ?? 'pending',
        amount: (data['amount'] as num?)?.toDouble() ?? 0.0,
        checkoutUrl: checkoutUrl,
        mpPreferenceId: data['mp_preference_id']?.toString() ??
            data['mpPreferenceId']?.toString(),
      );
    } catch (e) {
      throw Exception(_extractErrorMessage(e));
    }
  }

  /// Obtiene el estado actual del pago asociado a un servicio.
  Future<PaymentModel> getPaymentByService(String serviceId) async {
    try {
      final response = await _dio.get('/payments/service/$serviceId');
      final data = response.data;

      if (data == null) {
        throw Exception('No se encontró un pago para este servicio');
      }

      if (data is! Map<String, dynamic>) {
        throw Exception('Respuesta inválida del servidor');
      }

      return PaymentModel.fromJson(data);
    } catch (e) {
      throw Exception(_extractErrorMessage(e));
    }
  }

  /// Registra el token FCM del dispositivo en el backend.
  Future<void> registerPushToken(String token) async {
    try {
      await _dio.post(
        '/push-tokens',
        data: {'token': token, 'platform': _platformName()},
      );
    } catch (_) {
      // Ignorar silenciosamente — las push son un nice-to-have
    }
  }

  String _platformName() {
    try {
      // Detección básica por import condicional
      // En producción con firebase_messaging esto se obtiene automáticamente
      return 'android';
    } catch (_) {
      return 'unknown';
    }
  }

  String _extractErrorMessage(Object error) {
    final dynamic e = error;
    final data = e.response?.data;
    if (data is Map && data['message'] != null) {
      return data['message'].toString();
    }
    return error.toString().replaceAll('Exception: ', '');
  }
}
