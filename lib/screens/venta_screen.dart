import 'package:flutter/material.dart';

import '../api.dart';
import '../util.dart';
import 'recibo_screen.dart';

class _Linea {
  final Map producto;
  int cantidad;
  _Linea(this.producto, this.cantidad);
  int get id => producto['id_producto'] as int;
  int get stock => producto['stock'] as int;
  num get precio => numero(producto['precio']);
  num get subtotal => precio * cantidad;
}

class VentaScreen extends StatefulWidget {
  const VentaScreen({super.key});

  @override
  State<VentaScreen> createState() => _VentaScreenState();
}

class _VentaScreenState extends State<VentaScreen> with AutoRefresco {
  List _productos = [];
  final Map<int, _Linea> _carrito = {};
  String _buscar = '';
  String _categoria = '';
  String? _error;
  bool _cargando = false;
  bool _enviando = false;

  @override
  Future<void> refrescar() async {
    setState(() => _cargando = true);
    try {
      final r = await Api.i.get('productos', {'disponibles': '1'});
      if (!mounted) return;
      setState(() {
        _productos = r as List;
        _error = null;
        // Actualiza el stock de lo que ya está en el carrito.
        for (final p in _productos) {
          final l = _carrito[p['id_producto']];
          if (l != null) _carrito[l.id] = _Linea(p, l.cantidad.clamp(1, p['stock'] as int));
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDe(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  num get _total => _carrito.values.fold<num>(0, (s, l) => s + l.subtotal);
  int get _unidades => _carrito.values.fold<int>(0, (s, l) => s + l.cantidad);

  void _agregar(Map p) {
    final id = p['id_producto'] as int;
    final actual = _carrito[id]?.cantidad ?? 0;
    if (actual >= (p['stock'] as int)) {
      avisar(context, 'No hay más stock de «${p['nombre']}» (${p['stock']} disponibles)', error: true);
      return;
    }
    setState(() => _carrito[id] = _Linea(p, actual + 1));
  }

  Future<void> _abrirCarrito() async {
    final cliente = TextEditingController();
    final confirmar = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          void cambiar(_Linea l, int d) {
            final n = l.cantidad + d;
            setState(() {
              if (n <= 0) {
                _carrito.remove(l.id);
              } else if (n <= l.stock) {
                l.cantidad = n;
              }
            });
            setS(() {});
            if (_carrito.isEmpty) Navigator.pop(ctx, false);
          }

          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
            child: SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'Carrito',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Marca.azul),
                    ),
                  ),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final l in _carrito.values)
                          ListTile(
                            title: Text(l.producto['nombre']),
                            subtitle: Text('${pesos(l.precio)} c/u · ${pesos(l.subtotal)}'),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(icon: const Icon(Icons.remove_circle_outline), onPressed: () => cambiar(l, -1)),
                                Text('${l.cantidad}', style: const TextStyle(fontSize: 16)),
                                IconButton(
                                  icon: const Icon(Icons.add_circle_outline),
                                  onPressed: l.cantidad < l.stock ? () => cambiar(l, 1) : null,
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TextField(
                      controller: cliente,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(labelText: 'Cliente (opcional)', hintText: 'Cliente general', isDense: true),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Total: ${pesos(_total)}',
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Marca.azul),
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: () => Navigator.pop(ctx, true),
                          icon: const Icon(Icons.check),
                          label: const Text('Registrar venta'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (confirmar == true) await _registrar(cliente.text.trim());
  }

  Future<void> _registrar(String cliente) async {
    setState(() => _enviando = true);
    try {
      final r = await Api.i.post('ventas', {
        'cliente_nombre': cliente,
        'items': [
          for (final l in _carrito.values) {'id_producto': l.id, 'cantidad': l.cantidad},
        ],
      });
      final id = r['id_venta'] as int;
      setState(() => _carrito.clear());
      refrescar();
      if (!mounted) return;
      avisar(context, 'Venta #$id registrada');
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReciboScreen(idVenta: id, nueva: true)));
    } catch (e) {
      if (mounted) avisar(context, mensajeDe(e), error: true);
      refrescar();
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = _buscar.toLowerCase();
    final categorias = {for (final p in _productos) '${p['categoria']}'}.toList()..sort();
    final lista = _productos
        .where((p) => _categoria.isEmpty || p['categoria'] == _categoria)
        .where((p) => b.isEmpty || '${p['nombre']} ${p['categoria']}'.toLowerCase().contains(b))
        .toList();
    final ancho = MediaQuery.sizeOf(context).width;
    final columnas = ancho > 1100
        ? 5
        : ancho > 800
        ? 4
        : ancho > 560
        ? 3
        : 2;

    return Stack(
      children: [
        Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
              child: TextField(
                decoration: const InputDecoration(hintText: 'Buscar producto o categoría', prefixIcon: Icon(Icons.search), isDense: true),
                onChanged: (v) => setState(() => _buscar = v),
              ),
            ),
            if (categorias.length > 1)
              SizedBox(
                height: 42,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final c in ['', ...categorias])
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(c.isEmpty ? 'Todo' : c),
                          selected: _categoria == c,
                          selectedColor: Marca.azul,
                          labelStyle: TextStyle(color: _categoria == c ? Colors.white : Marca.azul),
                          showCheckmark: false,
                          onSelected: (_) => setState(() => _categoria = c),
                        ),
                      ),
                  ],
                ),
              ),
            Expanded(
              child: Estado(
                cargando: _cargando,
                error: _error,
                vacio: lista.isEmpty,
                textoVacio: 'No hay productos con stock',
                onReintentar: refrescar,
                child: RefreshIndicator(
                  onRefresh: refrescar,
                  child: GridView.builder(
                    padding: EdgeInsets.fromLTRB(10, 6, 10, _carrito.isEmpty ? 16 : 96),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columnas,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: .72,
                    ),
                    itemCount: lista.length,
                    itemBuilder: (_, i) {
                      final p = lista[i];
                      return Aparecer(
                        indice: i,
                        child: _TarjetaProducto(
                          producto: p,
                          enCarrito: _carrito[p['id_producto']]?.cantidad ?? 0,
                          onTap: () => _agregar(p),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
        // Barra del carrito: entra deslizándose cuando hay productos.
        Positioned(
          left: 12,
          right: 12,
          bottom: 12,
          child: AnimatedSlide(
            offset: _carrito.isEmpty ? const Offset(0, 2) : Offset.zero,
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOutBack,
            child: AnimatedOpacity(
              opacity: _carrito.isEmpty ? 0 : 1,
              duration: const Duration(milliseconds: 250),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(18),
                child: Ink(
                  decoration: BoxDecoration(
                    gradient: Marca.degradado,
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [BoxShadow(color: Marca.azul.withValues(alpha: .35), blurRadius: 16, offset: const Offset(0, 6))],
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: _enviando || _carrito.isEmpty ? null : _abrirCarrito,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                      child: Row(
                        children: [
                          const Icon(Icons.shopping_bag, color: Colors.white),
                          const SizedBox(width: 8),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 250),
                            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                            child: Text(
                              '$_unidades und',
                              key: ValueKey(_unidades),
                              style: const TextStyle(color: Colors.white),
                            ),
                          ),
                          const Spacer(),
                          if (_enviando)
                            const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          else
                            Text(
                              'Ver carrito · ${pesos(_total)}',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Tarjeta de producto con foto; rebota al agregarla al carrito.
class _TarjetaProducto extends StatefulWidget {
  final Map producto;
  final int enCarrito;
  final VoidCallback onTap;
  const _TarjetaProducto({required this.producto, required this.enCarrito, required this.onTap});

  @override
  State<_TarjetaProducto> createState() => _TarjetaProductoState();
}

class _TarjetaProductoState extends State<_TarjetaProducto> with SingleTickerProviderStateMixin {
  late final AnimationController _rebote = AnimationController(vsync: this, duration: const Duration(milliseconds: 260));

  @override
  void dispose() {
    _rebote.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.producto;
    return ScaleTransition(
      scale: Tween(begin: 1.0, end: .93).animate(CurvedAnimation(parent: _rebote, curve: Curves.easeOut)),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        elevation: 0,
        child: InkWell(
          onTap: () {
            _rebote.forward().then((_) => _rebote.reverse());
            widget.onTap();
          },
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: widget.enCarrito > 0 ? Marca.celeste : const Color(0xFFE3ECF0),
                width: widget.enCarrito > 0 ? 2 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      LayoutBuilder(
                        builder: (_, c) => FotoProducto(p['imagen_url'], tam: c.maxWidth, alto: c.maxHeight, radio: 0),
                      ),
                      Positioned(top: 8, left: 8, child: EtiquetaStock(p['stock'] as int)),
                      Positioned(
                        top: 6,
                        right: 6,
                        child: AnimatedScale(
                          scale: widget.enCarrito > 0 ? 1 : 0,
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.elasticOut,
                          child: CircleAvatar(
                            radius: 14,
                            backgroundColor: Marca.azul,
                            child: Text('${widget.enCarrito}', style: const TextStyle(color: Colors.white, fontSize: 12)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p['nombre'],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        '${p['categoria']}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              pesos(numero(p['precio'])),
                              style: const TextStyle(color: Marca.azul, fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                          ),
                          const Icon(Icons.add_circle, color: Marca.celeste),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
