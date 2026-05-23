import 'package:dio/dio.dart';
import '../core/api_client.dart';
import '../models/technician.dart';

class FavoritesService {
  final ApiClient _apiClient = ApiClient();

  Future<List<Technician>> getFavorites() async {
    try {
      final response = await _apiClient.dio.get('/favorites');
      final List data = response.data as List;
      return data.map((e) => Technician.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      if (e.response != null) {
        throw Exception('Error cargando favoritos: ${e.response!.statusCode}');
      }
      throw Exception('Error de conexión al cargar favoritos.');
    } catch (e) {
      throw Exception('Error inesperado: $e');
    }
  }

  Future<Technician> addFavorite(String technicianId) async {
    try {
      final response = await _apiClient.dio.post('/favorites/$technicianId');
      return Technician.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      if (e.response?.statusCode == 409) {
        throw Exception('El técnico ya está en tus favoritos.');
      }
      if (e.response?.statusCode == 404) {
        throw Exception('El técnico no existe.');
      }
      throw Exception('Error al agregar favorito.');
    } catch (e) {
      throw Exception('Error inesperado: $e');
    }
  }

  Future<void> removeFavorite(String technicianId) async {
    try {
      await _apiClient.dio.delete('/favorites/$technicianId');
    } on DioException catch (e) {
      if (e.response != null) {
        throw Exception('Error al eliminar favorito: ${e.response!.statusCode}');
      }
      throw Exception('Error de conexión al eliminar favorito.');
    } catch (e) {
      throw Exception('Error inesperado: $e');
    }
  }

  Future<bool> isFavorite(String technicianId) async {
    try {
      final response = await _apiClient.dio.get('/favorites/$technicianId/check');
      final data = response.data as Map<String, dynamic>;
      return data['isFavorite'] == true;
    } on DioException catch (_) {
      return false;
    } catch (_) {
      return false;
    }
  }
}
