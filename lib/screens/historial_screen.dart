import 'package:flutter/material.dart';

import '../api.dart';
import '../util.dart';
import 'recibo_screen.dart';

class HistorialScreen extends StatefulWidget {
  const HistorialScreen({super.key});

  @override
  State<HistorialScreen> createState() => _HistorialScreenState();
}

class _HistorialScreenState extends State<HistorialScreen> with AutoRefresco {
  List _ventas = [];
  String? _error;
  bool _cargando = false;
  String _estado = ''; // '' | completada | anulada
  bool _soloHoy = true;

  String _hoy() {
    final d = DateTime.now();
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  @override
  Future<void> refrescar() async {
    setState(() => _cargando = true);
    try {
      final r = await Api.i.get('ventas', {if (_estado.isNotEmpty) 'estado': _estado, if (_soloHoy) 'desde': _hoy()});
      if (mounted)
        setState(() {
          _ventas = r as List;
          _error = null;
        });
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDe(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _buscarPorNumero() async {
    final ctrl = TextEditingController();
    final id = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Buscar venta'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Número de venta'),
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx, int.tryParse(ctrl.text)), child: const Text('Abrir'))],
      ),
    );
    if (id != null && mounted) _abrir(id);
  }

  Future<void> _abrir(int id) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReciboScreen(idVenta: id)));
    refrescar();
  }

  @override
  Widget build(BuildContext context) {
    final total = _ventas.where((v) => v['estado'] == 'completada').fold<num>(0, (s, v) => s + numero(v['total']));
    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: Row(
            children: [
              FilterChip(
                label: const Text('Hoy'),
                selected: _soloHoy,
                onSelected: (v) {
                  setState(() => _soloHoy = v);
                  refrescar();
                },
              ),
              const SizedBox(width: 8),
              for (final e in const [('', 'Todas'), ('completada', 'Completadas'), ('anulada', 'Anuladas')]) ...[
                ChoiceChip(
                  label: Text(e.$2),
                  selected: _estado == e.$1,
                  onSelected: (_) {
                    setState(() => _estado = e.$1);
                    refrescar();
                  },
                ),
                const SizedBox(width: 8),
              ],
              ActionChip(avatar: const Icon(Icons.search, size: 18), label: const Text('N° venta'), onPressed: _buscarPorNumero),
            ],
          ),
        ),
        if (_ventas.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                Text('${_ventas.length} ventas', style: const TextStyle(color: Colors.grey)),
                const Spacer(),
                Text(
                  'Vendido: ${pesos(total)}',
                  style: const TextStyle(fontWeight: FontWeight.w600, color: Marca.azul),
                ),
              ],
            ),
          ),
        Expanded(
          child: Estado(
            cargando: _cargando,
            error: _error,
            vacio: _ventas.isEmpty,
            textoVacio: _soloHoy ? 'Aún no hay ventas hoy' : 'No hay ventas',
            onReintentar: refrescar,
            child: RefreshIndicator(
              onRefresh: refrescar,
              child: ListView.builder(
                itemCount: _ventas.length,
                itemBuilder: (_, i) {
                  final v = _ventas[i];
                  final anulada = v['estado'] == 'anulada';
                  return Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: anulada ? Colors.red.shade50 : Marca.grisAzul,
                        child: Icon(anulada ? Icons.block : Icons.receipt, color: anulada ? Colors.red : Marca.azul, size: 20),
                      ),
                      title: Text('#${v['id_venta']} · ${v['cliente_nombre'] ?? 'Cliente general'}'),
                      subtitle: Text('${v['fecha']}${Api.i.usuario!.esAdmin ? ' · ${v['cajero']}' : ''}'),
                      trailing: Text(
                        pesos(numero(v['total'])),
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: anulada ? Colors.red : Marca.azul,
                          decoration: anulada ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      onTap: () => _abrir(v['id_venta'] as int),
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
