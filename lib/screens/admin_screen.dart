import 'package:flutter/material.dart';

import '../util.dart';
import 'admin_catalogos_screen.dart';
import 'admin_usuarios_screen.dart';
import 'movimientos_screen.dart';
import 'reportes_screen.dart';

/// Menú del administrador: reportes, usuarios, categorías, proveedores, movimientos.
class AdminScreen extends StatelessWidget {
  const AdminScreen({super.key});

  void _abrir(BuildContext context, String titulo, Widget pantalla) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(appBar: barra(Text(titulo)), body: pantalla),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = [
      ('Reportes', 'Ventas, ingresos, más vendidos, por cajero', Icons.bar_chart, const ReportesScreen()),
      ('Usuarios', 'Crear, editar roles, activar o desactivar', Icons.people_outline, const UsuariosScreen()),
      ('Categorías', 'Categorías de productos', Icons.category_outlined, const CategoriasScreen()),
      ('Proveedores', 'Datos de contacto y estado', Icons.local_shipping_outlined, const ProveedoresScreen()),
      ('Movimientos de inventario', 'Entradas, pérdidas, mermas y ajustes', Icons.swap_vert, const MovimientosScreen()),
    ];
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        for (final it in items)
          Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: Marca.grisAzul,
                child: Icon(it.$3, color: Marca.azul),
              ),
              title: Text(it.$1, style: const TextStyle(fontWeight: FontWeight.w500)),
              subtitle: Text(it.$2),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _abrir(context, it.$1, it.$4),
            ),
          ),
      ],
    );
  }
}
