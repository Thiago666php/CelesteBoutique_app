import 'package:flutter/material.dart';

import '../api.dart';
import '../util.dart';

class InicioScreen extends StatefulWidget {
  const InicioScreen({super.key});

  @override
  State<InicioScreen> createState() => _InicioScreenState();
}

class _InicioScreenState extends State<InicioScreen> with AutoRefresco {
  Map<String, dynamic>? _resumen;
  List _criticos = [];
  String? _error;
  bool _cargando = false;

  @override
  Future<void> refrescar() async {
    setState(() => _cargando = true);
    try {
      final r = await Api.i.get('resumen');
      final c = await Api.i.get('inventario/stock-bajo');
      if (!mounted) return;
      setState(() {
        _resumen = Map<String, dynamic>.from(r);
        _criticos = c as List;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDe(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  String _saludo() {
    final h = DateTime.now().hour;
    return h < 12 ? 'Buenos días' : (h < 19 ? 'Buenas tardes' : 'Buenas noches');
  }

  @override
  Widget build(BuildContext context) {
    final u = Api.i.usuario!;
    final r = _resumen;
    return Estado(
      cargando: _cargando,
      error: _error,
      vacio: r == null,
      onReintentar: refrescar,
      child: RefreshIndicator(
        onRefresh: refrescar,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
          children: [
            Aparecer(
              child: Container(
                margin: const EdgeInsets.all(5),
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFE3ECF0)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_saludo(), style: const TextStyle(color: Colors.grey)),
                          Text(
                            u.nombre.split(' ').first,
                            style: const TextStyle(fontSize: 24, color: Marca.azul, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              _Pulso(),
                              const SizedBox(width: 6),
                              const Text('En vivo · se actualiza solo', style: TextStyle(fontSize: 12, color: Colors.grey)),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Image.asset('assets/icono.png', height: 56),
                  ],
                ),
              ),
            ),
            if (r != null) ...[
              Row(
                children: [
                  Expanded(
                    child: TarjetaKpi(
                      indice: 1,
                      titulo: u.rol == 'cajero' ? 'Mis ventas hoy' : 'Ventas hoy',
                      valor: numero(r['ventas_hoy']),
                      formato: entero,
                      icono: Icons.shopping_bag_outlined,
                      colores: const [Marca.azul, Color(0xFF3C6189)],
                    ),
                  ),
                  Expanded(
                    child: TarjetaKpi(
                      indice: 2,
                      titulo: 'Total hoy',
                      valor: numero(r['total_hoy']),
                      formato: pesosAnim,
                      icono: Icons.payments_outlined,
                      colores: const [Color(0xFF2E7D6B), Color(0xFF5DB59B)],
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Expanded(
                    child: TarjetaKpi(
                      indice: 3,
                      titulo: 'Productos activos',
                      valor: numero(r['productos']),
                      formato: entero,
                      icono: Icons.checkroom,
                      colores: const [Color(0xFF5B8FA8), Marca.celeste],
                    ),
                  ),
                  Expanded(
                    child: TarjetaKpi(
                      indice: 4,
                      titulo: 'Stock crítico (≤ ${r['stock_minimo']})',
                      valor: numero(r['stock_critico']),
                      formato: entero,
                      icono: Icons.warning_amber_rounded,
                      colores: const [Color(0xFFD9822B), Color(0xFFF2B263)],
                    ),
                  ),
                ],
              ),
            ],
            const Padding(
              padding: EdgeInsets.fromLTRB(10, 18, 8, 6),
              child: Text(
                'Stock crítico',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16, color: Marca.azul),
              ),
            ),
            if (_criticos.isEmpty)
              const Padding(
                padding: EdgeInsets.all(10),
                child: Text('Todo en orden 👌', style: TextStyle(color: Colors.grey)),
              ),
            for (final (i, p) in _criticos.indexed)
              Aparecer(
                indice: i + 4,
                child: Card(
                  child: ListTile(
                    leading: FotoProducto(p['imagen_url'], tam: 44),
                    title: Text(p['nombre']),
                    subtitle: Text(p['categoria'] ?? ''),
                    trailing: EtiquetaStock(p['stock'] as int, minimo: (r?['stock_minimo'] ?? 5) as int),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Punto verde que late (indica datos en vivo).
class _Pulso extends StatefulWidget {
  @override
  State<_Pulso> createState() => _PulsoState();
}

class _PulsoState extends State<_Pulso> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200), value: 1);

  @override
  void initState() {
    super.initState();
    if (animacionesContinuas) _c.repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: Tween(begin: .35, end: 1.0).animate(_c),
    child: Container(
      width: 8,
      height: 8,
      decoration: const BoxDecoration(color: Colors.green, shape: BoxShape.circle),
    ),
  );
}
