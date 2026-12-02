import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'api.dart';

/// Colores del sistema web de Celeste Boutique.
class Marca {
  static const azul = Color(0xFF253E63);
  static const celeste = Color(0xFF8FB7C7);
  static const gris = Color(0xFFEDEDED);
  static const grisAzul = Color(0xFFD6E0E4);
  static const oscuro = Color(0xFF1A2D47);
  static const hielo = Color(0xFFF4F8FA);

  static const degradado = LinearGradient(colors: [azul, Color(0xFF3C6189), celeste], begin: Alignment.topLeft, end: Alignment.bottomRight);
  static const degradadoSuave = LinearGradient(
    colors: [Color(0xFFEAF2F6), Color(0xFFF7FAFB)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );
}

/// Las pruebas automáticas lo ponen en false para que las animaciones infinitas no las bloqueen.
bool animacionesContinuas = true;

final _pesos = NumberFormat.currency(locale: 'es_CO', symbol: r'$', decimalDigits: 0);
String pesos(num v) => _pesos.format(v);

num numero(dynamic v) => v is num ? v : num.tryParse('$v') ?? 0;

void avisar(BuildContext context, String msg, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        content: Row(
          children: [
            Icon(error ? Icons.error_outline : Icons.check_circle_outline, color: Colors.white),
            const SizedBox(width: 10),
            Expanded(child: Text(msg)),
          ],
        ),
        backgroundColor: error ? Colors.red.shade700 : Marca.azul,
      ),
    );
}

String mensajeDe(Object e) => e is ApiException ? e.mensaje : 'Error: $e';

/// Abre el diálogo para ver, probar, buscar en la red o cambiar la IP del servidor.
/// Devuelve `true` si se guardó o encontró una dirección nueva.
Future<bool> mostrarConfiguracionServidor(BuildContext context) async {
  final ctrl = TextEditingController(text: Api.i.servidor);
  String? estado;
  bool? okEstado;
  bool buscando = false;
  double? avance;
  bool guardado = false;

  try {
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.dns_outlined, color: Marca.azul),
              SizedBox(width: 10),
              Expanded(child: Text('Servidor del sistema')),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Dirección del PC donde corre el sistema.\n'
                  'Si no la sabes, toca «Buscar en la red» o ejecuta ./iniciar.sh en el PC para ver la IP.',
                  style: TextStyle(fontSize: 13, color: Colors.black87),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: ctrl,
                  enabled: !buscando,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'URL o IP del servidor',
                    hintText: 'Ej: 192.168.12.1',
                    prefixIcon: Icon(Icons.link),
                  ),
                ),
                const SizedBox(height: 10),
                if (!kIsWeb)
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: buscando
                          ? null
                          : () async {
                              setD(() {
                                buscando = true;
                                avance = 0;
                                okEstado = null;
                                estado = 'Buscando servidor en la red wifi…';
                              });
                              final hallado = await Api.i.buscarServidor(
                                progreso: (p) {
                                  if (ctx.mounted) setD(() => avance = p);
                                },
                              );
                              if (!ctx.mounted) return;
                              setD(() {
                                buscando = false;
                                avance = null;
                                if (hallado != null) {
                                  ctrl.text = hallado;
                                  okEstado = true;
                                  guardado = true;
                                  estado = 'Servidor encontrado y guardado: $hallado';
                                } else {
                                  okEstado = false;
                                  estado = 'No se encontró en la red wifi. Verifica que ./iniciar.sh esté activo en el PC.';
                                }
                              });
                            },
                      icon: const Icon(Icons.wifi_find),
                      label: Text(buscando ? 'Buscando…' : 'Buscar en la red'),
                    ),
                  ),
                if (buscando && avance != null) ...[
                  const SizedBox(height: 8),
                  LinearProgressIndicator(value: avance),
                ],
                if (estado != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: okEstado == null
                          ? Marca.hielo
                          : (okEstado! ? Colors.green.shade50 : Colors.red.shade50),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      estado!,
                      style: TextStyle(
                        fontSize: 13,
                        color: okEstado == null
                            ? Marca.azul
                            : (okEstado! ? Colors.green.shade800 : Colors.red.shade800),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: buscando ? null : () => Navigator.pop(ctx),
              child: const Text('Cerrar'),
            ),
            TextButton(
              onPressed: buscando
                  ? null
                  : () async {
                      final url = Api.normalizar(ctrl.text);
                      ctrl.text = url;
                      setD(() {
                        okEstado = null;
                        estado = 'Probando conexión…';
                      });
                      final ok = await Api.i.probar(url);
                      if (!ctx.mounted) return;
                      setD(() {
                        okEstado = ok;
                        estado = ok ? 'Conexión correcta con $url' : 'No responde en $url';
                      });
                    },
              child: const Text('Probar'),
            ),
            FilledButton(
              onPressed: buscando
                  ? null
                  : () async {
                      await Api.i.guardarServidor(ctrl.text);
                      guardado = true;
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  } finally {
    ctrl.dispose();
  }
  return guardado;
}

/// Recarga los datos cada [intervalo] mientras la pantalla esté abierta,
/// para ver cambios hechos desde la web (casi en tiempo real).
mixin AutoRefresco<T extends StatefulWidget> on State<T> {
  Timer? _timer;
  Duration get intervalo => const Duration(seconds: 8);

  Future<void> refrescar();

  void _alCambiarServidor() {
    if (mounted) refrescar();
  }

  @override
  void initState() {
    super.initState();
    Api.i.servidorVersion.addListener(_alCambiarServidor);
    refrescar();
    _timer = Timer.periodic(intervalo, (_) {
      if (mounted) refrescar();
    });
  }

  @override
  void dispose() {
    Api.i.servidorVersion.removeListener(_alCambiarServidor);
    _timer?.cancel();
    super.dispose();
  }
}

/// Vista estándar para carga / error / vacío.
class Estado extends StatelessWidget {
  final bool cargando;
  final String? error;
  final bool vacio;
  final String textoVacio;
  final VoidCallback onReintentar;
  final Widget child;

  const Estado({
    super.key,
    required this.cargando,
    required this.error,
    required this.vacio,
    required this.onReintentar,
    required this.child,
    this.textoVacio = 'No hay datos',
  });

  @override
  Widget build(BuildContext context) {
    if (cargando && vacio && error == null) return const Esqueleto();
    if (error != null && vacio) {
      return _VistaErrorConexion(error: error!, onReintentar: onReintentar);
    }
    if (vacio)
      return Center(
        child: Text(textoVacio, style: const TextStyle(color: Colors.grey)),
      );
    return child;
  }
}

class _VistaErrorConexion extends StatefulWidget {
  final String error;
  final VoidCallback onReintentar;
  const _VistaErrorConexion({required this.error, required this.onReintentar});

  @override
  State<_VistaErrorConexion> createState() => _VistaErrorConexionState();
}

class _VistaErrorConexionState extends State<_VistaErrorConexion> {
  bool _buscando = false;

  Future<void> _buscar() async {
    setState(() => _buscando = true);
    final ok = await Api.i.buscarYConectar();
    if (!mounted) return;
    setState(() => _buscando = false);
    if (ok) {
      avisar(context, 'Conectado a ${Api.i.servidor}');
      widget.onReintentar();
    } else {
      avisar(context, 'No se encontró el servidor en la red wifi.', error: true);
    }
  }

  Future<void> _configurar() async {
    final cambiado = await mostrarConfiguracionServidor(context);
    if (cambiado && mounted) widget.onReintentar();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: Marca.grisAzul.withValues(alpha: .45), shape: BoxShape.circle),
                child: const Icon(Icons.wifi_off_rounded, size: 42, color: Marca.azul),
              ),
              const SizedBox(height: 14),
              const Text(
                'Sin conexión con el sistema',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Marca.azul),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(widget.error, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black87)),
              if (!kIsWeb) ...[
                const SizedBox(height: 6),
                Text(
                  'Servidor actual: ${Api.i.servidor}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: _buscando ? null : widget.onReintentar,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Reintentar'),
                  ),
                  if (!kIsWeb)
                    OutlinedButton.icon(
                      onPressed: _buscando ? null : _buscar,
                      icon: _buscando
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.wifi_find, size: 18),
                      label: Text(_buscando ? 'Buscando…' : 'Buscar servidor'),
                    ),
                ],
              ),
              if (!kIsWeb) ...[
                const SizedBox(height: 6),
                TextButton.icon(
                  onPressed: _buscando ? null : _configurar,
                  icon: const Icon(Icons.settings_outlined, size: 18),
                  label: const Text('Cambiar IP del servidor'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class EtiquetaStock extends StatelessWidget {
  final int stock;
  final int minimo;
  const EtiquetaStock(this.stock, {super.key, this.minimo = 5});

  @override
  Widget build(BuildContext context) {
    final color = stock <= 0
        ? Colors.red
        : stock <= minimo
        ? Colors.orange
        : Colors.green;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: color.shade50, borderRadius: BorderRadius.circular(12), border: Border.all(color: color.shade100)),
      child: Text(
        '$stock und',
        style: TextStyle(color: color.shade800, fontWeight: FontWeight.w600, fontSize: 12),
      ),
    );
  }
}

/// Foto del producto con aparición suave; si no hay foto, muestra el moño.
class FotoProducto extends StatelessWidget {
  final String? url;
  final double tam;
  final double? alto;
  final double radio;
  final Object? heroTag;
  const FotoProducto(this.url, {super.key, this.tam = 48, this.alto, this.radio = 10, this.heroTag});

  @override
  Widget build(BuildContext context) {
    final h = alto ?? tam;
    final vacio = Container(
      width: tam,
      height: h,
      decoration: BoxDecoration(gradient: Marca.degradadoSuave, borderRadius: BorderRadius.circular(radio)),
      padding: EdgeInsets.all(h * .18),
      child: Image.asset('assets/icono.png', fit: BoxFit.contain, opacity: const AlwaysStoppedAnimation(.55)),
    );
    Widget w = vacio;
    if (url != null && url!.isNotEmpty) {
      w = ClipRRect(
        borderRadius: BorderRadius.circular(radio),
        child: Image.network(
          url!,
          width: tam,
          height: h,
          fit: BoxFit.cover,
          gaplessPlayback: true, // al refrescar no parpadea
          frameBuilder: (_, child, frame, sync) =>
              sync ? child : AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: const Duration(milliseconds: 350), child: child),
          errorBuilder: (_, _, _) => vacio,
        ),
      );
    }
    return heroTag == null ? w : Hero(tag: heroTag!, child: w);
  }
}

/// Aparece con fundido y deslizamiento; [indice] escalona la animación en listas.
class Aparecer extends StatelessWidget {
  final Widget child;
  final int indice;
  const Aparecer({super.key, required this.child, this.indice = 0});

  @override
  Widget build(BuildContext context) {
    final ms = 350 + (indice.clamp(0, 10) * 45);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: ms),
      curve: Curves.easeOutCubic,
      builder: (_, t, c) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, 18 * (1 - t)), child: c),
      ),
      child: child,
    );
  }
}

/// Número que "cuenta" hasta su valor cuando cambia.
class NumeroAnimado extends StatelessWidget {
  final num valor;
  final String Function(num) formato;
  final TextStyle? estilo;
  const NumeroAnimado(this.valor, {super.key, required this.formato, this.estilo});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: valor.toDouble()),
    duration: const Duration(milliseconds: 700),
    curve: Curves.easeOutCubic,
    builder: (_, v, _) => Text(formato(v), style: estilo),
  );
}

/// Tarjeta de indicador con degradado.
class TarjetaKpi extends StatelessWidget {
  final String titulo;
  final num valor;
  final String Function(num) formato;
  final IconData icono;
  final List<Color> colores;
  final int indice;
  const TarjetaKpi({
    super.key,
    required this.titulo,
    required this.valor,
    required this.formato,
    required this.icono,
    required this.colores,
    this.indice = 0,
  });

  @override
  Widget build(BuildContext context) => Aparecer(
    indice: indice,
    child: Container(
      margin: const EdgeInsets.all(5),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: colores, begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [BoxShadow(color: colores.first.withValues(alpha: .28), blurRadius: 14, offset: const Offset(0, 6))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: .2), borderRadius: BorderRadius.circular(10)),
            child: Icon(icono, color: Colors.white, size: 20),
          ),
          const SizedBox(height: 10),
          FittedBox(
            child: NumeroAnimado(
              valor,
              formato: formato,
              estilo: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white),
            ),
          ),
          Text(titulo, style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: .9))),
        ],
      ),
    ),
  );
}

String entero(num v) => v.round().toString();
String pesosAnim(num v) => pesos(v.round());

/// Barra superior con el degradado de la marca.
AppBar barra(Widget titulo, {List<Widget>? acciones}) => AppBar(
  title: titulo,
  actions: acciones,
  flexibleSpace: Container(decoration: const BoxDecoration(gradient: Marca.degradado)),
);

/// Tarjetas "fantasma" con brillo que pasa, mientras cargan los datos.
class Esqueleto extends StatefulWidget {
  final int filas;
  const Esqueleto({super.key, this.filas = 6});

  @override
  State<Esqueleto> createState() => _EsqueletoState();
}

class _EsqueletoState extends State<Esqueleto> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));

  @override
  void initState() {
    super.initState();
    if (animacionesContinuas) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, _) {
      final t = _c.value * 3 - 1; // de -1 a 2: el brillo cruza la tarjeta
      final brillo = LinearGradient(
        colors: const [Color(0xFFE6EEF2), Color(0xFFF7FAFB), Color(0xFFE6EEF2)],
        stops: [(t - .3).clamp(0, 1), t.clamp(0, 1), (t + .3).clamp(0, 1)],
      );
      Widget caja(double w, double h) => Container(
        width: w,
        height: h,
        decoration: BoxDecoration(gradient: brillo, borderRadius: BorderRadius.circular(8)),
      );
      return ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(12),
        children: [
          for (var i = 0; i < widget.filas; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
              child: Row(
                children: [
                  caja(52, 52),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [caja(double.infinity, 14), const SizedBox(height: 8), caja(120, 12)],
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
    },
  );
}
