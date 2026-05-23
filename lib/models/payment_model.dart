class PaymentModel {
  final String id;
  final String serviceId;
  final String status;
  final double amount;
  final String? checkoutUrl;
  final String? mpPreferenceId;
  final String? mpPaymentId;
  final String? mpStatus;
  final String? mpStatusDetail;
  final String? idempotencyKey;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const PaymentModel({
    required this.id,
    required this.serviceId,
    required this.status,
    required this.amount,
    this.checkoutUrl,
    this.mpPreferenceId,
    this.mpPaymentId,
    this.mpStatus,
    this.mpStatusDetail,
    this.idempotencyKey,
    this.createdAt,
    this.updatedAt,
  });

  factory PaymentModel.fromJson(Map<String, dynamic> json) {
    return PaymentModel(
      id: json['id']?.toString() ?? '',
      serviceId: json['service_id']?.toString() ??
          json['serviceId']?.toString() ??
          '',
      status: json['status']?.toString() ?? 'pending',
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
      checkoutUrl: json['checkout_url']?.toString() ??
          json['checkoutUrl']?.toString() ??
          json['init_point']?.toString(),
      mpPreferenceId: json['mp_preference_id']?.toString() ??
          json['mpPreferenceId']?.toString(),
      mpPaymentId: json['mp_payment_id']?.toString() ??
          json['mpPaymentId']?.toString(),
      mpStatus: json['mp_status']?.toString() ?? json['mpStatus']?.toString(),
      mpStatusDetail: json['mp_status_detail']?.toString() ??
          json['mpStatusDetail']?.toString(),
      idempotencyKey: json['idempotency_key']?.toString() ??
          json['idempotencyKey']?.toString(),
      createdAt: _parseDate(json['created_at'] ?? json['createdAt']),
      updatedAt: _parseDate(json['updated_at'] ?? json['updatedAt']),
    );
  }

  static DateTime? _parseDate(dynamic value) {
    if (value == null) return null;
    return DateTime.tryParse(value.toString());
  }

  bool get isHeld => status == 'held';
  bool get isPending => status == 'pending';
  bool get isRejected => status == 'rejected';
  bool get isReleased => status == 'released';
  bool get isRefunded => status == 'refunded';

  bool get isActive => isHeld || isReleased;

  String get statusLabel {
    switch (status) {
      case 'held':
        return 'En custodia';
      case 'pending':
        return 'Pendiente';
      case 'rejected':
        return 'Rechazado';
      case 'released':
        return 'Liberado';
      case 'refunded':
        return 'Reembolsado';
      default:
        return 'Sin estado';
    }
  }

  String get referenceDisplay {
    final raw = mpPaymentId ?? id;
    final clean = raw.replaceAll('-', '').toUpperCase();
    final trimmed = clean.length > 8 ? clean.substring(0, 8) : clean;
    return 'SERCOM-$trimmed';
  }
}
