import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../api.dart';
import '../util.dart';
import 'admin_screen.dart';
import 'historial_screen.dart';
import 'inicio_screen.dart';
import 'inventario_screen.dart';
import 'login_screen.dart';
import 'movimientos_screen.dart';
import 'venta_screen.dart';

class _Pestana {
  final String titulo;
  final IconData icono;
  final Widget pantalla;
  _Pestana(this.titulo, this.icono, this.pantalla);
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _fade = AnimationController(vsync: this, duration: const Duration(milliseconds: 300), value: 1);

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  int _indice = 0;
  late final List<_Pestana> _pestanas;

  @override
  void initState() {
    super.initState();
    final u = Api.i.usuario!;
    _pestanas = [
      _Pestana('Inicio', Icons.home_outlined, const InicioScreen()),
      if (u.puedeVender) _Pestana('Vender', Icons.point_of_sale, const VentaScreen()),
      if (u.puedeVender) _Pestana('Ventas', Icons.receipt_long_outlined, const HistorialScreen()),
      if (u.puedeInventario) _Pestana('Inventario', Icons.inventory_2_outlined, const InventarioScreen()),
      if (u.puedeInventario && !u.esAdmin) _Pestana('Movimientos', Icons.swap_vert, const MovimientosScreen()),
      if (u.esAdmin) _Pestana('Admin', Icons.admin_panel_settings_outlined, const AdminScreen()),
    ];
    if (!kIsWeb && Api.busquedaAutomatica) _verificarServidor();
  }

  /// Si la IP guardada dejó de responder (p. ej. cambió en el Wi-Fi), intenta
  /// encontrar el servidor automáticamente al abrir la app con sesión guardada.
  Future<void> _verificarServidor() async {
    if (await Api.i.probar()) return;
    final anterior = Api.i.servidor;
    final ok = await Api.i.buscarYConectar();
    if (ok && mounted && Api.i.servidor != anterior) {
      avisar(context, 'Servidor reconectado en ${Api.i.servidor}');
    }
  }

  Future<void> _salir() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cerrar sesión'),
        content: const Text('¿Seguro que quieres salir?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Salir')),
        ],
      ),
    );
    if (ok != true) return;
    await Api.i.logout();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const LoginScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final u = Api.i.usuario!;
    final p = _pestanas[_indice];
    return Scaffold(
      appBar: barra(
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
              child: Image.asset('assets/icono.png', height: 26),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                transitionBuilder: (c, a) => FadeTransition(
                  opacity: a,
                  child: SlideTransition(
                    position: Tween(begin: const Offset(0, .3), end: Offset.zero).animate(a),
                    child: c,
                  ),
                ),
                child: Text(p.titulo, key: ValueKey(p.titulo), overflow: TextOverflow.ellipsis),
              ),
            ),
          ],
        ),
        acciones: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(u.nombre, style: const TextStyle(fontSize: 13, color: Colors.white)),
                  Text(u.rol, style: TextStyle(fontSize: 11, color: Colors.white.withValues(alpha: .75))),
                ],
              ),
            ),
          ),
          if (!kIsWeb)
            IconButton(
              onPressed: () => mostrarConfiguracionServidor(context),
              icon: const Icon(Icons.dns_outlined),
              tooltip: 'Servidor',
            ),
          IconButton(onPressed: _salir, icon: const Icon(Icons.logout), tooltip: 'Cerrar sesión'),
        ],
      ),
      body: FadeTransition(
        opacity: CurvedAnimation(parent: _fade, curve: Curves.easeOut),
        child: IndexedStack(index: _indice, children: [for (final t in _pestanas) t.pantalla]),
      ),
      bottomNavigationBar: _pestanas.length < 2
          ? null
          : NavigationBar(
              selectedIndex: _indice,
              onDestinationSelected: (i) {
                if (i == _indice) return;
                setState(() => _indice = i);
                _fade.forward(from: 0);
              },
              destinations: [
                for (final t in _pestanas)
                  NavigationDestination(
                    icon: Icon(t.icono, color: Marca.azul.withValues(alpha: .7)),
                    selectedIcon: Icon(t.icono, color: Marca.azul),
                    label: t.titulo,
                  ),
              ],
            ),
    );
  }
}
