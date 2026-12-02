import 'package:flutter/material.dart';

import '../api.dart';
import '../util.dart';

/// Base para listas simples del administrador (categorías y proveedores).
abstract class _ListaAdmin<T extends StatefulWidget> extends State<T> with AutoRefresco<T> {
  List items = [];
  String? error;
  bool cargando = false;
  String get ruta;

  @override
  Future<void> refrescar() async {
    setState(() => cargando = true);
    try {
      final r = await Api.i.get(ruta);
      if (mounted) {
        setState(() {
          items = r as List;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = mensajeDe(e));
    } finally {
      if (mounted) setState(() => cargando = false);
    }
  }

  Future<void> guardar(Future Function() fn, String exito) async {
    try {
      await fn();
      if (mounted) avisar(context, exito);
      refrescar();
    } catch (e) {
      if (mounted) avisar(context, mensajeDe(e), error: true);
    }
  }

  Future<bool> dialogo(String titulo, List<Widget> campos) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(titulo),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [for (final c in campos) Padding(padding: const EdgeInsets.only(bottom: 12), child: c)],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Guardar')),
          ],
        ),
      ) ==
      true;

  Widget lista({required String etiquetaBoton, required VoidCallback onNuevo, required Widget Function(Map) fila}) => Scaffold(
    backgroundColor: Colors.transparent,
    floatingActionButton: FloatingActionButton.extended(onPressed: onNuevo, icon: const Icon(Icons.add), label: Text(etiquetaBoton)),
    body: Estado(
      cargando: cargando,
      error: error,
      vacio: items.isEmpty,
      onReintentar: refrescar,
      child: RefreshIndicator(
        onRefresh: refrescar,
        child: ListView(padding: const EdgeInsets.only(top: 8, bottom: 80), children: [for (final it in items) fila(it as Map)]),
      ),
    ),
  );
}

// ── Categorías ────────────────────────────────────────────────
// En bd-celeste la categoría es un texto de cada producto: aquí se ven
// las que existen y se pueden renombrar (cambia todos sus productos).
// Para crear una nueva, escríbela al crear o editar un producto.

class CategoriasScreen extends StatefulWidget {
  const CategoriasScreen({super.key});

  @override
  State<CategoriasScreen> createState() => _CategoriasScreenState();
}

class _CategoriasScreenState extends _ListaAdmin<CategoriasScreen> {
  @override
  String get ruta => 'admin/categorias';

  Future<void> _renombrar(Map c) async {
    final nombre = TextEditingController(text: c['nombre']);
    final ok = await dialogo('Renombrar categoría', [
      Text('Se cambiará en los ${c['productos']} productos de «${c['nombre']}».'),
      TextField(
        controller: nombre,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(labelText: 'Nuevo nombre'),
      ),
    ]);
    if (!ok || nombre.text.trim().isEmpty || nombre.text.trim() == c['nombre']) return;
    await guardar(() => Api.i.post('$ruta/renombrar', {'de': c['nombre'], 'a': nombre.text.trim()}), 'Categoría renombrada');
  }

  @override
  Widget build(BuildContext context) => Estado(
    cargando: cargando,
    error: error,
    vacio: items.isEmpty,
    textoVacio: 'Aún no hay categorías. Se crean al guardar un producto con categoría.',
    onReintentar: refrescar,
    child: RefreshIndicator(
      onRefresh: refrescar,
      child: ListView(
        padding: const EdgeInsets.only(top: 8, bottom: 24),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              'Para crear una categoría, escríbela al crear o editar un producto.',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ),
          for (final c in items)
            Card(
              child: ListTile(
                title: Text(c['nombre']),
                subtitle: Text('${c['productos']} productos · ${c['activos']} activos · ${c['unidades'] ?? 0} unidades'),
                trailing: c['nombre'] == 'Sin categoría' ? null : const Icon(Icons.edit_outlined),
                onTap: c['nombre'] == 'Sin categoría' ? null : () => _renombrar(c),
              ),
            ),
        ],
      ),
    ),
  );
}

// ── Proveedores ───────────────────────────────────────────────

class ProveedoresScreen extends StatefulWidget {
  const ProveedoresScreen({super.key});

  @override
  State<ProveedoresScreen> createState() => _ProveedoresScreenState();
}

class _ProveedoresScreenState extends _ListaAdmin<ProveedoresScreen> {
  @override
  String get ruta => 'admin/proveedores';

  Future<void> _form([Map? p]) async {
    final c = {
      for (final k in ['nombre', 'ruc', 'telefono', 'correo']) k: TextEditingController(text: p?[k] ?? ''),
    };
    final ok = await dialogo(p == null ? 'Nuevo proveedor' : 'Editar proveedor', [
      TextField(
        controller: c['nombre'],
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(labelText: 'Nombre'),
      ),
      TextField(
        controller: c['ruc'],
        decoration: const InputDecoration(labelText: 'NIT / RUC'),
      ),
      TextField(
        controller: c['telefono'],
        keyboardType: TextInputType.phone,
        decoration: const InputDecoration(labelText: 'Teléfono'),
      ),
      TextField(
        controller: c['correo'],
        keyboardType: TextInputType.emailAddress,
        decoration: const InputDecoration(labelText: 'Correo'),
      ),
    ]);
    if (!ok) return;
    final datos = {for (final e in c.entries) e.key: e.value.text.trim()};
    await guardar(
      () => p == null ? Api.i.post(ruta, datos) : Api.i.put('$ruta/${p['id_proveedor']}', datos),
      p == null ? 'Proveedor creado' : 'Proveedor actualizado',
    );
  }

  @override
  Widget build(BuildContext context) => lista(
    etiquetaBoton: 'Proveedor',
    onNuevo: () => _form(),
    fila: (p) {
      final activo = p['activo'] == 1;
      return Card(
        child: ListTile(
          title: Text(p['nombre'], style: TextStyle(color: activo ? null : Colors.grey)),
          subtitle: Text(
            [
              if (p['ruc'] != null) 'NIT ${p['ruc']}',
              if (p['telefono'] != null) p['telefono'],
              if (p['correo'] != null) p['correo'],
              if (!activo) 'INACTIVO',
            ].join(' · '),
          ),
          onTap: () => _form(p),
          trailing: Switch(
            value: activo,
            onChanged: (v) => guardar(
              () => Api.i.put('$ruta/${p['id_proveedor']}', {'activo': v ? 1 : 0}),
              v ? 'Proveedor activado' : 'Proveedor desactivado',
            ),
          ),
        ),
      );
    },
  );
}
