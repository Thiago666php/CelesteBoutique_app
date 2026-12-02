import 'package:flutter/material.dart';

import '../api.dart';
import '../util.dart';

/// Recibo de una venta, con opción de registrar la devolución (anula la venta
/// y repone el stock, igual que en la web).
class ReciboScreen extends StatefulWidget {
  final int idVenta;
  final bool nueva; // recién registrada: muestra animación de éxito
  const ReciboScreen({super.key, required this.idVenta, this.nueva = false});

  @override
  State<ReciboScreen> createState() => _ReciboScreenState();
}

class _ReciboScreenState extends State<ReciboScreen> {
  Map<String, dynamic>? _venta;
  String? _error;
  bool _cargando = true;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _cargando = true);
    try {
      final r = await Api.i.get('ventas/${widget.idVenta}');
      if (mounted)
        setState(() {
          _venta = Map<String, dynamic>.from(r);
          _error = null;
        });
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDe(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _devolucion() async {
    final motivo = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Devolución venta #${widget.idVenta}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Se anulará la venta completa (${pesos(numero(_venta!['total']))}) y se repondrá el stock.'),
            const SizedBox(height: 12),
            TextField(
              controller: motivo,
              decoration: const InputDecoration(labelText: 'Motivo'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Registrar devolución'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Api.i.post('devoluciones', {'id_venta': widget.idVenta, 'motivo': motivo.text.trim()});
      if (!mounted) return;
      avisar(context, 'Devolución registrada. Stock repuesto.');
      _cargar();
    } catch (e) {
      if (mounted) avisar(context, mensajeDe(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = _venta;
    final anulada = v?['estado'] == 'anulada';
    return Scaffold(
      appBar: barra(Text('Recibo #${widget.idVenta}')),
      body: Estado(
        cargando: _cargando,
        error: _error,
        vacio: v == null,
        onReintentar: _cargar,
        child: v == null
            ? const SizedBox()
            : ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  if (widget.nueva && !anulada)
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: const Duration(milliseconds: 700),
                      curve: Curves.elasticOut,
                      builder: (_, t, _) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Column(
                          children: [
                            Transform.scale(
                              scale: t,
                              child: Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(color: Colors.green.shade50, shape: BoxShape.circle),
                                child: Icon(Icons.check_rounded, color: Colors.green.shade600, size: 46),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Opacity(
                              opacity: t.clamp(0, 1),
                              child: const Text(
                                '¡Venta registrada!',
                                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Marca.azul),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Image.asset('assets/logo.png', height: 56),
                          const Text(
                            'Campoalegre, Huila',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.grey, fontSize: 12),
                          ),
                          const Divider(height: 24),
                          _fila('Venta', '#${v['id_venta']}'),
                          _fila('Fecha', '${v['created_at']}'),
                          _fila('Cliente', '${v['cliente_nombre'] ?? 'Cliente general'}'),
                          _fila('Atendió', '${v['cajero']}'),
                          _fila('Estado', anulada ? 'ANULADA' : 'Completada', color: anulada ? Colors.red : Colors.green),
                          const Divider(height: 24),
                          for (final d in v['detalle'] as List)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                children: [
                                  Expanded(child: Text('${d['cantidad']} × ${d['producto']}')),
                                  Text('${pesos(numero(d['precio_unit']))}  ', style: const TextStyle(color: Colors.grey, fontSize: 12)),
                                  Text(pesos(numero(d['subtotal']))),
                                ],
                              ),
                            ),
                          const Divider(height: 24),
                          Row(
                            children: [
                              const Expanded(
                                child: Text('TOTAL', style: TextStyle(fontWeight: FontWeight.bold)),
                              ),
                              Text(
                                pesos(numero(v['total'])),
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 18,
                                  color: Marca.azul,
                                  decoration: anulada ? TextDecoration.lineThrough : null,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (!anulada)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(foregroundColor: Colors.red.shade700),
                      onPressed: _devolucion,
                      icon: const Icon(Icons.undo),
                      label: const Text('Registrar devolución'),
                    ),
                ],
              ),
      ),
    );
  }

  Widget _fila(String k, String v, {Color? color}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        SizedBox(
          width: 80,
          child: Text(k, style: const TextStyle(color: Colors.grey)),
        ),
        Expanded(
          child: Text(v, style: TextStyle(color: color)),
        ),
      ],
    ),
  );
}
