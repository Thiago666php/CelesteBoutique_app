import 'package:flutter/material.dart';

import '../api.dart';
import '../util.dart';

class MovimientosScreen extends StatefulWidget {
  const MovimientosScreen({super.key});

  @override
  State<MovimientosScreen> createState() => _MovimientosScreenState();
}

class _MovimientosScreenState extends State<MovimientosScreen> with AutoRefresco {
  List _movs = [];
  String? _error;
  bool _cargando = false;
  String _tipo = '';

  static const _tipos = {'': 'Todos', 'entrada': 'Entradas', 'salida': 'Salidas', 'ajuste': 'Ajustes'};

  @override
  Future<void> refrescar() async {
    setState(() => _cargando = true);
    try {
      final r = await Api.i.get('inventario/movimientos', {if (_tipo.isNotEmpty) 'tipo': _tipo});
      if (mounted) {
        setState(() {
          _movs = r as List;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDe(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              for (final t in _tipos.entries) ...[
                ChoiceChip(
                  label: Text(t.value),
                  selected: _tipo == t.key,
                  onSelected: (_) {
                    setState(() => _tipo = t.key);
                    refrescar();
                  },
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        Expanded(
          child: Estado(
            cargando: _cargando,
            error: _error,
            vacio: _movs.isEmpty,
            textoVacio: 'No hay movimientos',
            onReintentar: refrescar,
            child: RefreshIndicator(
              onRefresh: refrescar,
              child: ListView.builder(
                itemCount: _movs.length,
                itemBuilder: (_, i) {
                  final m = _movs[i];
                  final cambio = (m['cambio'] ?? m['cantidad']) as int;
                  final suma = cambio >= 0;
                  return Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: suma ? Colors.green.shade50 : Colors.orange.shade50,
                        child: Icon(suma ? Icons.arrow_downward : Icons.arrow_upward, color: suma ? Colors.green : Colors.orange, size: 20),
                      ),
                      title: Text(m['producto']),
                      subtitle: Text(
                        [
                          _tipos[m['tipo']] ?? m['tipo'],
                          m['fecha'],
                          if (m['stock_anterior'] != null) 'stock ${m['stock_anterior']} → ${m['stock_nuevo']}',
                          m['usuario'],
                          if (m['proveedor'] != null) m['proveedor'],
                          if ((m['motivo'] ?? '').toString().isNotEmpty) m['motivo'],
                        ].join(' · '),
                      ),
                      trailing: Text(
                        '${suma ? '+' : '−'}${cambio.abs()}',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: suma ? Colors.green : Colors.orange.shade800),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}
