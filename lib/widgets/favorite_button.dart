import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/technician.dart';
import '../providers/favorites_provider.dart';

/// Botón de favorito (corazón) animado y reutilizable.
/// Se puede usar en tarjetas de trabajadores y en el perfil del técnico.
///
/// Parámetros:
///   [technician] — el técnico que se va a marcar/desmarcar.
///   [size]       — tamaño del ícono (default 22).
///   [padding]    — padding interno del botón (default 8).
///   [showBg]     — si envuelve el ícono en un círculo blanco (default true).
class FavoriteButton extends StatefulWidget {
  final Technician technician;
  final double size;
  final double padding;
  final bool showBg;

  const FavoriteButton({
    Key? key,
    required this.technician,
    this.size = 22,
    this.padding = 8,
    this.showBg = true,
  }) : super(key: key);

  @override
  State<FavoriteButton> createState() => _FavoriteButtonState();
}

class _FavoriteButtonState extends State<FavoriteButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnim;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
      lowerBound: 0.0,
      upperBound: 0.3,
    );
    _scaleAnim = Tween<double>(begin: 1.0, end: 1.35).animate(
      CurvedAnimation(parent: _controller, curve: Curves.elasticOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _handleTap() async {
    _controller.forward().then((_) => _controller.reverse());

    final provider = context.read<FavoritesProvider>();

    try {
      final added = await provider.toggleFavorite(widget.technician);

      if (!mounted) return;
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(
                added ? Icons.favorite : Icons.favorite_border,
                color: Colors.white,
                size: 18,
              ),
              const SizedBox(width: 10),
              Text(
                added
                    ? '${widget.technician.name} agregado a favoritos'
                    : 'Eliminado de favoritos',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ),
          backgroundColor:
              added ? const Color(0xFF2563EB) : const Color(0xFF64748B),
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('No se pudo actualizar favoritos. Intenta de nuevo.'),
          backgroundColor: const Color(0xFFEF4444),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isFav = context.select<FavoritesProvider, bool>(
      (p) => p.isFavorite(widget.technician.id),
    );

    final icon = AnimatedBuilder(
      animation: _scaleAnim,
      builder: (_, child) => Transform.scale(
        scale: _scaleAnim.value,
        child: child,
      ),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        transitionBuilder: (child, anim) =>
            ScaleTransition(scale: anim, child: child),
        child: Icon(
          isFav ? Icons.favorite : Icons.favorite_border,
          key: ValueKey(isFav),
          size: widget.size,
          color: isFav ? const Color(0xFFEF4444) : const Color(0xFF94A3B8),
        ),
      ),
    );

    if (!widget.showBg) {
      return GestureDetector(onTap: _handleTap, child: icon);
    }

    return GestureDetector(
      onTap: _handleTap,
      child: Container(
        padding: EdgeInsets.all(widget.padding),
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          boxShadow: const [
            BoxShadow(
              color: Color(0x14000000),
              blurRadius: 8,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: icon,
      ),
    );
  }
}