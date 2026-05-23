import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/display_formatters.dart';
import '../models/payment_model.dart';
import '../models/technician.dart';
import '../services/chat_service.dart';
import '../services/payment_service.dart';
import 'chat_page.dart';
import '../models/chat_room.dart';
import 'service_confirmation_page.dart';

class PaymentStatusScreen extends StatefulWidget {
  final String serviceId;
  final String serviceTitle;
  final Technician? technician;
  final num? amount;

  const PaymentStatusScreen({
    super.key,
    required this.serviceId,
    required this.serviceTitle,
    this.technician,
    this.amount,
  });

  @override
  State<PaymentStatusScreen> createState() => _PaymentStatusScreenState();
}

class _PaymentStatusScreenState extends State<PaymentStatusScreen>
    with SingleTickerProviderStateMixin {
  static const _pollInterval = Duration(seconds: 3);
  static const _maxPollDuration = Duration(minutes: 5);

  Timer? _pollingTimer;
  PaymentModel? _payment;
  bool _isInitialLoad = true;
  bool _hasTimedOut = false;
  DateTime? _pollingStart;

  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnim;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    _pollingStart = DateTime.now();
    _startPolling();
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  void _startPolling() {
    _checkPaymentStatus();
    _pollingTimer = Timer.periodic(_pollInterval, (_) {
      if (DateTime.now().difference(_pollingStart!) >= _maxPollDuration) {
        _pollingTimer?.cancel();
        if (mounted && !(_payment?.isHeld ?? false)) {
          setState(() => _hasTimedOut = true);
        }
        return;
      }
      _checkPaymentStatus();
    });
  }

  Future<void> _checkPaymentStatus() async {
    try {
      final payment =
          await PaymentService().getPaymentByService(widget.serviceId);
      if (!mounted) return;

      setState(() {
        _payment = payment;
        _isInitialLoad = false;
      });

      if (payment.isHeld || payment.isRejected || payment.isReleased) {
        _pollingTimer?.cancel();
        _pulseController.stop();
      }
    } catch (_) {
      if (mounted && _isInitialLoad) {
        setState(() => _isInitialLoad = false);
      }
    }
  }

  Future<void> _retryPayment() async {
    try {
      final link = await PaymentService()
          .createMercadoPagoLink(widget.serviceId);
      final uri = Uri.parse(link.checkoutUrl ?? '');
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened) throw Exception('No se pudo abrir Mercado Pago');

      if (mounted) {
        setState(() {
          _hasTimedOut = false;
          _isInitialLoad = false;
          _pollingStart = DateTime.now();
        });
        _startPolling();
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceAll('Exception: ', '')),
          backgroundColor: const Color(0xFFEF4444),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _goToServiceTracking() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => ServiceConfirmationPage(
          serviceId: widget.serviceId,
          isWorker: false,
          workerName: widget.technician?.name,
          workerPhotoUrl: widget.technician?.profileImageUrl,
          workerRating: widget.technician?.rating,
          workerReviewCount: widget.technician?.reviewsCount,
          totalCost: widget.amount ?? widget.technician?.proposedPrice,
          serviceTitle: widget.serviceTitle,
        ),
      ),
    );
  }

  Future<void> _openChat() async {
    try {
      final room =
          await ChatService().getRoomByService(widget.serviceId);
      if (!mounted) return;

      final technician = widget.technician;
      final chatRoom = ChatRoom(
        id: room.id,
        serviceId: room.serviceId.isNotEmpty ? room.serviceId : widget.serviceId,
        title: widget.serviceTitle,
        participantName: technician?.name ?? 'Técnico',
        participantSubtitle: technician?.title ?? 'Técnico Sercom',
        participantAvatarUrl: technician?.profileImageUrl ?? '',
        lastMessagePreview: room.lastMessagePreview,
        updatedAt: room.updatedAt,
        unreadCount: room.unreadCount,
      );

      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ChatPage(room: chatRoom)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se pudo abrir el chat: $e'),
          backgroundColor: const Color(0xFFEF4444),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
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
          'Estado del Pago',
          style: GoogleFonts.montserrat(
            color: const Color(0xFF0F172A),
            fontWeight: FontWeight.w700,
            fontSize: 16,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_isInitialLoad) return _buildLoadingState();
    if (_payment?.isHeld == true || _payment?.isReleased == true) {
      return _buildSuccessState();
    }
    if (_payment?.isRejected == true) return _buildRejectedState();
    if (_hasTimedOut) return _buildTimeoutState();
    return _buildPendingState();
  }

  // ── LOADING ──────────────────────────────────────────────────────────────────

  Widget _buildLoadingState() {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(color: Color(0xFF2563EB), strokeWidth: 2.5),
          SizedBox(height: 20),
          Text('Verificando pago...'),
        ],
      ),
    );
  }

  // ── PENDING ──────────────────────────────────────────────────────────────────

  Widget _buildPendingState() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          const SizedBox(height: 48),
          ScaleTransition(
            scale: _pulseAnim,
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFFEFF6FF),
                border: Border.all(
                  color: const Color(0xFF2563EB).withOpacity(0.3),
                  width: 2,
                ),
              ),
              child: const Center(
                child: Icon(
                  Icons.lock_clock_outlined,
                  color: Color(0xFF2563EB),
                  size: 52,
                ),
              ),
            ),
          ),
          const SizedBox(height: 32),
          Text(
            'Procesando tu pago',
            style: GoogleFonts.montserrat(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Mercado Pago está verificando tu transacción.\nEsto puede tardar unos segundos.',
            textAlign: TextAlign.center,
            style: GoogleFonts.montserrat(
              fontSize: 15,
              color: const Color(0xFF64748B),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 32),
          _buildInfoCard(
            icon: Icons.info_outline_rounded,
            iconColor: const Color(0xFF2563EB),
            bgColor: const Color(0xFFEFF6FF),
            text:
                'Si ya completaste el pago en Mercado Pago, espera unos momentos. El sistema actualizará automáticamente.',
          ),
          const SizedBox(height: 40),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Color(0xFFE2E8F0)),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
              child: Text(
                'Volver',
                style: GoogleFonts.montserrat(
                  color: const Color(0xFF64748B),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  // ── SUCCESS ──────────────────────────────────────────────────────────────────

  Widget _buildSuccessState() {
    final payment = _payment!;
    final technician = widget.technician;
    final amount = payment.amount > 0
        ? payment.amount
        : (widget.amount?.toDouble() ?? widget.technician?.proposedPrice ?? 0);
    final commission = amount * 0.15;
    final subtotal = amount - commission;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          const SizedBox(height: 32),
          _buildEscrowBanner(),
          const SizedBox(height: 24),
          _buildDigitalReceipt(
            payment: payment,
            subtotal: subtotal,
            commission: commission,
            total: amount,
            technicianName: technician?.name ?? 'Técnico',
          ),
          const SizedBox(height: 28),
          SizedBox(
            width: double.infinity,
            height: 54,
            child: ElevatedButton(
              onPressed: _goToServiceTracking,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Ir al seguimiento',
                    style: GoogleFonts.montserrat(
                        fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(width: 8),
                  const Icon(Icons.arrow_forward_rounded, size: 20),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          if (technician != null)
            SizedBox(
              width: double.infinity,
              height: 50,
              child: OutlinedButton(
                onPressed: _openChat,
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFFE2E8F0)),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Escribir a ${technician.name.split(' ').first}',
                      style: GoogleFonts.montserrat(
                        color: const Color(0xFF334155),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(Icons.chat_bubble_outline_rounded,
                        color: Color(0xFF64748B), size: 18),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildEscrowBanner() {
    const baseColor = Color(0xFF2563EB);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: baseColor.withOpacity(0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: baseColor.withOpacity(0.2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: baseColor.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.lock_rounded, color: baseColor, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pago en Custodia Segura',
                  style: GoogleFonts.montserrat(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: baseColor,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'El dinero está retenido por Sercom y solo se libera cuando confirmas que el servicio terminó satisfactoriamente.',
                  style: GoogleFonts.montserrat(
                    fontSize: 12,
                    color: baseColor,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDigitalReceipt({
    required PaymentModel payment,
    required double subtotal,
    required double commission,
    required double total,
    required String technicianName,
  }) {
    const textDark = Color(0xFF101828);
    const successColor = Color(0xFF16A34A);
    final dateStr = payment.updatedAt != null
        ? DateFormat('dd/MM/yyyy – HH:mm').format(payment.updatedAt!.toLocal())
        : DateFormat('dd/MM/yyyy').format(DateTime.now());

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 20,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          // Header
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: const BoxDecoration(
              color: Color(0xFFF0FDF4),
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: successColor.withOpacity(0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.check_circle_rounded,
                      color: successColor, size: 44),
                ),
                const SizedBox(height: 12),
                Text(
                  '¡Transacción Exitosa!',
                  style: GoogleFonts.montserrat(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: textDark,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'El depósito está en custodia',
                  style: GoogleFonts.montserrat(
                    fontSize: 13,
                    color: const Color(0xFF6B7A99),
                  ),
                ),
              ],
            ),
          ),

          // Separator with perforations
          _PerforatedDivider(),

          // Body
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
            child: Column(
              children: [
                _receiptRow('Referencia', payment.referenceDisplay, isMono: true),
                const SizedBox(height: 12),
                _receiptRow('Técnico', technicianName),
                const SizedBox(height: 12),
                _receiptRow('Fecha', dateStr),
                const SizedBox(height: 12),
                _receiptRow('Estado', payment.statusLabel),
                const SizedBox(height: 16),
                const Divider(color: Color(0xFFF1F5F9), thickness: 1),
                const SizedBox(height: 12),
                _receiptRow('Subtotal', formatCurrencyCop(subtotal)),
                const SizedBox(height: 10),
                _receiptRow(
                    'Comisión plataforma (15%)', formatCurrencyCop(commission)),
                const SizedBox(height: 16),
                const Divider(color: Color(0xFFF1F5F9), thickness: 1.5),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Total Pagado',
                      style: GoogleFonts.montserrat(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: textDark,
                      ),
                    ),
                    Text(
                      total > 0 ? formatCurrencyCop(total) : 'Ver en app',
                      style: GoogleFonts.montserrat(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: successColor,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                // Copy reference button
                TextButton.icon(
                  onPressed: () {
                    Clipboard.setData(
                        ClipboardData(text: payment.referenceDisplay));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Referencia copiada'),
                        behavior: SnackBarBehavior.floating,
                        duration: Duration(seconds: 2),
                      ),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded, size: 16,
                      color: Color(0xFF64748B)),
                  label: Text(
                    'Copiar referencia',
                    style: GoogleFonts.montserrat(
                      color: const Color(0xFF64748B),
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _receiptRow(String label, String value, {bool isMono = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: GoogleFonts.montserrat(
            fontSize: 13,
            color: const Color(0xFF6B7A99),
            fontWeight: FontWeight.w500,
          ),
        ),
        Text(
          value,
          style: isMono
              ? const TextStyle(
                  fontFamily: 'Courier',
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF101828),
                )
              : GoogleFonts.montserrat(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF101828),
                ),
        ),
      ],
    );
  }

  // ── REJECTED ─────────────────────────────────────────────────────────────────

  Widget _buildRejectedState() {
    final detail = _payment?.mpStatusDetail;
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          const SizedBox(height: 48),
          Container(
            width: 110,
            height: 110,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0xFFFEF2F2),
            ),
            child: const Icon(Icons.cancel_rounded,
                color: Color(0xFFDC2626), size: 56),
          ),
          const SizedBox(height: 28),
          Text(
            'Pago rechazado',
            style: GoogleFonts.montserrat(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            detail != null
                ? 'Mercado Pago rechazó el pago: $detail'
                : 'Tu pago no fue procesado. Verifica tus datos e inténtalo de nuevo.',
            textAlign: TextAlign.center,
            style: GoogleFonts.montserrat(
              fontSize: 15,
              color: const Color(0xFF64748B),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 32),
          _buildInfoCard(
            icon: Icons.help_outline_rounded,
            iconColor: const Color(0xFFD97706),
            bgColor: const Color(0xFFFFFBEB),
            text:
                'Puedes intentar con otra tarjeta, PSE o Nequi. Los métodos de pago aceptados dependen de tu cuenta en Mercado Pago.',
          ),
          const SizedBox(height: 40),
          SizedBox(
            width: double.infinity,
            height: 54,
            child: ElevatedButton(
              onPressed: _retryPayment,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Intentar de nuevo',
                    style: GoogleFonts.montserrat(
                        fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(width: 8),
                  const Icon(Icons.refresh_rounded, size: 20),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Color(0xFFE2E8F0)),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
              child: Text(
                'Cancelar',
                style: GoogleFonts.montserrat(
                  color: const Color(0xFF64748B),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  // ── TIMEOUT ──────────────────────────────────────────────────────────────────

  Widget _buildTimeoutState() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          const SizedBox(height: 48),
          Container(
            width: 110,
            height: 110,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0xFFFFFBEB),
            ),
            child: const Icon(Icons.schedule_rounded,
                color: Color(0xFFD97706), size: 56),
          ),
          const SizedBox(height: 28),
          Text(
            'Sin confirmación aún',
            style: GoogleFonts.montserrat(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Si ya realizaste el pago, puede tardar unos minutos más en confirmarse. Puedes verificar el estado manualmente.',
            textAlign: TextAlign.center,
            style: GoogleFonts.montserrat(
              fontSize: 15,
              color: const Color(0xFF64748B),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 32),
          _buildInfoCard(
            icon: Icons.info_outline_rounded,
            iconColor: const Color(0xFF2563EB),
            bgColor: const Color(0xFFEFF6FF),
            text:
                'Los pagos con PSE o Nequi pueden tardar más tiempo en confirmarse. No te preocupes.',
          ),
          const SizedBox(height: 40),
          SizedBox(
            width: double.infinity,
            height: 54,
            child: ElevatedButton(
              onPressed: () {
                setState(() {
                  _hasTimedOut = false;
                  _isInitialLoad = true;
                  _pollingStart = DateTime.now();
                });
                _startPolling();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Verificar de nuevo',
                    style: GoogleFonts.montserrat(
                        fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(width: 8),
                  const Icon(Icons.refresh_rounded, size: 20),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Color(0xFFE2E8F0)),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
              child: Text(
                'Volver',
                style: GoogleFonts.montserrat(
                  color: const Color(0xFF64748B),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  // ── HELPERS ──────────────────────────────────────────────────────────────────

  Widget _buildInfoCard({
    required IconData icon,
    required Color iconColor,
    required Color bgColor,
    required String text,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: iconColor, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.montserrat(
                fontSize: 13,
                color: const Color(0xFF334155),
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PerforatedDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 24,
      child: Row(
        children: [
          const SizedBox(
            width: 12,
            height: 24,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Color(0xFFF8F9FB),
                borderRadius: BorderRadius.only(
                  topRight: Radius.circular(12),
                  bottomRight: Radius.circular(12),
                ),
              ),
            ),
          ),
          Expanded(
            child: CustomPaint(painter: _DashedLinePainter()),
          ),
          const SizedBox(
            width: 12,
            height: 24,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Color(0xFFF8F9FB),
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(12),
                  bottomLeft: Radius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DashedLinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFE2E8F0)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    double x = 0;
    const dashWidth = 6.0;
    const gap = 4.0;
    final y = size.height / 2;

    while (x < size.width) {
      canvas.drawLine(Offset(x, y), Offset(x + dashWidth, y), paint);
      x += dashWidth + gap;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
