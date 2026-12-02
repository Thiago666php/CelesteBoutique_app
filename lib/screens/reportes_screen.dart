import 'package:flutter/material.dart';

import '../api.dart';
import '../util.dart';

class ReportesScreen extends StatefulWidget {
  const ReportesScreen({super.key});

  @override
  State<ReportesScreen> createState() => _ReportesScreenState();
}

class _ReportesScreenState extends State<ReportesScreen> with AutoRefresco {
  Map<String, dynamic>? _r;
  String? _error;
  bool _cargando = false;
  int _dias = 30; // 1 = hoy

  @override
  Duration get intervalo => const Duration(seconds: 60);

  String _fecha(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Future<void> refrescar() async {
    setState(() => _cargando = true);
    final hoy = DateTime.now();
    try {
      final r = await Api.i.get('admin/reportes', {'desde': _fecha(hoy.subtract(Duration(days: _dias - 1))), 'hasta': _fecha(hoy)});
      if (mounted) {
        setState(() {
          _r = Map<String, dynamic>.from(r);
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDe(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Widget _kpi(String titulo, String valor, IconData icono, Color color) => SizedBox(
    width: 170,
    child: Card(
      margin: const EdgeInsets.all(4),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icono, color: color, size: 20),
            const SizedBox(height: 6),
            FittedBox(
              child: Text(
                valor,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Marca.azul),
              ),
            ),
            Text(titulo, style: const TextStyle(fontSize: 12, color: Colors.grey)),
          ],
        ),
      ),
    ),
  );

  Widget _seccion(String titulo, Widget child) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: const TextStyle(fontWeight: FontWeight.w600, color: Marca.azul),
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    ),
  );

  /// Barras horizontales simples: etiqueta, barra proporcional y valor.
  Widget _barras(List filas, String etiqueta, String Function(Map) valor, num Function(Map) medida) {
    if (filas.isEmpty) return const Text('Sin ventas en este periodo', style: TextStyle(color: Colors.grey));
    final max = filas.map((f) => medida(f as Map)).fold<num>(0, (a, b) => b > a ? b : a);
    return Column(
      children: [
        for (final f in filas)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                SizedBox(
                  width: 110,
                  child: Text('${f[etiqueta]}', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (_, c) => Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        height: 14,
                        width: max == 0 ? 0 : c.maxWidth * (medida(f) / max),
                        decoration: BoxDecoration(color: Marca.celeste, borderRadius: BorderRadius.circular(3)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 92,
                  child: Text(valor(f), textAlign: TextAlign.right, style: const TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    final k = r?['kpis'] as Map?;
    return Estado(
      cargando: _cargando,
      error: _error,
      vacio: r == null,
      onReintentar: refrescar,
      child: r == null
          ? const SizedBox()
          : RefreshIndicator(
              onRefresh: refrescar,
              child: ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        for (final p in const [(1, 'Hoy'), (7, '7 días'), (30, '30 días'), (90, '90 días')]) ...[
                          ChoiceChip(
                            label: Text(p.$2),
                            selected: _dias == p.$1,
                            onSelected: (_) {
                              setState(() => _dias = p.$1);
                              refrescar();
                            },
                          ),
                          const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      children: [
                        _kpi('Ingresos', pesos(numero(k!['ingresos'])), Icons.attach_money, Colors.green),
                        _kpi('Ventas', '${k['ventas']}', Icons.shopping_bag_outlined, Marca.azul),
                        _kpi('Ticket promedio', pesos(numero(k['ticket_promedio'])), Icons.receipt_outlined, Marca.celeste),
                        _kpi('Devoluciones', '${k['devoluciones']} · ${pesos(numero(k['monto_devuelto']))}', Icons.undo, Colors.red),
                        _kpi('Valor inventario', pesos(numero(k['valor_inventario'])), Icons.inventory_2_outlined, Marca.azul),
                        _kpi('Stock crítico', '${k['stock_critico']} de ${k['productos']}', Icons.warning_amber, Colors.orange),
                        _kpi('Usuarios activos', '${k['usuarios']}', Icons.people_outline, Marca.celeste),
                        _kpi('Proveedores activos', '${k['proveedores']}', Icons.local_shipping_outlined, Marca.celeste),
                      ],
                    ),
                  ),
                  if (_dias > 1)
                    _seccion(
                      'Ingresos por día',
                      _barras(
                        (r['ventas_por_dia'] as List).reversed.toList(),
                        'dia',
                        (f) => '${pesos(numero(f['total']))} (${f['ventas']})',
                        (f) => numero(f['total']),
                      ),
                    ),
                  _seccion(
                    'Más vendidos (unidades)',
                    _barras(
                      r['top_productos'] as List,
                      'nombre',
                      (f) => '${f['unidades']} · ${pesos(numero(f['total']))}',
                      (f) => numero(f['unidades']),
                    ),
                  ),
                  _seccion(
                    'Ventas por categoría',
                    _barras(r['por_categoria'] as List, 'nombre', (f) => pesos(numero(f['total'])), (f) => numero(f['total'])),
                  ),
                  _seccion(
                    'Ventas por cajero',
                    _barras(
                      r['por_cajero'] as List,
                      'nombre',
                      (f) => '${pesos(numero(f['total']))} (${f['ventas']})',
                      (f) => numero(f['total']),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
