import 'dart:convert';

import 'package:celeste_boutique/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:celeste_boutique/api.dart';
import 'package:celeste_boutique/util.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Client servidorAdmin(List<String> llamadas) => MockClient((req) async {
      final r = req.url.queryParameters['r']!;
      llamadas.add('${req.method} $r${req.body.isEmpty ? '' : ' ${req.body}'}');
      final body = switch (r) {
        'auth/login' => {
            'token': 't',
            'usuario': {'id_usuario': 1, 'nombre': 'Admin Prueba', 'correo': 'a@p.com', 'rol': 'administrador'}
          },
        'resumen' => {'ventas_hoy': 1, 'total_hoy': 178000, 'stock_critico': 0, 'productos': 5, 'stock_minimo': 5},
        'inventario/stock-bajo' || 'productos' || 'ventas' || 'categorias' || 'proveedores' => [],
        'admin/reportes' => {
            'kpis': {
              'ventas': 3, 'ingresos': 450000, 'ticket_promedio': 150000, 'devoluciones': 1, 'monto_devuelto': 89000,
              'valor_inventario': 4000000, 'productos': 5, 'stock_critico': 2, 'usuarios': 3, 'proveedores': 2
            },
            'ventas_por_dia': [
              {'dia': '2026-12-01', 'ventas': 3, 'total': 450000}
            ],
            'top_productos': [
              {'nombre': 'Jean mom fit', 'unidades': 4, 'total': 516000}
            ],
            'por_categoria': [],
            'por_cajero': [
              {'nombre': 'Cajera Prueba', 'ventas': 3, 'total': 450000}
            ],
          },
        'admin/usuarios' => req.method == 'GET'
            ? [
                {'id_usuario': 1, 'nombre': 'Admin Prueba', 'correo': 'a@p.com', 'rol': 'administrador', 'activo': 1},
                {'id_usuario': 2, 'nombre': 'Cajera Prueba', 'correo': 'c@p.com', 'rol': 'cajero', 'activo': 1},
              ]
            : {'ok': true},
        'admin/usuarios/2' => {'ok': true},
        _ => null,
      };
      if (body == null) return http.Response(jsonEncode({'error': 'ruta $r'}), 404);
      return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
    });

void main() {
  setUp(() {
    animacionesContinuas = false;
    Api.busquedaAutomatica = false;
  });
  testWidgets('Admin: ve reportes y desactiva un usuario', (tester) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final llamadas = <String>[];
    await http.runWithClient(() async {
      await tester.pumpWidget(const CelesteApp());
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, 'Correo'), 'a@p.com');
      await tester.enterText(find.widgetWithText(TextFormField, 'Contraseña'), 'x');
      await tester.tap(find.text('Ingresar'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(NavigationDestination, 'Admin'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reportes'));
      await tester.pumpAndSettle();
      expect(find.textContaining('450.000'), findsWidgets);
      expect(find.text('Jean mom fit'), findsOneWidget);

      navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Usuarios'));
      await tester.pumpAndSettle();
      expect(find.text('Admin Prueba (tú)'), findsOneWidget);
      await tester.tap(find.byType(Switch)); // solo la cajera tiene switch
      await tester.pumpAndSettle();
      await tester.tap(find.text('Desactivar'));
      await tester.pumpAndSettle();
      expect(llamadas, contains('PUT admin/usuarios/2 {"activo":0}'));

      await tester.pumpWidget(const SizedBox());
    }, () => servidorAdmin(llamadas));
  });
}
