import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/user.dart';

class AuthService {
  static const String _baseUrl =
      'https://admin.reparto.s21sistemas.com.mx/api/index.php';

  static User? _currentUser;
  static User? get currentUser => _currentUser;

  static Future<bool> login(String emailOrUsuario, String password) async {
    // Usuario dummy para aperturador (solo para pruebas)
    if (emailOrUsuario == 'alanpruebas2' && password == 'admindev') {
      _currentUser = User(
        id: 'aperturador_test',
        name: 'Alan Pruebas - Aperturador',
        email: 'alanpruebas2@test.com',
        role: UserRole.aperturador,
        avatar: '🏪',
      );
      return true;
    }

    final uri = Uri.parse('$_baseUrl?action=auth.login');
    final isEmail = emailOrUsuario.contains('@');
    final payload = <String, dynamic>{
      (isEmail ? 'email' : 'usuario'): emailOrUsuario.trim(),
      'password': password,
    };
    final res = await http.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(payload),
    );

    if (res.statusCode != 200) {
      try {
        final err = jsonDecode(res.body);
        throw Exception(err['message'] ?? 'Error de autenticación');
      } catch (_) {
        throw Exception('Error de autenticación (${res.statusCode})');
      }
    }

    final json = jsonDecode(res.body) as Map<String, dynamic>;
    if (json['status'] != 'success') {
      throw Exception(json['message'] ?? 'Error de autenticación');
    }
    final data = (json['data'] as Map<String, dynamic>);

    final roleStr = (data['role'] as String?) ?? 'vendedor';
    final userRole =
        roleStr == 'aperturador' ? UserRole.aperturador : UserRole.vendedor;

    // Ya no bloqueamos el aperturador
    // if (userRole != UserRole.vendedor) {
    //   throw Exception('Acceso restringido. Solo perfil Vendedor por ahora.');
    // }

    _currentUser = User(
      id: (data['id'] ?? '').toString(),
      name: (data['nombre'] ?? data['usuario'] ?? 'Usuario').toString(),
      email: (data['email'] ?? '').toString(),
      role: userRole,
      avatar: userRole == UserRole.aperturador ? '🏪' : '🧑‍💼',
    );
    return true;
  }

  static void logout() {
    _currentUser = null;
  }
}
