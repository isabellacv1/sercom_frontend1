import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/display_formatters.dart';
import '../models/payment_model.dart';
import '../services/auth_service.dart';
import '../services/confirmation_service.dart';
import '../services/mission_service.dart';
import '../services/payment_service.dart';
import 'payment_status_screen.dart';
import 'review_screen.dart';

class ServiceConfirmationPage extends StatefulWidget {
  final String serviceId;
  final bool isWorker;

  final String? workerName;
  final String? workerPhotoUrl;
  final double? workerRating;
  final int? workerReviewCount;
  final num? totalCost;
  final String? scheduledAt;
  final String? serviceTitle;

  const ServiceConfirmationPage({
    Key? key,
    required this.serviceId,
    required this.isWorker,
    this.workerName,
    this.workerPhotoUrl,
    this.workerRating,
    this.workerReviewCount,
    this.totalCost,
    this.scheduledAt,
    this.serviceTitle,
  }) : super(key: key);

  @override
  State<ServiceConfirmationPage> createState() =>
      _ServiceConfirmationPageState();
}

class _ServiceConfirmationPageState extends State<ServiceConfirmationPage> {
  final _confirmationService = ConfirmationService();
  final _authService = AuthService();
  final _missionService = MissionService();
  final _paymentService = PaymentService();

  bool _isLoading = false;
  bool _hasConfirmed = false;
  bool _isUpdatingStatus = false;
  bool _isLoadingPayment = false;

  String? _currentUserName;
  String? _localStatusOverride;
  PaymentModel? _paymentStatus;
  Timer? _paymentTimer;

  late final Stream<List<Map<String, dynamic>>> _serviceStream;

  static const Set<String> _workerEditableStatuses = {
    'on_the_way',
    'in_progress',
    'completed',
  };

  final List<_ServiceStatusStep> _statusSteps = const [
    _ServiceStatusStep(
      value: 'requested',
      label: 'Solicitado',
      icon: Icons.assignment_outlined,
    ),
    _ServiceStatusStep(
      value: 'assigned',
      label: 'Asignado',
      icon: Icons.person_pin_circle_outlined,
    ),
    _ServiceStatusStep(
      value: 'on_the_way',
      label: 'En camino',
      icon: Icons.directions_car_filled_outlined,
    ),
    _ServiceStatusStep(
      value: 'in_progress',
      label: 'En ejecución',
      icon: Icons.handyman_outlined,
    ),
    _ServiceStatusStep(
      value: 'completed',
      label: 'Finalizado',
      icon: Icons.check_circle_outline,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _loadCurrentUser();
    _fetchPaymentStatus();

    _serviceStream = Supabase.instance.client
        .from('services')
        .stream(primaryKey: ['id']).eq('id', widget.serviceId);

    // Refresca el estado del pago periódicamente
    _paymentTimer =
        Timer.periodic(const Duration(seconds: 15), (_) => _fetchPaymentStatus());
  }

  @override
  void dispose() {
    _paymentTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadCurrentUser() async {
    final name = await _authService.getUserName();
    if (mounted) setState(() => _currentUserName = name);
  }

  Future<void> _fetchPaymentStatus() async {
    try {
      final payment =
          await _paymentService.getPaymentByService(widget.serviceId);
      if (mounted) setState(() => _paymentStatus = payment);
    } catch (_) {
      // Silencioso — el pago puede no existir aún
    }
  }

  // ── NAVIGATION ────────────────────────────────────────────────────────────────

  Future<void> _goToPayment() async {
    setState(() => _isLoadingPayment = true);
    try {
      final link =
          await _paymentService.createMercadoPagoLink(widget.serviceId);
      final url = link.checkoutUrl ?? '';
      if (url.isEmpty) throw Exception('No se obtuvo el link de pago');

      final uri = Uri.parse(url);
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened) throw Exception('No se pudo abrir Mercado Pago');

      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PaymentStatusScreen(
            serviceId: widget.serviceId,
            serviceTitle: widget.serviceTitle ?? 'Servicio',
            amount: widget.totalCost,
          ),
        ),
      );
      // Al regresar, refrescar estado de pago
      _fetchPaymentStatus();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceAll('Exception: ', '')),
          backgroundColor: const Color(0xFFEF4444),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoadingPayment = false);
    }
  }

  // ── STATUS LOGIC ──────────────────────────────────────────────────────────────

  String _normalizeStatus(String? status) {
    if (status == null || status.trim().isEmpty) return 'requested';

    final value = status.trim().toLowerCase();
    switch (value) {
      case 'requested':
      case 'solicitado':
        return 'requested';
      case 'assigned':
      case 'asignado':
      case 'accepted':
      case 'confirmed':
      case 'confirmado':
      case 'worker_assigned':
      case 'technician_assigned':
      case 'offer_accepted':
        return 'assigned';
      case 'on_the_way':
      case 'en_camino':
        return 'on_the_way';
      case 'in_progress':
      case 'en_ejecucion':
        return 'in_progress';
      case 'completed':
      case 'finished':
      case 'finalizado':
        return 'completed';
      case 'cancelled':
      case 'cancelado':
        return 'cancelled';
      default:
        return 'requested';
    }
  }

  String _deriveStatusFromRow(Map<String, dynamic>? row) {
    if (row == null) return _normalizeStatus(_localStatusOverride);

    final dbStatus = _normalizeStatus(row['status']?.toString());
    if (dbStatus != 'requested') return dbStatus;

    final hasWorker = row['worker_id'] != null ||
        row['technician_id'] != null ||
        row['assigned_worker_id'] != null ||
        row['worker_profile_id'] != null ||
        row['accepted_offer_id'] != null;

    return hasWorker ? 'assigned' : dbStatus;
  }

  String _resolveLiveStatus(Map<String, dynamic>? row) {
    final dbStatus = _deriveStatusFromRow(row);
    if (_localStatusOverride == null) return dbStatus;

    final localStatus = _normalizeStatus(_localStatusOverride);
    if (_isTerminalStatus(dbStatus)) return dbStatus;
    if (_getStatusIndex(localStatus) > _getStatusIndex(dbStatus)) {
      return localStatus;
    }
    return dbStatus;
  }

  int _getStatusIndex(String? status) {
    switch (_normalizeStatus(status)) {
      case 'requested':
        return 0;
      case 'assigned':
        return 1;
      case 'on_the_way':
        return 2;
      case 'in_progress':
        return 3;
      case 'completed':
        return 4;
      default:
        return 0;
    }
  }

  String _getStatusLabel(String? status) {
    switch (_normalizeStatus(status)) {
      case 'requested':
        return 'Solicitado';
      case 'assigned':
        return 'Asignado';
      case 'on_the_way':
        return 'En camino';
      case 'in_progress':
        return 'En ejecución';
      case 'completed':
        return 'Finalizado';
      case 'cancelled':
        return 'Cancelado';
      default:
        return 'Solicitado';
    }
  }

  bool _isTerminalStatus(String? status) {
    final n = _normalizeStatus(status);
    return n == 'completed' || n == 'cancelled';
  }

  // ── UPDATE STATUS ─────────────────────────────────────────────────────────────

  Future<void> _updateServiceStatus(String newStatus) async {
    if (_isUpdatingStatus || !widget.isWorker) return;

    final normalizedStatus = _normalizeStatus(newStatus);

    if (!_workerEditableStatuses.contains(normalizedStatus)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            normalizedStatus == 'assigned'
                ? 'El estado Asignado lo controla el cliente.'
                : 'Este estado no puede actualizarse desde seguimiento.',
          ),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    // GATE DE PAGO: bloquear avance si el pago no está en custodia
    if (normalizedStatus == 'on_the_way') {
      final paymentOk = _paymentStatus?.isHeld == true ||
          _paymentStatus?.isReleased == true;
      if (!paymentOk) {
        _showPaymentRequiredDialog();
        return;
      }
    }

    setState(() => _isUpdatingStatus = true);

    try {
      final updated = await _missionService.updateMissionStatus(
        missionId: widget.serviceId,
        status: normalizedStatus,
      );

      if (!mounted) return;
      setState(
          () => _localStatusOverride = _normalizeStatus(updated.status));

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Estado: ${_getStatusLabel(updated.status)}'),
          backgroundColor: const Color(0xFF10B981),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al actualizar: $e'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isUpdatingStatus = false);
    }
  }

  void _showPaymentRequiredDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.lock_rounded, color: Color(0xFFD97706), size: 22),
            const SizedBox(width: 10),
            Text(
              'Pago requerido',
              style: GoogleFonts.montserrat(
                  fontWeight: FontWeight.w800, fontSize: 16),
            ),
          ],
        ),
        content: Text(
          'El cliente debe completar el pago antes de que puedas iniciar el servicio. El pago aún no ha sido confirmado.',
          style: GoogleFonts.montserrat(fontSize: 14, color: const Color(0xFF475569)),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _fetchPaymentStatus();
            },
            child: Text(
              'Verificar ahora',
              style: GoogleFonts.montserrat(
                  color: const Color(0xFF2563EB), fontWeight: FontWeight.w700),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Entendido',
              style: GoogleFonts.montserrat(color: const Color(0xFF64748B)),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _goToNextStatus(String? currentStatus) async {
    if (_isTerminalStatus(currentStatus)) return;

    final normalized = _normalizeStatus(currentStatus);

    if (normalized == 'requested') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'El cliente debe asignar un trabajador primero.'),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final currentIndex = _getStatusIndex(normalized);
    if (currentIndex >= _statusSteps.length - 1) return;

    final nextStatus = _statusSteps[currentIndex + 1].value;
    if (nextStatus == 'assigned') return;

    await _updateServiceStatus(nextStatus);
  }

  // ── CONFIRM COMPLETION ────────────────────────────────────────────────────────

  Future<void> _onConfirm() async {
    if (_isLoading || _hasConfirmed) return;

    setState(() => _isLoading = true);

    try {
      final result =
          await _confirmationService.confirmCompletion(widget.serviceId);

      if (!mounted) return;

      final rawService = result['service'];
      final updatedService = rawService is Map
          ? Map<String, dynamic>.from(rawService)
          : <String, dynamic>{};

      final clientConfirmed = updatedService['client_confirmation'] == true;
      final workerConfirmed = updatedService['worker_confirmation'] == true;
      final currentUserConfirmed =
          widget.isWorker ? workerConfirmed : clientConfirmed;

      setState(() => _hasConfirmed = currentUserConfirmed);

      if (clientConfirmed && workerConfirmed) {
        // El backend libera los fondos — NO hacemos nada client-side
        setState(() => _isLoading = false);
        _navigateToReview();
        return;
      }

      setState(() => _isLoading = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle, color: Colors.white),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.isWorker
                      ? 'Confirmación registrada. Falta la confirmación del cliente.'
                      : 'Confirmación registrada. Falta la confirmación del trabajador.',
                ),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF10B981),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al confirmar: $e'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _navigateToReview() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => ReviewScreen(serviceId: widget.serviceId),
      ),
    );
  }

  // ── BUILD ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _serviceStream,
      builder: (context, snapshot) {
        final row = snapshot.data?.isNotEmpty == true
            ? snapshot.data!.first
            : null;

        final liveStatus = _resolveLiveStatus(row);

        if (row != null && liveStatus == 'completed') {
          final clientConfirmed = row['client_confirmation'] == true;
          final workerConfirmed = row['worker_confirmation'] == true;
          if (clientConfirmed && workerConfirmed) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _navigateToReview();
            });
          }
        }

        final workerConfirmed = row?['worker_confirmation'] == true;
        final clientConfirmed = row?['client_confirmation'] == true;
        final alreadyConfirmed = _hasConfirmed ||
            (widget.isWorker ? workerConfirmed : clientConfirmed);

        return Scaffold(
          backgroundColor: Colors.white,
          appBar: AppBar(
            backgroundColor: Colors.white,
            elevation: 0,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_ios_new_rounded,
                  color: Color(0xFF0F172A), size: 20),
              onPressed: () => Navigator.of(context).pop(),
            ),
            title: Text(
              'Seguimiento',
              style: GoogleFonts.montserrat(
                color: const Color(0xFF0F172A),
                fontWeight: FontWeight.w700,
                fontSize: 16,
              ),
            ),
            centerTitle: true,
          ),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const SizedBox(height: 8),
                  _ProgressIllustration(
                    isWorker: widget.isWorker,
                    currentStatus: liveStatus,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Seguimiento del servicio',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.montserrat(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.isWorker
                        ? 'Actualiza el estado para que el cliente vea el avance.'
                        : 'Sigue en tiempo real el progreso de tu servicio.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.montserrat(
                      fontSize: 14,
                      color: const Color(0xFF64748B),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Banner de estado de pago
                  _buildPaymentStatusBanner(liveStatus),
                  const SizedBox(height: 16),

                  _ServiceTrackingCard(
                    currentStatus: liveStatus,
                    statusSteps: _statusSteps,
                    isWorker: widget.isWorker,
                    isUpdating: _isUpdatingStatus,
                    paymentStatus: _paymentStatus,
                    onNextStatus: () => _goToNextStatus(liveStatus),
                    onSelectStatus: _updateServiceStatus,
                    getStatusIndex: _getStatusIndex,
                    getStatusLabel: _getStatusLabel,
                    isTerminalStatus: _isTerminalStatus,
                  ),
                  const SizedBox(height: 20),
                  if (widget.isWorker)
                    _PrestigeCard(userName: _currentUserName)
                  else
                    _WorkerInfoCard(
                      name: widget.workerName ?? 'Trabajador',
                      photoUrl: widget.workerPhotoUrl,
                      rating: widget.workerRating,
                      reviewCount: widget.workerReviewCount,
                      scheduledAt: widget.scheduledAt,
                      totalCost: widget.totalCost,
                    ),
                  const SizedBox(height: 16),
                  const _EscrowBanner(),
                  const SizedBox(height: 20),
                  if (liveStatus == 'completed') ...[
                    _buildFinalConfirmationSection(
                        alreadyConfirmed: alreadyConfirmed),
                    const SizedBox(height: 14),
                  ],
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: OutlinedButton(
                      onPressed: () {},
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF64748B),
                        side: const BorderSide(color: Color(0xFFE2E8F0)),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18)),
                      ),
                      child: Text(
                        widget.isWorker
                            ? 'Contactar al cliente'
                            : 'Contactar a ${widget.workerName ?? "trabajador"}',
                        style: GoogleFonts.montserrat(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPaymentStatusBanner(String liveStatus) {
    // No mostrar el banner si el pago fue liberado o el servicio está en etapas avanzadas
    if (_paymentStatus == null) return const SizedBox.shrink();

    final payment = _paymentStatus!;

    // Cliente: pago pendiente en estado 'assigned'
    if (!widget.isWorker &&
        payment.isPending &&
        (liveStatus == 'requested' || liveStatus == 'assigned')) {
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFBEB),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFFDE68A)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.warning_amber_rounded,
                    color: Color(0xFFD97706), size: 18),
                const SizedBox(width: 8),
                Text(
                  'Pago pendiente',
                  style: GoogleFonts.montserrat(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF92400E),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Completa el pago para que el técnico pueda iniciar el servicio.',
              style: GoogleFonts.montserrat(
                fontSize: 13,
                color: const Color(0xFF92400E),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 42,
              child: ElevatedButton(
                onPressed: _isLoadingPayment ? null : _goToPayment,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFD97706),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: _isLoadingPayment
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : Text(
                        'Completar pago ahora',
                        style: GoogleFonts.montserrat(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
              ),
            ),
          ],
        ),
      );
    }

    // Pago en custodia (held)
    if (payment.isHeld) {
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFF0FDF4),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFBBF7D0)),
        ),
        child: Row(
          children: [
            const Icon(Icons.lock_rounded,
                color: Color(0xFF16A34A), size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Pago en custodia segura · ${payment.referenceDisplay}',
                style: GoogleFonts.montserrat(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF166534),
                ),
              ),
            ),
          ],
        ),
      );
    }

    // Pago rechazado
    if (payment.isRejected && !widget.isWorker) {
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF2F2),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFFECACA)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.error_outline_rounded,
                    color: Color(0xFFDC2626), size: 18),
                const SizedBox(width: 8),
                Text(
                  'Pago rechazado',
                  style: GoogleFonts.montserrat(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFFB91C1C),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Tu pago fue rechazado. Intenta con otro método.',
              style: GoogleFonts.montserrat(
                fontSize: 13,
                color: const Color(0xFFB91C1C),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 42,
              child: ElevatedButton(
                onPressed: _isLoadingPayment ? null : _goToPayment,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: Text(
                  'Reintentar pago',
                  style: GoogleFonts.montserrat(
                      fontWeight: FontWeight.w700, fontSize: 13),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildFinalConfirmationSection({required bool alreadyConfirmed}) {
    return Column(
      children: [
        Text(
          'El servicio fue marcado como finalizado. Confirma para cerrar el proceso.',
          textAlign: TextAlign.center,
          style: GoogleFonts.montserrat(
            fontSize: 14,
            color: const Color(0xFF64748B),
            height: 1.4,
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          height: 56,
          child: ElevatedButton(
            onPressed: alreadyConfirmed ? null : _onConfirm,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              disabledBackgroundColor: const Color(0xFF94A3B8),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18)),
            ),
            child: _isLoading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                        strokeWidth: 2.5, color: Colors.white),
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        alreadyConfirmed ? 'Confirmado ✓' : 'Confirmar trabajo',
                        style: GoogleFonts.montserrat(
                            fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                      if (!alreadyConfirmed) ...[
                        const SizedBox(width: 8),
                        const Icon(Icons.verified_outlined, size: 20),
                      ],
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

// ── INTERNAL WIDGETS ──────────────────────────────────────────────────────────

class _ServiceStatusStep {
  final String value;
  final String label;
  final IconData icon;

  const _ServiceStatusStep({
    required this.value,
    required this.label,
    required this.icon,
  });
}

class _ServiceTrackingCard extends StatelessWidget {
  final String currentStatus;
  final List<_ServiceStatusStep> statusSteps;
  final bool isWorker;
  final bool isUpdating;
  final PaymentModel? paymentStatus;
  final VoidCallback onNextStatus;
  final Future<void> Function(String) onSelectStatus;
  final int Function(String?) getStatusIndex;
  final String Function(String?) getStatusLabel;
  final bool Function(String?) isTerminalStatus;

  const _ServiceTrackingCard({
    required this.currentStatus,
    required this.statusSteps,
    required this.isWorker,
    required this.isUpdating,
    required this.paymentStatus,
    required this.onNextStatus,
    required this.onSelectStatus,
    required this.getStatusIndex,
    required this.getStatusLabel,
    required this.isTerminalStatus,
  });

  bool get _isPaymentBlocking {
    if (!isWorker) return false;
    final paymentOk = paymentStatus?.isHeld == true ||
        paymentStatus?.isReleased == true;
    return !paymentOk && currentStatus == 'assigned';
  }

  @override
  Widget build(BuildContext context) {
    final currentIndex = getStatusIndex(currentStatus);
    final isCompletedFlow = currentStatus == 'completed';
    final isSpecialTerminal =
        currentStatus == 'cancelled' || currentStatus == 'draft';

    final workerEditableSteps = statusSteps
        .where((s) =>
            s.value == 'on_the_way' ||
            s.value == 'in_progress' ||
            s.value == 'completed')
        .toList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  _statusIcon(currentStatus),
                  color: _statusColor(currentStatus),
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Estado actual',
                      style: GoogleFonts.montserrat(
                        fontSize: 12,
                        color: const Color(0xFF64748B),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      getStatusLabel(currentStatus),
                      style: GoogleFonts.montserrat(
                        fontSize: 18,
                        color: const Color(0xFF0F172A),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          if (!isSpecialTerminal) ...[
            Column(
              children: List.generate(statusSteps.length, (index) {
                final step = statusSteps[index];
                final isCompleted = index <= currentIndex;
                final isCurrent = index == currentIndex;
                return _TrackingStepItem(
                  step: step,
                  isCompleted: isCompleted,
                  isCurrent: isCurrent,
                  showLine: index != statusSteps.length - 1,
                );
              }),
            ),
          ] else ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: currentStatus == 'cancelled'
                    ? const Color(0xFFFEF2F2)
                    : const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: currentStatus == 'cancelled'
                      ? const Color(0xFFFECACA)
                      : const Color(0xFFFDE68A),
                ),
              ),
              child: Text(
                currentStatus == 'cancelled'
                    ? 'Este servicio fue cancelado.'
                    : 'Este servicio está en borrador.',
                style: GoogleFonts.montserrat(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: currentStatus == 'cancelled'
                      ? const Color(0xFFB91C1C)
                      : const Color(0xFF92400E),
                ),
              ),
            ),
          ],
          if (isWorker && !isSpecialTerminal) ...[
            const SizedBox(height: 20),
            // Aviso de pago requerido para el trabajador
            if (_isPaymentBlocking) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.lock_outlined,
                        color: Color(0xFFD97706), size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Esperando confirmación de pago del cliente para iniciar.',
                        style: GoogleFonts.montserrat(
                          fontSize: 12,
                          color: const Color(0xFF92400E),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: (isCompletedFlow || isUpdating || _isPaymentBlocking)
                    ? null
                    : onNextStatus,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2563EB),
                  disabledBackgroundColor: const Color(0xFF94A3B8),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                ),
                child: isUpdating
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                            strokeWidth: 2.5, color: Colors.white),
                      )
                    : Text(
                        isCompletedFlow
                            ? 'Servicio finalizado'
                            : _isPaymentBlocking
                                ? 'Esperando pago...'
                                : 'Avanzar estado',
                        style: GoogleFonts.montserrat(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: workerEditableSteps.map((step) {
                final selected = step.value == currentStatus;
                final stepIndex = getStatusIndex(step.value);
                final canSelect = !isUpdating &&
                    !selected &&
                    !isCompletedFlow &&
                    !_isPaymentBlocking &&
                    stepIndex == currentIndex + 1;

                return ChoiceChip(
                  selected: selected,
                  label: Text(
                    step.label,
                    style: GoogleFonts.montserrat(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: selected
                          ? Colors.white
                          : const Color(0xFF334155),
                    ),
                  ),
                  selectedColor: const Color(0xFF2563EB),
                  backgroundColor: Colors.white,
                  disabledColor: const Color(0xFFF1F5F9),
                  side: const BorderSide(color: Color(0xFFE2E8F0)),
                  onSelected:
                      canSelect ? (_) => onSelectStatus(step.value) : null,
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  static IconData _statusIcon(String? status) {
    switch (status) {
      case 'requested':
        return Icons.assignment_outlined;
      case 'assigned':
        return Icons.person_pin_circle_outlined;
      case 'on_the_way':
        return Icons.directions_car_filled_outlined;
      case 'in_progress':
        return Icons.handyman_outlined;
      case 'completed':
        return Icons.check_circle_outline;
      case 'cancelled':
        return Icons.cancel_outlined;
      default:
        return Icons.assignment_outlined;
    }
  }

  static Color _statusColor(String? status) {
    switch (status) {
      case 'cancelled':
        return const Color(0xFFDC2626);
      default:
        return const Color(0xFF2563EB);
    }
  }
}

class _TrackingStepItem extends StatelessWidget {
  final _ServiceStatusStep step;
  final bool isCompleted;
  final bool isCurrent;
  final bool showLine;

  const _TrackingStepItem({
    required this.step,
    required this.isCompleted,
    required this.isCurrent,
    required this.showLine,
  });

  @override
  Widget build(BuildContext context) {
    final color =
        isCompleted ? const Color(0xFF2563EB) : const Color(0xFFCBD5E1);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: isCompleted ? const Color(0xFF2563EB) : Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: color, width: 2),
              ),
              child: Icon(
                isCompleted ? Icons.check_rounded : step.icon,
                color: isCompleted ? Colors.white : const Color(0xFF94A3B8),
                size: 18,
              ),
            ),
            if (showLine)
              Container(
                width: 2,
                height: 34,
                color: color.withOpacity(0.4),
              ),
          ],
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              step.label,
              style: GoogleFonts.montserrat(
                fontSize: 14,
                fontWeight:
                    isCurrent ? FontWeight.w800 : FontWeight.w600,
                color: isCompleted
                    ? const Color(0xFF0F172A)
                    : const Color(0xFF94A3B8),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ProgressIllustration extends StatelessWidget {
  final bool isWorker;
  final String currentStatus;

  const _ProgressIllustration({
    required this.isWorker,
    required this.currentStatus,
  });

  @override
  Widget build(BuildContext context) {
    final accent = currentStatus == 'cancelled'
        ? const Color(0xFFDC2626)
        : isWorker
            ? const Color(0xFFF97316)
            : const Color(0xFF2563EB);

    final bgLight = currentStatus == 'cancelled'
        ? const Color(0xFFFEF2F2)
        : isWorker
            ? const Color(0xFFFFF7ED)
            : const Color(0xFFEFF6FF);

    return SizedBox(
      height: 160,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 140,
            height: 140,
            decoration: BoxDecoration(shape: BoxShape.circle, color: bgLight),
          ),
          Container(
            width: 95,
            height: 95,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: accent.withOpacity(0.12),
            ),
          ),
          Container(
            width: 60,
            height: 60,
            decoration:
                BoxDecoration(color: accent, shape: BoxShape.circle),
            child: Icon(
              _ServiceTrackingCard._statusIcon(currentStatus),
              color: Colors.white,
              size: 26,
            ),
          ),
        ],
      ),
    );
  }
}

class _PrestigeCard extends StatelessWidget {
  final String? userName;
  const _PrestigeCard({this.userName});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        '¡Buen trabajo, ${userName ?? "Trabajador"}! Sigue acumulando servicios para mejorar tu reputación.',
        style: GoogleFonts.montserrat(
            fontSize: 13, color: const Color(0xFF334155)),
      ),
    );
  }
}

class _WorkerInfoCard extends StatelessWidget {
  final String name;
  final String? photoUrl;
  final double? rating;
  final int? reviewCount;
  final num? totalCost;
  final String? scheduledAt;

  const _WorkerInfoCard({
    required this.name,
    this.photoUrl,
    this.rating,
    this.reviewCount,
    this.totalCost,
    this.scheduledAt,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundImage:
                photoUrl != null ? NetworkImage(photoUrl!) : null,
            backgroundColor: const Color(0xFFE2E8F0),
            child: photoUrl == null
                ? const Icon(Icons.person, color: Color(0xFF94A3B8))
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: GoogleFonts.montserrat(
                      fontWeight: FontWeight.w700, fontSize: 15),
                ),
                if (rating != null)
                  Text(
                    '⭐ $rating${reviewCount != null ? ' ($reviewCount reseñas)' : ''}',
                    style: GoogleFonts.montserrat(
                        fontSize: 12,
                        color: const Color(0xFF64748B)),
                  ),
                if (totalCost != null)
                  Text(
                    formatCurrencyCop(totalCost!.toDouble()),
                    style: GoogleFonts.montserrat(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF0F172A),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EscrowBanner extends StatelessWidget {
  const _EscrowBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFBFDBFE)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.lock_rounded, color: Color(0xFF2563EB), size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Tu pago permanece en custodia y solo se libera cuando ambas partes confirman que el trabajo fue completado satisfactoriamente.',
              style: GoogleFonts.montserrat(
                fontSize: 13,
                color: const Color(0xFF1E40AF),
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
