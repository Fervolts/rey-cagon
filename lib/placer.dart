import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'accesorios.dart';
import 'animaciones.dart';
import 'emoji.dart';
import 'idioma.dart';
import 'main.dart' show conReintento, db;
import 'tema.dart';

/// Cagadas que pide la hoja secreta de Tips.
const minimoSecreto = 10;

/// Las cuentas creadas antes de esto son early birds: ven la hoja sin el mínimo.
/// El servidor aplica la misma regla (trigger validar_secreto).
final finEarlyBirds = DateTime.parse('2026-10-20T00:00:00-04:00');

/// Si esta cuenta ya encontró el secreto. Lo llena el ranking al cargar y lo prende
/// [desbloquearSecreto]; cualquier módulo (logros, ranking) puede escucharlo.
final secretoAbierto = ValueNotifier<bool>(false);

/// Abre el secreto: guarda placer_desbloqueado y hace la ceremonia del mojón que felicita.
/// Con [esquina] (la esquina doblada en pantalla, en coordenadas globales) primero se pasa la
/// página desde ahí. Devuelve false si el servidor no lo dejó (trigger validar_secreto).
Future<bool> desbloquearSecreto(BuildContext context, {Rect? esquina}) async {
  final yo = db.auth.currentUser?.id;
  if (yo == null) return false;
  try {
    await conReintento(() => db.from('profiles').update({'placer_desbloqueado': true}).eq('id', yo));
  } catch (_) {
    return false;
  }
  if (!context.mounted) return true;
  final navegador = Navigator.of(context);
  if (esquina != null && movimiento(context) != Movimiento.nada) {
    await navegador.push(PageRouteBuilder<void>(
      opaque: false,
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (_, _, _) => _PasarPagina(esquina: esquina),
    ));
  }
  await navegador.push(PageRouteBuilder<void>(
    opaque: false,
    barrierColor: Colors.black54,
    transitionDuration: Duration.zero,
    pageBuilder: (_, _, _) => const _Felicidades(),
  ));
  secretoAbierto.value = true;
  return true;
}

Map<int, String> get _etiquetas => {
  1: tr('Destructiva', 'Destructive'),
  2: tr('Dolorosa', 'Painful'),
  3: tr('Meh, dolió', 'Meh, it hurt'),
  4: tr('Normal', 'Normal'),
  5: tr('Rica', 'Tasty'),
  6: tr('Placentera', 'Pleasurable'),
  7: tr('Celestial', 'Celestial'),
};

/// Las etiquetas se guardan en español; esto es solo lo que se ve.
const _etiquetasEn = {
  'dolorosa': 'painful',
  'sangrante': 'bleeding',
  'ardiente': 'burning',
  'virtuosa': 'virtuous',
  'placentera': 'pleasurable',
  'liberadora': 'liberating',
};

/// Imagen de la escala: mojón carbonizado en 1, con alas en 7 y 💩 normal en el medio.
Widget iconoPlacer(int valor, {double tamano = 32}) {
  if (valor <= 1) return Image.asset('assets/img/mojon_carbonizado.webp', width: tamano, height: tamano);
  if (valor >= 7) return Image.asset('assets/img/mojon_angel.webp', width: tamano, height: tamano);
  return Emoji('💩', tamano: tamano * .8);
}

/// Cómo se ve una etiqueta en el idioma de la app.
String nombreEtiqueta(String e) => enIngles ? (_etiquetasEn[e] ?? e) : e;

const destructivas = ['dolorosa', 'sangrante', 'ardiente'];
const placenteras = ['virtuosa', 'placentera', 'liberadora'];

/// Respuesta de la pregunta secreta.
typedef Calificacion = ({int? placer, Set<String> etiquetas});

/// La pregunta secreta después de cada cagada. null si la cierra sin responder.
Future<Calificacion?> preguntarPlacer(BuildContext context) => showModalBottomSheet<Calificacion>(
      context: context,
      isScrollControlled: true,
      builder: (context) => const _Pregunta(),
    );

class _Pregunta extends StatefulWidget {
  const _Pregunta();

  @override
  State<_Pregunta> createState() => _PreguntaState();
}

class _PreguntaState extends State<_Pregunta> {
  int? _placer;
  final _etiquetas = <String>{};

  Widget _chips(List<String> cuales) => Wrap(
        spacing: 6,
        runSpacing: 6,
        alignment: WrapAlignment.center,
        children: [
          for (final e in cuales)
            FilterChip(
              label: Text(nombreEtiqueta(e).toUpperCase()),
              selected: _etiquetas.contains(e),
              onSelected: (si) => setState(() => si ? _etiquetas.add(e) : _etiquetas.remove(e)),
            ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final p = paleta(context);
    final respondio = _placer != null || _etiquetas.isNotEmpty;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Rotulo(tr('Pregunta secreta', 'Secret question')),
            const SizedBox(height: 8),
            Center(child: MojonDelMomento(placer: _placer, etiquetas: _etiquetas, tamano: 110)),
            const SizedBox(height: 12),
            Text(tr('¿Lo disfrutaste?', 'Did you enjoy it?'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
            Text(tr('Del 1 al 7, ¿cuánto?', 'From 1 to 7, how much?'), textAlign: TextAlign.center, style: TextStyle(color: p.textoSuave)),
            const SizedBox(height: 12),
            Row(
              children: [
                for (var v = 1; v <= 7; v++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: (v == _placer ? FilledButton.new : OutlinedButton.new)(
                        onPressed: () => setState(() => _placer = v),
                        style: ButtonStyle(
                          padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 8)),
                          minimumSize: const WidgetStatePropertyAll(Size.zero),
                        ),
                        child: Column(
                          children: [
                            if (v == 1 || v == 7) iconoPlacer(v, tamano: 30) else const SizedBox(height: 30),
                            Text('$v', style: numeros(context, tamano: 16, weight: FontWeight.w800, color: v == _placer ? p.sobrePrimario : null)),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Text(tr('DESTRUCTIVA', 'DESTRUCTIVE'), style: numeros(context, tamano: 10, color: p.textoSuave)),
                const Spacer(),
                Text(tr('CELESTIAL', 'CELESTIAL'), style: numeros(context, tamano: 10, color: p.textoSuave)),
              ],
            ),
            const SizedBox(height: 14),
            Rotulo(tr('Lo malo', 'The bad')),
            const SizedBox(height: 6),
            _chips(destructivas),
            const SizedBox(height: 12),
            Rotulo(tr('Lo bueno', 'The good')),
            const SizedBox(height: 6),
            _chips(placenteras),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: respondio ? () => Navigator.pop(context, (placer: _placer, etiquetas: _etiquetas)) : null,
              child: Text(tr('LISTO', 'DONE')),
            ),
            TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Me reservo el comentario', 'No comment'))),
          ],
        ),
      ),
    );
  }
}

/// El 💩 de la pregunta: cara del meme, o enojado con rayos si fue destructiva. El 1 lo
/// carboniza y el 7 le pone alas. Lo malo: 💦 (dolorosa), rojo y 🩸 (sangrante), 🔥 (ardiente).
/// Lo bueno: aureola (virtuosa), ✨ (placentera), flota (liberadora). Con las tres buenas
/// brilla como oro; con las tres malas se vuelve demonio (cuernos, brillo rojo, tiembla).
class MojonDelMomento extends StatefulWidget {
  const MojonDelMomento({super.key, required this.placer, required this.etiquetas, this.tamano = 96});

  final int? placer;
  final Set<String> etiquetas;
  final double tamano;

  @override
  State<MojonDelMomento> createState() => _MojonDelMomentoState();
}

class _MojonDelMomentoState extends State<MojonDelMomento> with SingleTickerProviderStateMixin {
  late final _reloj = AnimationController(vsync: this, duration: const Duration(seconds: 2));

  // Solo se mueve con animaciones completas; si no, se queda en su primer cuadro.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animar = movimiento(context) == Movimiento.completo;
    if (animar && !_reloj.isAnimating) {
      _reloj.repeat();
    } else if (!animar && _reloj.isAnimating) {
      _reloj
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _reloj.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.tamano;
    final e = widget.etiquetas;
    final oro = placenteras.every(e.contains);
    final infierno = destructivas.every(e.contains);
    final malas = destructivas.where(e.contains).length;
    final buenas = placenteras.where(e.contains).length;
    // La nota manda: con 4 o más la cara no se enoja aunque marque algo malo. Sin nota,
    // deciden las etiquetas.
    final destructiva = widget.placer != null ? widget.placer! <= 3 : malas > buenas;
    return AnimatedBuilder(
      animation: _reloj,
      builder: (context, _) {
        final v = _reloj.value;
        // Cara según cómo le fue: enojado con rayos si fue destructiva, la del meme si no.
        // 1: carbonizado, cuerpo negro con la cara como brasas y echando humo.
        final cara = widget.placer == 1
            ? 'assets/img/mojon_carbonizado_cara.webp'
            : destructiva
                ? 'assets/img/mojon_enojado.webp'
                : 'assets/img/mojon_meme.webp';
        Widget mojon = Image.asset(cara, width: t, height: t);
        if (e.contains('sangrante')) {
          mojon = ColorFiltered(colorFilter: const ColorFilter.mode(Color(0xFFFF6B6B), BlendMode.modulate), child: mojon);
        }
        if (oro) mojon = efectoAvatar(mojon, 2, v * 3);
        final temblor = infierno ? math.sin(v * math.pi * 40) * 5 : e.contains('dolorosa') ? math.sin(v * math.pi * 24) * 2 : 0.0;
        // Liberadora: se eleva y flota, liviano.
        final flota = e.contains('liberadora') ? -t * .12 + math.sin(v * 2 * math.pi) * t * .06 : 0.0;
        return SizedBox(
          width: t * 1.7,
          height: t * 1.5,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              // Las tres malas: modo demonio, con un brillo rojo que late detrás.
              if (infierno)
                Positioned(
                  top: t * .2,
                  child: Container(
                    width: t * 1.3,
                    height: t * 1.3,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [
                        const Color(0xFFE0261A).withValues(alpha: .35 + .3 * math.sin(v * 2 * math.pi * 2).abs()),
                        const Color(0x00E0261A),
                      ]),
                    ),
                  ),
                ),
              if (widget.placer == 1)
                // Humo saliendo por un lado, para no tapar los rayos.
                Positioned(
                  top: t * .2 - 10 * v,
                  right: t * .05,
                  child: Opacity(opacity: 1 - v * .7, child: Transform.rotate(angle: -math.pi / 3, child: Emoji('💨', tamano: t * .5))),
                ),
              if (e.contains('ardiente'))
                Positioned(
                  top: -t * .1,
                  child: Transform.scale(scaleY: 1 + .06 * math.sin(v * 2 * math.pi * 3), child: Emoji('🔥', tamano: t * 1.1)),
                ),
              // 7: alas. El ala de Fluent es derecha (hombro a la izquierda); la izquierda va volteada.
              if (widget.placer == 7) ...[
                Positioned(
                  left: 0,
                  top: t * .2 + flota,
                  child: Transform.flip(flipX: true, child: Emoji('🪽', tamano: t * .7)),
                ),
                Positioned(right: 0, top: t * .2 + flota, child: Emoji('🪽', tamano: t * .7)),
              ],
              Positioned(top: t * .3 + flota, child: Transform.translate(offset: Offset(temblor, 0), child: mojon)),
              if (infierno)
                Positioned(
                  top: t * .12 + flota,
                  child: Transform.translate(
                    offset: Offset(temblor, 0),
                    child: Image.asset('assets/img/cuernos.webp', width: t * .85),
                  ),
                ),
              if (destructiva)
                Positioned(
                  top: -t * .12 + 3 * math.sin(v * 2 * math.pi * 4),
                  child: Image.asset('assets/img/rayos.webp', width: t * .9),
                ),
              if (e.contains('virtuosa'))
                Positioned(
                  top: t * .12 + flota,
                  child: Container(
                    width: t * .6,
                    height: t * .16,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.all(Radius.elliptical(t * .3, t * .08)),
                      border: Border.all(color: acento, width: t * .045),
                      boxShadow: [BoxShadow(color: acento.withValues(alpha: .7), blurRadius: 10)],
                    ),
                  ),
                ),
              if (e.contains('placentera'))
                for (final (i, (dx, dy)) in const [(-.75, -.6), (.8, -.4), (-.7, .7), (.75, .75)].indexed)
                  Align(
                    alignment: Alignment(dx, dy),
                    child: Opacity(
                      opacity: .5 + .5 * math.sin(v * 2 * math.pi + i),
                      child: Emoji('✨', tamano: t * .26),
                    ),
                  ),
              if (e.contains('dolorosa')) Positioned(right: t * .2, top: t * .25, child: Emoji('💦', tamano: t * .32)),
              if (e.contains('sangrante'))
                Positioned(
                  left: t * .35,
                  top: t * 1.05 + 6 * v,
                  child: Opacity(opacity: 1 - v * .6, child: Emoji('🩸', tamano: t * .26)),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// La nota promedio en palabras, para el chisme del ranking secreto.
String etiquetaPromedio(Object promedio) => _etiquetas[(num.parse('$promedio')).round().clamp(1, 7)]!;

/// Esquina doblada al final de Tips. Al arrastrarla hacia arriba se pasa la página y aparece
/// el mojón que desbloquea el ranking secreto.
class HojaSecreta extends StatefulWidget {
  const HojaSecreta({super.key, this.onDescubierta});

  /// Se llama al cerrar las felicidades: la hoja ya no tiene que volver a salir.
  final VoidCallback? onDescubierta;

  @override
  State<HojaSecreta> createState() => _HojaSecretaState();
}

class _HojaSecretaState extends State<HojaSecreta> with SingleTickerProviderStateMixin {
  static const _minima = 52.0;
  double _doblez = _minima;
  late final _vuelta = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));

  @override
  void dispose() {
    _vuelta.dispose();
    super.dispose();
  }

  Future<void> _soltar(double alto) async {
    if (_doblez < 150) {
      setState(() => _doblez = _minima);
      return;
    }
    // Pasa la página: la esquina crece hasta tapar todo y se abre el secreto.
    final desde = _doblez;
    void crecer() => setState(() => _doblez = desde + (alto * 2 - desde) * Curves.easeIn.transform(_vuelta.value));
    _vuelta.addListener(crecer);
    await _vuelta.forward();
    _vuelta.removeListener(crecer);
    if (!mounted) return;
    if (await desbloquearSecreto(context)) widget.onDescubierta?.call();
    if (!mounted) return;
    _vuelta.reset();
    setState(() => _doblez = _minima);
  }

  @override
  Widget build(BuildContext context) {
    final alto = MediaQuery.sizeOf(context).height;
    // Zona de toque de 72 px; el doblez crece hacia arriba y a la izquierda, fuera de ella.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      // Arrastre vertical y no pan: así le gana al scroll de la lista de Tips.
      onVerticalDragUpdate: (d) => setState(() => _doblez = (_doblez - d.delta.dy).clamp(_minima, alto)),
      onVerticalDragEnd: (_) => _soltar(alto),
      child: SizedBox(
        width: 72,
        height: 72,
        child: OverflowBox(
          alignment: Alignment.bottomRight,
          minWidth: 0,
          minHeight: 0,
          maxWidth: _doblez,
          maxHeight: _doblez,
          child: CustomPaint(size: Size.square(_doblez), painter: _Doblez(paleta(context))),
        ),
      ),
    );
  }
}

/// Esquina de hoja doblada: debajo se ve café y encima el reverso del papel, curvo.
class _Doblez extends CustomPainter {
  _Doblez(this.p);

  final Paleta p;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final debajo = Path()
      ..moveTo(s, 0)
      ..lineTo(s, s)
      ..lineTo(0, s)
      ..close();
    canvas.drawPath(debajo, Paint()..color = const Color(0xFF5A3418));
    // El reverso sale del doblez hacia la esquina contraria, con la punta un poco enrollada.
    final reverso = Path()
      ..moveTo(s, 0)
      ..quadraticBezierTo(s * .45, s * .2, s * .12, s * .12)
      ..quadraticBezierTo(s * .2, s * .45, 0, s)
      ..close();
    canvas.drawShadow(reverso, Colors.black, 4, false);
    canvas.drawPath(
      reverso,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white, p.suave, p.bordeFuerte],
          stops: const [0, .55, 1],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_Doblez viejo) => true;
}

/// El mojón que se acerca a la pantalla y felicita.
class _Felicidades extends StatefulWidget {
  const _Felicidades();

  @override
  State<_Felicidades> createState() => _FelicidadesState();
}

class _FelicidadesState extends State<_Felicidades> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Sin animaciones sale ya armado: mojón, chispas y el globo.
    if (_c.isAnimating || _c.isCompleted) return;
    if (movimiento(context) == Movimiento.nada) {
      _c.value = 1;
    } else {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ancho = MediaQuery.sizeOf(context).width;
    return GestureDetector(
      onTap: () => Navigator.pop(context),
      child: Material(
        color: Colors.transparent,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final v = _c.value;
            // Se acerca desde lejos con rebote y tiembla un poco al llegar.
            final cerca = Curves.elasticOut.transform((v / .7).clamp(0, 1));
            final tiembla = v > .55 ? math.sin(v * 60) * .05 * (1 - v) : 0.0;
            final globo = ((v - .55) / .3).clamp(0.0, 1.0);
            return Stack(
              alignment: Alignment.center,
              children: [
                for (final (i, (dx, dy)) in const [(-.7, -.5), (.75, -.35), (-.6, .45), (.65, .5), (0.0, -.75)].indexed)
                  Align(
                    alignment: Alignment(dx, dy),
                    child: Opacity(
                      opacity: globo,
                      child: Transform.rotate(angle: i * .7 + v * 2, child: const Emoji('✨', tamano: 44)),
                    ),
                  ),
                Transform.translate(
                  offset: Offset(0, -40 * globo),
                  child: Transform.rotate(
                    angle: tiembla,
                    child: Transform.scale(scale: .1 + cerca * 1.0, child: Emoji('💩', tamano: ancho * .55)),
                  ),
                ),
                Align(
                  alignment: const Alignment(0, .62),
                  child: Opacity(
                    opacity: globo,
                    child: Transform.scale(
                      scale: .8 + .2 * globo,
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 24),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Colors.black, width: 2)),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(tr('¡FELICIDADES!', 'CONGRATULATIONS!'),
                                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Colors.black)),
                            const SizedBox(height: 4),
                            Text(tr('Descubriste el secreto.\nAhora puedes ver el secreto de los demás.', "You found the secret.\nNow you can see everyone else's secret."),
                                textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: Colors.black)),
                            const SizedBox(height: 8),
                            Text.rich(
                              TextSpan(children: [
                                TextSpan(text: tr('En el ranking toca ', 'On the leaderboard tap ')),
                                const WidgetSpan(alignment: PlaceholderAlignment.middle, child: Emoji('🤫', tamano: 16)),
                                TextSpan(text: tr(' junto al periodo', ' next to the period')),
                              ]),
                              style: TextStyle(fontSize: 12, color: Colors.black54),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// La página que se pasa desde una esquina doblada hasta tapar la pantalla. Se cierra sola.
class _PasarPagina extends StatefulWidget {
  const _PasarPagina({required this.esquina});

  final Rect esquina;

  @override
  State<_PasarPagina> createState() => _PasarPaginaState();
}

class _PasarPaginaState extends State<_PasarPagina> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 520))
    ..forward().whenComplete(() {
      if (mounted) Navigator.pop(context);
    });

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.esquina;
    // El doblez es un triángulo anclado en la punta: con catetos de ancho + alto tapa todo lo de arriba a la izquierda.
    final hasta = 1.1 * (e.right + e.bottom);
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final lado = e.width + (hasta - e.width) * Curves.easeIn.transform(_c.value);
          return Stack(
            children: [
              Positioned(
                left: e.right - lado,
                top: e.bottom - lado,
                width: lado,
                height: lado,
                child: CustomPaint(painter: _Doblez(paleta(context))),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Esquinita doblada que sale a veces en la tarjeta de YO, desde [minimoSecreto] cagadas y
/// mientras no tenga el secreto. Se toca o se jala hacia arriba para pasar la página.
class EsquinaSecreta extends StatefulWidget {
  const EsquinaSecreta({super.key, required this.total});

  /// Cagadas de la cuenta, las mismas que ya muestra la tarjeta.
  final int total;

  @override
  State<EsquinaSecreta> createState() => _EsquinaSecretaState();
}

class _EsquinaSecretaState extends State<EsquinaSecreta> with SingleTickerProviderStateMixin {
  static const _minima = 26.0;
  static const _jalon = 64.0;
  // Una de cada tres veces que se abre YO: tiene que parecer un descuido, no un botón.
  final _sale = math.Random().nextInt(3) == 0;
  bool? _abierto;
  double _doblez = _minima;
  bool _pasando = false;
  late final _respira = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));

  @override
  void initState() {
    super.initState();
    if (!_sale) return;
    final yo = db.auth.currentUser?.id;
    if (yo == null) return;
    db.from('profiles').select('placer_desbloqueado').eq('id', yo).maybeSingle().then((r) {
      if (mounted) setState(() => _abierto = r?['placer_desbloqueado'] == true);
    }).catchError((_) => null);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Se levanta un poquito cada tanto, solo con animaciones completas.
    if (movimiento(context) == Movimiento.completo) {
      if (!_respira.isAnimating) _respira.repeat();
    } else {
      _respira.stop();
    }
  }

  @override
  void dispose() {
    _respira.dispose();
    super.dispose();
  }

  Future<void> _pasar() async {
    if (_pasando) return;
    _pasando = true;
    final caja = context.findRenderObject() as RenderBox?;
    final esquina = caja != null && caja.hasSize ? caja.localToGlobal(Offset.zero) & caja.size : null;
    HapticFeedback.lightImpact();
    final listo = await desbloquearSecreto(context, esquina: esquina);
    if (!mounted) return;
    setState(() {
      _pasando = false;
      _doblez = _minima;
      if (listo) _abierto = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_sale || _abierto != false || widget.total < minimoSecreto) return const SizedBox.shrink();
    return ValueListenableBuilder<bool>(
      valueListenable: secretoAbierto,
      builder: (context, abierto, _) {
        if (abierto) return const SizedBox.shrink();
        return Semantics(
          button: true,
          label: tr('Esquina doblada', 'Folded corner'),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _pasar,
            onVerticalDragUpdate: (d) => setState(() => _doblez = (_doblez - d.delta.dy).clamp(_minima, _jalon)),
            onVerticalDragEnd: (_) {
              if (_doblez >= _jalon * .7) {
                _pasar();
              } else {
                setState(() => _doblez = _minima);
              }
            },
            // Zona de toque de 48 px con el doblez pegado a la punta de abajo a la derecha.
            child: SizedBox.square(
              dimension: 48,
              child: AnimatedBuilder(
                animation: _respira,
                builder: (context, _) {
                  final v = _respira.value;
                  // Un levantón corto al principio de cada vuelta y quieto el resto.
                  final extra = v < .25 ? 6 * math.sin(v / .25 * math.pi) : 0.0;
                  final lado = _doblez + extra;
                  return OverflowBox(
                    alignment: Alignment.bottomRight,
                    minWidth: 0,
                    minHeight: 0,
                    maxWidth: lado,
                    maxHeight: lado,
                    child: CustomPaint(size: Size.square(lado), painter: _Doblez(paleta(context))),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}
