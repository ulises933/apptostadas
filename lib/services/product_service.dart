import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/product.dart';
import 'auth_service.dart';

class ProductService {
  static const String _baseUrl =
      'https://admin.reparto.s21sistemas.com.mx/api/index.php';

  static List<Product> _cache = [];
  static List<Map<String, dynamic>> _lotesCache = [];

  static Future<List<Product>> fetchAllProducts() async {
    final uri = Uri.parse('$_baseUrl?action=productos.listar');
    final res = await http.get(uri);
    if (res.statusCode != 200) return _cache;
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    if (json['status'] != 'success') return _cache;
    final data = (json['data'] as List).cast<Map<String, dynamic>>();
    _cache = data
        .map((p) => Product(
              id: (p['id'] ?? '').toString(),
              name: (p['nombre'] ?? p['codigo'] ?? '').toString(),
              description: (p['nombre'] ?? '').toString(),
              price:
                  double.tryParse((p['precio_venta'] ?? '0').toString()) ?? 0.0,
              image: 'assets/images/tostada_clasica.jpg',
              category: 'Tostadas',
              isAvailable: true,
              ingredients: const [],
            ))
        .toList();
    return _cache;
  }

  static Future<List<Product>> getAllProducts() async {
    if (_cache.isEmpty) {
      await fetchAllProducts();
    }
    return _cache;
  }

  static Future<List<Map<String, dynamic>>> fetchLotesDisponibles() async {
    final user = AuthService.currentUser;
    if (user == null) {
      print('🔍 [STOCK DEBUG] No hay usuario autenticado');
      return [];
    }

    final uri = Uri.parse('$_baseUrl?action=lotes.disponibles');
    print('🔍 [STOCK DEBUG] Llamando API: $uri');

    final res = await http.get(uri);
    print('🔍 [STOCK DEBUG] Respuesta del API: ${res.statusCode}');
    print('🔍 [STOCK DEBUG] Body: ${res.body}');

    if (res.statusCode != 200) {
      print(
          '🔍 [STOCK DEBUG] Error en API, usando cache: ${_lotesCache.length} lotes');
      return _lotesCache;
    }

    final json = jsonDecode(res.body) as Map<String, dynamic>;
    if (json['status'] != 'success') {
      print('🔍 [STOCK DEBUG] API retornó error: ${json['message']}');
      return _lotesCache;
    }

    _lotesCache = (json['data'] as List).cast<Map<String, dynamic>>();
    print(
        '🔍 [STOCK DEBUG] Lotes cargados exitosamente: ${_lotesCache.length}');
    return _lotesCache;
  }

  static List<Map<String, dynamic>> getLotesForProduct(String productId) {
    return _lotesCache
        .where((lote) => lote['id_producto'].toString() == productId)
        .toList();
  }

  static Product? getProductById(String id) {
    try {
      return _cache.firstWhere((product) => product.id == id);
    } catch (e) {
      return null;
    }
  }

  static void updateProductAvailability(String productId, bool isAvailable) {
    final productIndex = _cache.indexWhere(
      (product) => product.id == productId,
    );
    if (productIndex != -1) {
      _cache[productIndex] = _cache[productIndex].copyWith(
        isAvailable: isAvailable,
      );
    }
  }
}
