import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../api.dart';
import '../util.dart';

class InventarioScreen extends StatefulWidget {
  const InventarioScreen({super.key});

  @override
  State<InventarioScreen> createState() => _InventarioScreenState();
}

class _InventarioScreenState extends State<InventarioScreen> with AutoRefresco {
  List _productos = [];
  List _categorias = [];
  List _proveedores = [];
  String? _error;
  bool _cargando = false;
  String _buscar = '';
  bool _soloCriticos = false;
  static const _minimo = 5;

  @override
  Future<void> refrescar() async {
    setState(() => _cargando = true);
    try {
      final r = await Api.i.get('productos');
      _categorias = await Api.i.get('categorias') as List;
      if (_proveedores.isEmpty) _proveedores = await Api.i.get('proveedores') as List;
      if (mounted) {
        setState(() {
          _productos = r as List;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDe(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  // ── Acciones ────────────────────────────────────────────────

  void _opciones(Map p) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  FotoProducto(p['imagen_url'], tam: 88, radio: 16, heroTag: 'foto-${p['id_producto']}'),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p['nombre'],
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 17, color: Marca.azul),
                        ),
                        const SizedBox(height: 2),
                        Text('${p['categoria']}', style: const TextStyle(color: Colors.grey)),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Text(pesos(numero(p['precio'])), style: const TextStyle(fontWeight: FontWeight.bold)),
                            const SizedBox(width: 10),
                            EtiquetaStock(p['stock'] as int, minimo: _minimo),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined, color: Marca.celeste),
              title: Text(p['imagen_url'] == null ? 'Agregar foto' : 'Cambiar foto'),
              onTap: () {
                Navigator.pop(ctx);
                _cambiarFoto(p);
              },
            ),
            ListTile(
              leading: const Icon(Icons.add_box_outlined, color: Colors.green),
              title: const Text('Registrar entrada de mercancía'),
              onTap: () {
                Navigator.pop(ctx);
                _entrada(p);
              },
            ),
            ListTile(
              leading: const Icon(Icons.tune, color: Colors.orange),
              title: const Text('Ajuste (pérdida, merma, corrección)'),
              onTap: () {
                Navigator.pop(ctx);
                _ajuste(p);
              },
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined, color: Marca.azul),
              title: const Text('Editar producto'),
              onTap: () {
                Navigator.pop(ctx);
                _formProducto(p);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _cambiarFoto(Map p) async {
    final picker = ImagePicker();
    ImageSource? fuente = ImageSource.gallery;
    if (picker.supportsImageSource(ImageSource.camera)) {
      fuente = await showModalBottomSheet<ImageSource>(
        context: context,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('Tomar foto'),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Elegir de la galería'),
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
            ],
          ),
        ),
      );
    }
    if (fuente == null) return;
    try {
      final foto = await picker.pickImage(source: fuente, maxWidth: 1280, maxHeight: 1280, imageQuality: 82);
      if (foto == null) return;
      if (mounted) avisar(context, 'Subiendo foto…');
      await Api.i.subirFoto(p['id_producto'] as int, await foto.readAsBytes(), foto.name);
      if (mounted) avisar(context, 'Foto actualizada');
      refrescar();
    } catch (e) {
      if (mounted) avisar(context, mensajeDe(e), error: true);
    }
  }

  Future<void> _entrada(Map p) async {
    final cant = TextEditingController();
    final motivo = TextEditingController(text: 'Entrada de mercancía');
    int? proveedor;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Entrada de mercancía'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(p['nombre'], style: const TextStyle(fontWeight: FontWeight.w600)),
                Text('Stock actual: ${p['stock']}'),
                const SizedBox(height: 12),
                _campoCantidad(cant),
                const SizedBox(height: 12),
                DropdownButtonFormField<int?>(
                  initialValue: proveedor,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Proveedor (opcional)'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('— Sin proveedor —')),
                    for (final pv in _proveedores) DropdownMenuItem(value: pv['id_proveedor'] as int, child: Text(pv['nombre'])),
                  ],
                  onChanged: (v) => setD(() => proveedor = v),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: motivo,
                  decoration: const InputDecoration(labelText: 'Motivo / nota'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Guardar')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await _enviar('inventario/entrada', {
      'id_producto': p['id_producto'],
      'cantidad': int.tryParse(cant.text) ?? 0,
      'id_proveedor': proveedor,
      'motivo': motivo.text.trim(),
    }, 'Entrada registrada');
  }

  Future<void> _ajuste(Map p) async {
    final cant = TextEditingController();
    final motivo = TextEditingController();
    String tipo = 'ajuste_negativo';
    const tipos = {
      'perdida': 'Pérdida (−)',
      'merma': 'Merma / daño (−)',
      'ajuste_negativo': 'Corrección a la baja (−)',
      'ajuste_positivo': 'Corrección al alza (+)',
    };
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Ajuste de inventario'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(p['nombre'], style: const TextStyle(fontWeight: FontWeight.w600)),
                Text('Stock actual: ${p['stock']}'),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: tipo,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Tipo'),
                  items: [for (final t in tipos.entries) DropdownMenuItem(value: t.key, child: Text(t.value))],
                  onChanged: (v) => setD(() => tipo = v!),
                ),
                const SizedBox(height: 12),
                _campoCantidad(cant),
                const SizedBox(height: 12),
                TextField(
                  controller: motivo,
                  decoration: const InputDecoration(labelText: 'Motivo'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Guardar')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await _enviar('inventario/ajuste', {
      'id_producto': p['id_producto'],
      'cantidad': int.tryParse(cant.text) ?? 0,
      'tipo': tipo,
      'motivo': motivo.text.trim(),
    }, 'Ajuste registrado');
  }

  Future<void> _formProducto([Map? p]) async {
    final nuevo = p == null;
    final nombre = TextEditingController(text: p?['nombre'] ?? '');
    final desc = TextEditingController(text: p?['descripcion'] ?? '');
    final precio = TextEditingController(text: p == null ? '' : numero(p['precio']).round().toString());
    final stock = TextEditingController(text: '0');
    final categoria = TextEditingController(text: p?['categoria'] == 'Sin categoría' ? '' : p?['categoria'] ?? '');
    bool activo = p == null || p['activo'] == 1;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(nuevo ? 'Nuevo producto' : 'Editar producto'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nombre,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Nombre'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: categoria,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Categoría', helperText: 'Escribe una nueva o toca una existente'),
                  onChanged: (_) => setD(() {}),
                ),
                if (_categorias.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final c in _categorias)
                          ChoiceChip(
                            label: Text(c['nombre'], style: const TextStyle(fontSize: 12)),
                            selected: categoria.text == c['nombre'],
                            visualDensity: VisualDensity.compact,
                            onSelected: (_) => setD(() => categoria.text = c['nombre']),
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
                TextField(
                  controller: precio,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(labelText: 'Precio', prefixText: r'$ '),
                ),
                const SizedBox(height: 12),
                if (nuevo) ...[_campoCantidad(stock, etiqueta: 'Stock inicial'), const SizedBox(height: 12)],
                TextField(
                  controller: desc,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Descripción'),
                ),
                if (!nuevo)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Activo (visible para vender)'),
                    value: activo,
                    onChanged: (v) => setD(() => activo = v),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Guardar')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final datos = {
      'nombre': nombre.text.trim(),
      'categoria': categoria.text.trim(),
      if (!nuevo) 'activo': activo ? 1 : 0,
      'precio': int.tryParse(precio.text) ?? 0,
      'descripcion': desc.text.trim(),
      if (nuevo) 'stock': int.tryParse(stock.text) ?? 0,
    };
    if (nuevo) {
      await _enviar('productos', datos, 'Producto creado');
    } else {
      try {
        await Api.i.put('productos/${p['id_producto']}', datos);
        if (mounted) avisar(context, 'Producto actualizado');
        refrescar();
      } catch (e) {
        if (mounted) avisar(context, mensajeDe(e), error: true);
      }
    }
  }

  Widget _campoCantidad(TextEditingController c, {String etiqueta = 'Cantidad'}) => TextField(
    controller: c,
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    decoration: InputDecoration(labelText: etiqueta),
  );

  Future<void> _enviar(String ruta, Map<String, dynamic> body, String exito) async {
    try {
      await Api.i.post(ruta, body);
      if (mounted) avisar(context, exito);
      refrescar();
    } catch (e) {
      if (mounted) avisar(context, mensajeDe(e), error: true);
    }
  }

  // ── Vista ───────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final b = _buscar.toLowerCase();
    final lista = _productos.where((p) {
      if (_soloCriticos && ((p['stock'] as int) > _minimo || p['activo'] != 1)) return false;
      return b.isEmpty || '${p['nombre']} ${p['categoria']}'.toLowerCase().contains(b);
    }).toList();
    final criticos = _productos.where((p) => (p['stock'] as int) <= _minimo && p['activo'] == 1).length;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _formProducto(),
        icon: const Icon(Icons.add),
        label: const Text('Producto'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: TextField(
              decoration: const InputDecoration(hintText: 'Buscar producto o categoría', prefixIcon: Icon(Icons.search), isDense: true),
              onChanged: (v) => setState(() => _buscar = v),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                FilterChip(
                  avatar: const Icon(Icons.warning_amber, size: 18, color: Colors.orange),
                  label: Text('Stock crítico ($criticos)'),
                  selected: _soloCriticos,
                  onSelected: (v) => setState(() => _soloCriticos = v),
                ),
                const Spacer(),
                Text('${lista.length} productos', style: const TextStyle(color: Colors.grey)),
              ],
            ),
          ),
          Expanded(
            child: Estado(
              cargando: _cargando,
              error: _error,
              vacio: lista.isEmpty,
              textoVacio: _soloCriticos ? 'Sin productos en stock crítico 👌' : 'No hay productos',
              onReintentar: refrescar,
              child: RefreshIndicator(
                onRefresh: refrescar,
                child: ListView.builder(
                  padding: const EdgeInsets.only(bottom: 80),
                  itemCount: lista.length,
                  itemBuilder: (_, i) {
                    final p = lista[i];
                    final inactivo = p['activo'] != 1;
                    return Aparecer(
                      indice: i,
                      child: Card(
                        child: ListTile(
                          leading: FotoProducto(p['imagen_url'], heroTag: 'foto-${p['id_producto']}'),
                          title: Text(p['nombre'], style: TextStyle(color: inactivo ? Colors.grey : null)),
                          subtitle: Text([p['categoria'], pesos(numero(p['precio'])), if (inactivo) 'INACTIVO'].join(' · ')),
                          trailing: EtiquetaStock(p['stock'] as int, minimo: _minimo),
                          onTap: () => _opciones(p),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
