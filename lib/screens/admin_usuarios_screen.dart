import 'package:flutter/material.dart';

import '../api.dart';
import '../util.dart';

const _roles = {'administrador': 'Administrador', 'cajero': 'Cajero', 'bodeguero': 'Bodeguero'};

class UsuariosScreen extends StatefulWidget {
  const UsuariosScreen({super.key});

  @override
  State<UsuariosScreen> createState() => _UsuariosScreenState();
}

class _UsuariosScreenState extends State<UsuariosScreen> with AutoRefresco {
  List _usuarios = [];
  String? _error;
  bool _cargando = false;

  @override
  Future<void> refrescar() async {
    setState(() => _cargando = true);
    try {
      final r = await Api.i.get('admin/usuarios');
      if (mounted) {
        setState(() {
          _usuarios = r as List;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDe(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _guardar(Future Function() fn, String exito) async {
    try {
      await fn();
      if (mounted) avisar(context, exito);
      refrescar();
    } catch (e) {
      if (mounted) avisar(context, mensajeDe(e), error: true);
    }
  }

  Future<void> _form([Map? u]) async {
    final nuevo = u == null;
    final nombre = TextEditingController(text: u?['nombre'] ?? '');
    final correo = TextEditingController(text: u?['correo'] ?? '');
    final pass = TextEditingController();
    final tel = TextEditingController();
    String rol = _roles.containsKey(u?['rol']) ? u!['rol'] : 'cajero';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(nuevo ? 'Nuevo usuario' : 'Editar usuario'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nombre,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Nombre completo'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: correo,
                  enabled: nuevo, // igual que la web: el correo no se cambia
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Correo'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: rol,
                  decoration: const InputDecoration(labelText: 'Rol'),
                  items: [for (final r in _roles.entries) DropdownMenuItem(value: r.key, child: Text(r.value))],
                  onChanged: (v) => setD(() => rol = v!),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: pass,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: nuevo ? 'Contraseña' : 'Nueva contraseña (opcional)',
                    helperText: 'Mínimo 8 caracteres',
                  ),
                ),
                if (nuevo) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: tel,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'Teléfono (opcional)'),
                  ),
                ],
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
    if (nuevo) {
      await _guardar(
        () => Api.i.post('admin/usuarios', {
          'nombre': nombre.text.trim(),
          'correo': correo.text.trim(),
          'password': pass.text,
          'rol': rol,
          'telefono': tel.text.trim(),
        }),
        'Usuario creado',
      );
    } else {
      await _guardar(
        () => Api.i.put('admin/usuarios/${u['id_usuario']}', {
          'nombre': nombre.text.trim(),
          'rol': rol,
          if (pass.text.isNotEmpty) 'password': pass.text,
        }),
        'Usuario actualizado',
      );
    }
  }

  Future<void> _cambiarEstado(Map u) async {
    final activar = u['activo'] != 1;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(activar ? 'Activar usuario' : 'Desactivar usuario'),
        content: Text(
          activar
              ? '${u['nombre']} podrá volver a ingresar.'
              : '${u['nombre']} no podrá ingresar ni en la web ni en la app. Sus ventas se conservan.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(activar ? 'Activar' : 'Desactivar')),
        ],
      ),
    );
    if (ok != true) return;
    await _guardar(
      () => Api.i.put('admin/usuarios/${u['id_usuario']}', {'activo': activar ? 1 : 0}),
      activar ? 'Usuario activado' : 'Usuario desactivado',
    );
  }

  @override
  Widget build(BuildContext context) {
    final yo = Api.i.usuario!.id;
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _form(),
        icon: const Icon(Icons.person_add),
        label: const Text('Usuario'),
      ),
      body: Estado(
        cargando: _cargando,
        error: _error,
        vacio: _usuarios.isEmpty,
        onReintentar: refrescar,
        child: RefreshIndicator(
          onRefresh: refrescar,
          child: ListView.builder(
            padding: const EdgeInsets.only(top: 8, bottom: 80),
            itemCount: _usuarios.length,
            itemBuilder: (_, i) {
              final u = _usuarios[i];
              final activo = u['activo'] == 1;
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: activo ? Marca.grisAzul : Colors.grey.shade300,
                    child: Text(
                      (u['nombre'] as String).isNotEmpty ? u['nombre'][0].toUpperCase() : '?',
                      style: TextStyle(color: activo ? Marca.azul : Colors.grey),
                    ),
                  ),
                  title: Text(
                    '${u['nombre']}${u['id_usuario'] == yo ? ' (tú)' : ''}',
                    style: TextStyle(color: activo ? null : Colors.grey),
                  ),
                  subtitle: Text('${u['correo']}\n${_roles[u['rol']] ?? u['rol']}${activo ? '' : ' · INACTIVO'}'),
                  isThreeLine: true,
                  onTap: () => _form(u),
                  trailing: u['id_usuario'] == yo ? null : Switch(value: activo, onChanged: (_) => _cambiarEstado(u)),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
