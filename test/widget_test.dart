import 'package:celeste_boutique/screens/login_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:celeste_boutique/api.dart';
import 'package:celeste_boutique/util.dart';

void main() {
  setUp(() {
    animacionesContinuas = false;
    Api.busquedaAutomatica = false;
  });
  testWidgets('Login muestra campos de correo y contraseña', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Celeste Boutique'), findsOneWidget);
    expect(find.text('Correo'), findsOneWidget);
    expect(find.text('Contraseña'), findsOneWidget);
    expect(find.text('Ingresar'), findsOneWidget);
  });
}
