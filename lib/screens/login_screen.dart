import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../api.dart';
import '../util.dart';
import 'home_screen.dart';

class LoginScreen extends StatefulWidget {
  final String? mensaje;
  const LoginScreen({super.key, this.mensaje});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(seconds: 6));

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  final _correo = TextEditingController();
  final _pass = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _cargando = false;
  bool _verPass = false;
  String? _errorLogin;
  bool _errorEsRed = false;
  // Estado de la conexión con el servidor: null = comprobando.
  bool? _conectado;
  bool _buscando = false;

  @override
  void initState() {
    super.initState();
    if (animacionesContinuas) _anim.repeat(reverse: true);
    if (widget.mensaje != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => avisar(context, widget.mensaje!));
    }
    Api.i.ultimoCorreo().then((c) {
      if (c != null && _correo.text.isEmpty && mounted) setState(() => _correo.text = c);
    });
    _conectar();
  }

  /// Conecta en silencio: prueba el servidor guardado y, si no responde,
  /// lo busca en la red sin mostrar direcciones.
  Future<void> _conectar() async {
    setState(() {
      _conectado = null;
      _buscando = true;
    });
    final ok = await Api.i.buscarYConectar();
    if (mounted) {
      setState(() {
        _conectado = ok;
        _buscando = false;
        if (ok && _errorEsRed) {
          _errorLogin = null;
          _errorEsRed = false;
        }
      });
    }
  }

  Future<void> _ingresar() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _cargando = true;
      _errorLogin = null;
      _errorEsRed = false;
    });
    try {
      await Api.i.login(_correo.text.trim(), _pass.text);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const HomeScreen()));
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorLogin = mensajeDe(e);
          _errorEsRed = e is ApiException && e.esRed;
          // Si el error es de credenciales, el servidor sí está conectado.
          if (e is ApiException && !e.esRed) _conectado = true;
          if (_errorEsRed) _conectado = false;
        });
      }
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _configurarServidor() async {
    final cambiado = await mostrarConfiguracionServidor(context);
    if (cambiado && mounted) _conectar();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AnimatedBuilder(
        animation: _anim,
        builder: (_, child) {
          final t = Curves.easeInOut.transform(_anim.value);
          return Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: const [Marca.oscuro, Marca.azul, Marca.celeste],
                begin: Alignment(-1 + t, -1),
                end: Alignment(1, 1 - t),
              ),
            ),
            child: child,
          );
        },
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Aparecer(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Card(
                    elevation: 12,
                    shadowColor: Colors.black38,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
                      child: Form(
                        key: _form,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AnimatedBuilder(
                              animation: _anim,
                              builder: (_, c) =>
                                  Transform.translate(offset: Offset(0, -4 + 8 * Curves.easeInOut.transform(_anim.value)), child: c),
                              child: GestureDetector(
                                onLongPress: _configurarServidor, // configuración oculta para el administrador
                                child: Image.asset('assets/logo.png', height: 84, semanticLabel: 'Celeste Boutique'),
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text('Sistema de gestión', style: TextStyle(color: Colors.grey, letterSpacing: 1.5)),
                            const SizedBox(height: 24),
                            TextFormField(
                              controller: _correo,
                              keyboardType: TextInputType.emailAddress,
                              autofillHints: const [AutofillHints.email],
                              decoration: const InputDecoration(labelText: 'Correo', prefixIcon: Icon(Icons.email_outlined)),
                              validator: (v) => (v == null || !v.contains('@')) ? 'Ingrese un correo válido' : null,
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _pass,
                              obscureText: !_verPass,
                              decoration: InputDecoration(
                                labelText: 'Contraseña',
                                prefixIcon: const Icon(Icons.lock_outline),
                                suffixIcon: IconButton(
                                  icon: Icon(_verPass ? Icons.visibility_off : Icons.visibility),
                                  onPressed: () => setState(() => _verPass = !_verPass),
                                ),
                              ),
                              validator: (v) => (v == null || v.isEmpty) ? 'Ingrese la contraseña' : null,
                              onFieldSubmitted: (_) => _ingresar(),
                            ),
                            const SizedBox(height: 20),
                            SizedBox(
                              width: double.infinity,
                              height: 48,
                              child: FilledButton(
                                onPressed: _cargando || _buscando ? null : _ingresar,
                                child: _cargando
                                    ? const SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                      )
                                    : Text(_buscando ? 'Conectando…' : 'Ingresar'),
                              ),
                            ),
                            AnimatedSize(
                              duration: const Duration(milliseconds: 250),
                              child: _errorLogin == null
                                  ? const SizedBox(width: double.infinity)
                                  : Container(
                                      width: double.infinity,
                                      margin: const EdgeInsets.only(top: 12),
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(12)),
                                      child: Row(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Icon(Icons.error_outline, color: Colors.red.shade700, size: 20),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(_errorLogin!, style: TextStyle(color: Colors.red.shade800, fontSize: 13)),
                                          ),
                                        ],
                                      ),
                                    ),
                            ),
                            const SizedBox(height: 12),
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 300),
                              child: _buscando
                                  ? const Padding(
                                      key: ValueKey('buscando'),
                                      padding: EdgeInsets.symmetric(vertical: 8),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                                          SizedBox(width: 8),
                                          Text('Buscando servidor en la red…', style: TextStyle(color: Colors.grey, fontSize: 13)),
                                        ],
                                      ),
                                    )
                                  : _conectado == false
                                  ? Container(
                                      key: const ValueKey('sin'),
                                      width: double.infinity,
                                      margin: const EdgeInsets.only(top: 4),
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: Colors.orange.shade50,
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(color: Colors.orange.shade200),
                                      ),
                                      child: Column(
                                        children: [
                                          Text(
                                            'No pudimos conectar con el servidor.',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(color: Colors.orange.shade900, fontWeight: FontWeight.w600, fontSize: 13),
                                          ),
                                          if (!kIsWeb) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              'Intentando en ${Api.i.servidor}\nRevisa que estés en la wifi de la tienda y que ./iniciar.sh esté activo en el PC.',
                                              textAlign: TextAlign.center,
                                              style: TextStyle(color: Colors.orange.shade800, fontSize: 12),
                                            ),
                                          ],
                                          const SizedBox(height: 6),
                                          Wrap(
                                            spacing: 4,
                                            alignment: WrapAlignment.center,
                                            children: [
                                              TextButton.icon(
                                                onPressed: _conectar,
                                                icon: const Icon(Icons.refresh, size: 18),
                                                label: const Text('Buscar de nuevo'),
                                              ),
                                              if (!kIsWeb)
                                                TextButton.icon(
                                                  onPressed: _configurarServidor,
                                                  icon: const Icon(Icons.settings_outlined, size: 18),
                                                  label: const Text('Cambiar IP'),
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    )
                                  : !kIsWeb
                                  ? TextButton.icon(
                                      key: const ValueKey('ok'),
                                      onPressed: _configurarServidor,
                                      icon: const Icon(Icons.dns_outlined, size: 16, color: Colors.grey),
                                      label: Text(
                                        'Servidor: ${Api.i.servidor.replaceFirst(RegExp(r'^https?://'), '')}',
                                        style: const TextStyle(color: Colors.grey, fontSize: 12),
                                      ),
                                    )
                                  : const SizedBox(key: ValueKey('ok-web'), height: 8),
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
        ),
      ),
    );
  }
}
