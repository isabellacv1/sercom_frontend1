import 'package:flutter/foundation.dart';
import '../models/technician.dart';
import '../services/favorites_service.dart';

class FavoritesProvider extends ChangeNotifier {
  final FavoritesService _service = FavoritesService();

  List<Technician> _favorites = [];
  bool _isLoading = false;
  String? _error;

  List<Technician> get favorites => List.unmodifiable(_favorites);
  bool get isLoading => _isLoading;
  bool get isEmpty => _favorites.isEmpty;
  String? get error => _error;

  Future<void> init() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _favorites = await _service.getFavorites();
    } catch (e) {
      _error = e.toString();
      _favorites = [];
    }

    _isLoading = false;
    notifyListeners();
  }

  bool isFavorite(String technicianId) {
    return _favorites.any((t) => t.id == technicianId);
  }

  /// Optimistically toggles the favorite state and syncs with the backend.
  /// Returns `true` if the technician is now a favorite.
  Future<bool> toggleFavorite(Technician technician) async {
    final wasAlreadyFavorite = isFavorite(technician.id);

    // Optimistic update
    if (wasAlreadyFavorite) {
      _favorites = _favorites.where((t) => t.id != technician.id).toList();
    } else {
      _favorites = [technician, ..._favorites];
    }
    notifyListeners();

    try {
      if (wasAlreadyFavorite) {
        await _service.removeFavorite(technician.id);
        return false;
      } else {
        final added = await _service.addFavorite(technician.id);
        // Replace the optimistic entry with the server-confirmed one
        _favorites = _favorites.map((t) => t.id == added.id ? added : t).toList();
        notifyListeners();
        return true;
      }
    } catch (_) {
      // Rollback optimistic update on error
      if (wasAlreadyFavorite) {
        _favorites = [technician, ..._favorites];
      } else {
        _favorites = _favorites.where((t) => t.id != technician.id).toList();
      }
      notifyListeners();
      rethrow;
    }
  }
}
