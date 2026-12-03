import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show ValueNotifier, kIsWeb;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ApiException implements Exception {
  final String mensaje;
  final int? codigo;
  final bool esRed;
  ApiException(this.mensaje, [this.codigo, this.esRed = false]);
  @override
  String toString() => mensaje;
}

class Usuario {
  final int id;
  final String nombre;
  final String correo;
  final String rol; // administrador | cajero | bodeguero

  Usuario({required this.id, required this.nombre, required this.correo, required this.rol});

  factory Usuario.fromJson(Map<String, dynamic> j) =>
      Usuario(id: j['id_usuario'] as int, nombre: j['nombre'] as String, correo: j['correo'] as String, rol: j['rol'] as String);

  Map<String, dynamic> toJson() => {'id_usuario': id, 'nombre': nombre, 'correo': correo, 'rol': rol};

  bool get esAdmin => rol == 'administrador';
  bool get puedeVender => rol == 'cajero' || esAdmin;
  bool get puedeInventario => rol == 'bodeguero' || esAdmin;
}

/// Cliente de la API PHP. Guarda servidor, token y usuario en el teléfono.
class Api {
  Api._();
  static final Api i = Api._();

  /// Dirección por defecto: el PC en la red wifi (se cambia desde el login).
  /// Servidor público en Wasmer Edge (funciona desde cualquier red con internet).
  static const servidorPorDefecto = 'https://celeste-boutique.wasmer.app';

  /// Las pruebas automáticas la desactivan (no hay red real).
  static bool busquedaAutomatica = true;

  String servidor = servidorPorDefecto;
  String? _token;
  Usuario? usuario;

  /// Se incrementa cuando cambia la dirección del servidor para refrescar pantallas abiertas.
  final ValueNotifier<int> servidorVersion = ValueNotifier<int>(0);
  Future<bool>? _busquedaEnCurso;

  /// Se llama cuando la sesión vence, para volver al login.
  void Function()? alExpirarSesion;

  Future<void> cargar() async {
    final p = await SharedPreferences.getInstance();
    // En la versión web, la API es el mismo sitio desde donde se abrió la página.
    servidor = kIsWeb ? Uri.base.origin : (p.getString('servidor') ?? servidorPorDefecto);
    _token = p.getString('token');
    final u = p.getString('usuario');
    if (_token != null && u != null) usuario = Usuario.fromJson(jsonDecode(u));
  }

  /// Limpia lo que escriba la persona: agrega http:// y el puerto 8000 si faltan,
  /// y quita "/index.php" o barras al final.
  static String normalizar(String url) {
    var s = url.trim().replaceAll(' ', '');
    if (s.isEmpty) return servidorPorDefecto;
    if (!s.startsWith('http://') && !s.startsWith('https://')) s = 'http://$s';
    s = s.replaceAll(RegExp(r'/index\.php.*$'), '');
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    final u = Uri.tryParse(s);
    if (u != null && u.scheme == 'http' && !u.hasPort && (u.path.isEmpty || u.path == '/')) s = '$s:8000';
    return s;
  }

  Future<void> guardarServidor(String url) async {
    servidor = normalizar(url);
    (await SharedPreferences.getInstance()).setString('servidor', servidor);
    servidorVersion.value++;
  }

  /// Prueba el servidor actual y, si no responde, lo busca en la red local.
  /// Evita múltiples escaneos simultáneos si varias pantallas lo solicitan a la vez.
  Future<bool> buscarYConectar({void Function(double avance)? progreso}) {
    if (_busquedaEnCurso != null) return _busquedaEnCurso!;
    final f = () async {
      if (await probar()) return true;
      // Servidor público en internet (Wasmer): sirve desde cualquier red.
      if (servidor != servidorPorDefecto && await probar(servidorPorDefecto)) {
        await guardarServidor(servidorPorDefecto);
        return true;
      }
      return (await buscarServidor(progreso: progreso)) != null;
    }();
    _busquedaEnCurso = f;
    return f.whenComplete(() {
      if (identical(_busquedaEnCurso, f)) _busquedaEnCurso = null;
    });
  }

  Future<String?> ultimoCorreo() async => (await SharedPreferences.getInstance()).getString('ultimo_correo');

  /// Comprueba rápido si hay API en [url] (o en el servidor actual).
  Future<bool> probar([String? url]) async {
    try {
      final base = normalizar(url ?? servidor);
      final r = await http.get(Uri.parse('$base/index.php?r=ping')).timeout(const Duration(seconds: 4));
      return r.statusCode == 200 && r.body.contains('"ok":true');
    } catch (_) {
      return false;
    }
  }

  /// Busca la API en la red local del celular (puerto 8000). Devuelve la URL o null.
  Future<String?> buscarServidor({void Function(double avance)? progreso}) async {
    if (kIsWeb || !busquedaAutomatica) return null;
    final candidatos = <String>[];
    try {
      for (final ni in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
        for (final a in ni.addresses) {
          final p = a.address.split('.');
          if (a.isLoopback || p.length != 4) continue;
          final privada =
              p[0] == '10' ||
              p[0] == '192' && p[1] == '168' ||
              p[0] == '172' && (int.tryParse(p[1]) ?? 0) >= 16 && (int.tryParse(p[1]) ?? 0) <= 31;
          if (!privada) continue;
          // Primero las direcciones típicas (router/hotspot), luego el resto de la red.
          final red = '${p[0]}.${p[1]}.${p[2]}';
          candidatos.addAll(['$red.1', for (var i = 2; i < 255; i++) '$red.$i']);
        }
      }
    } catch (_) {}
    candidatos.add('127.0.0.1'); // al final: solo sirve si la app corre en el mismo PC
    final cliente = HttpClient()..connectionTimeout = const Duration(milliseconds: 700);
    String? hallado;
    try {
      for (var i = 0; i < candidatos.length && hallado == null; i += 64) {
        final lote = candidatos.skip(i).take(64);
        await Future.wait(
          lote.map((ip) async {
            if (hallado != null) return;
            try {
              final req = await cliente.getUrl(Uri.parse('http://$ip:8000/index.php?r=ping'));
              final res = await req.close().timeout(const Duration(seconds: 2));
              final body = await res.transform(utf8.decoder).join();
              if (res.statusCode == 200 && body.contains('Celeste Boutique API')) hallado ??= 'http://$ip:8000';
            } catch (_) {}
          }),
        );
        progreso?.call(((i + 64) / candidatos.length).clamp(0, 1).toDouble());
      }
    } finally {
      cliente.close(force: true);
    }
    if (hallado != null) await guardarServidor(hallado!);
    return hallado;
  }

  bool get conSesion => _token != null && usuario != null;

  Future<Usuario> login(String correo, String password) async {
    final r = await post('auth/login', {'correo': correo, 'password': password}, auth: false);
    _token = r['token'] as String;
    usuario = Usuario.fromJson(r['usuario']);
    final p = await SharedPreferences.getInstance();
    await p.setString('ultimo_correo', correo);
    await p.setString('token', _token!);
    await p.setString('usuario', jsonEncode(usuario!.toJson()));
    return usuario!;
  }

  Future<void> logout() async {
    _token = null;
    usuario = null;
    final p = await SharedPreferences.getInstance();
    await p.remove('token');
    await p.remove('usuario');
  }

  Uri _uri(String ruta, [Map<String, String>? query]) {
    final base = Uri.parse('$servidor/index.php');
    return base.replace(queryParameters: {'r': ruta, ...?query});
  }

  Map<String, String> _headers(bool auth) => {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
    if (auth && _token != null) 'Authorization': 'Bearer $_token',
  };

  Future<dynamic> get(String ruta, [Map<String, String>? query]) => _enviar(() => http.get(_uri(ruta, query), headers: _headers(true)));

  Future<dynamic> post(String ruta, Map<String, dynamic> body, {bool auth = true}) =>
      _enviar(() => http.post(_uri(ruta), headers: _headers(auth), body: jsonEncode(body)));

  Future<dynamic> put(String ruta, Map<String, dynamic> body) =>
      _enviar(() => http.put(_uri(ruta), headers: _headers(true), body: jsonEncode(body)));

  /// Sube la foto de un producto (multipart, campo "foto").
  Future<dynamic> subirFoto(int idProducto, List<int> bytes, String nombreArchivo) => _enviar(() async {
    final req = http.MultipartRequest('POST', _uri('productos/$idProducto/foto'))
      ..headers.addAll({'Accept': 'application/json', if (_token != null) 'Authorization': 'Bearer $_token'})
      ..files.add(http.MultipartFile.fromBytes('foto', bytes, filename: nombreArchivo));
    return http.Response.fromStream(await req.send());
  }, segundos: 60);

  Future<dynamic> delete(String ruta) => _enviar(() => http.delete(_uri(ruta), headers: _headers(true)));

  String _etiquetaServidor() {
    final u = Uri.tryParse(servidor);
    if (u == null || u.host.isEmpty) return servidor;
    return u.hasPort ? '${u.host}:${u.port}' : u.host;
  }

  Future<dynamic> _enviar(Future<http.Response> Function() fn, {int segundos = 10}) async {
    http.Response res;
    try {
      res = await fn().timeout(Duration(seconds: segundos));
    } on TimeoutException {
      throw ApiException(
        'El servidor (${_etiquetaServidor()}) tardó demasiado en responder. Revisa tu wifi o la dirección configurada.',
        null,
        true,
      );
    } on SocketException catch (e) {
      final m = '${e.osError?.message ?? e.message}'.toLowerCase();
      if (m.contains('refused') || m.contains('rechaz')) {
        throw ApiException(
          kIsWeb
              ? 'El sistema no está disponible en este momento.'
              : 'No hay respuesta en ${_etiquetaServidor()}. Verifica que el sistema esté encendido en el PC o busca/cambia la IP.',
          null,
          true,
        );
      }
      if (m.contains('unreachable') || m.contains('no route') || m.contains('inalcanzable')) {
        throw ApiException('No hay conexión con ${_etiquetaServidor()}. Revisa que estés en la wifi de la tienda.', null, true);
      }
      if (m.contains('lookup') || m.contains('host')) {
        throw ApiException('No se pudo resolver ${_etiquetaServidor()}. Revisa tu wifi o la IP configurada.', null, true);
      }
      throw ApiException('No hay conexión con el sistema (${_etiquetaServidor()}). Revisa tu wifi e inténtalo de nuevo.', null, true);
    } catch (_) {
      throw ApiException('No hay conexión con el sistema. Revisa tu wifi e inténtalo de nuevo.', null, true);
    }
    dynamic data;
    try {
      data = jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      throw ApiException('Respuesta inesperada del servidor (${_etiquetaServidor()}). Inténtalo de nuevo.', res.statusCode, true);
    }
    if (res.statusCode >= 400) {
      final msg = data is Map && data['error'] != null ? data['error'].toString() : 'Error ${res.statusCode}';
      if (res.statusCode == 401 && _token != null) {
        await logout();
        alExpirarSesion?.call();
      }
      throw ApiException(msg, res.statusCode);
    }
    return data;
  }
}
