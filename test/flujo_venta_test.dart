import 'dart:convert';

import 'package:celeste_boutique/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:celeste_boutique/api.dart';
import 'package:celeste_boutique/util.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Servidor falso que imita la API PHP para probar el flujo de venta.
http.Client servidorFalso(List<String> llamadas) {
  var stock = 3;
  return MockClient((req) async {
    final r = req.url.queryParameters['r']!;
    llamadas.add('${req.method} $r');
    dynamic body;
    switch (r) {
      case 'auth/login':
        body = {
          'token': 'tok',
          'usuario': {'id_usuario': 2, 'nombre': 'Cajera Prueba', 'correo': 'c@p.com', 'rol': 'cajero'}
        };
      case 'resumen':
        body = {'ventas_hoy': 0, 'total_hoy': 0, 'stock_critico': 1, 'productos': 1, 'stock_minimo': 5};
      case 'inventario/stock-bajo':
        body = [];
      case 'productos':
        body = [
          {'id_producto': 1, 'nombre': 'Blusa lino blanca', 'precio': 89000.0, 'stock': stock, 'categoria': 'Blusas'}
        ];
      case 'ventas':
        if (req.method == 'POST') {
          final items = jsonDecode(req.body)['items'] as List;
          stock -= items.first['cantidad'] as int;
          body = {'ok': true, 'id_venta': 7};
        } else {
          body = [];
        }
      case 'ventas/7':
        body = {
          'id_venta': 7, 'cliente_nombre': 'Ana', 'total': 178000.0, 'estado': 'completada',
          'created_at': '2026-12-01 19:40', 'cajero': 'Cajera Prueba',
          'detalle': [
            {'cantidad': 2, 'producto': 'Blusa lino blanca', 'subtotal': 178000.0}
          ]
        };
      default:
        return http.Response(jsonEncode({'error': 'ruta $r'}), 404);
    }
    return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
  });
}

void main() {
  setUp(() {
    animacionesContinuas = false;
    Api.busquedaAutomatica = false;
  });
  testWidgets('Cajero: login, agrega al carrito, registra venta y ve el recibo', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final llamadas = <String>[];
    await http.runWithClient(() async {
      await tester.pumpWidget(const CelesteApp());
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextFormField, 'Correo'), 'c@p.com');
      await tester.enterText(find.widgetWithText(TextFormField, 'Contraseña'), 'x');
      await tester.tap(find.text('Ingresar'));
      await tester.pumpAndSettle();
      expect(find.text('Cajera'), findsOneWidget);

      await tester.tap(find.text('Vender'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Blusa lino blanca'));
      await tester.tap(find.text('Blusa lino blanca'));
      await tester.pumpAndSettle();
      expect(find.textContaining('2 und'), findsOneWidget);

      await tester.tap(find.textContaining('Ver carrito'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Cliente (opcional)'), 'Ana');
      await tester.tap(find.text('Registrar venta'));
      await tester.pumpAndSettle();

      expect(find.text('Recibo #7'), findsOneWidget);
      expect(find.text('2 × Blusa lino blanca'), findsOneWidget);
      expect(llamadas, contains('POST ventas'));

      // Cierra temporizadores de auto-recarga.
      await tester.pumpWidget(const SizedBox());
    }, () => servidorFalso(llamadas));
  });
}
