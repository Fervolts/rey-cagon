// Música de fondo de la app: una canción por zona (assets/sonidos/app_musica_*.m4a). Son versiones del mismo tema, así
// que al cambiar de zona la nueva entra en el compás equivalente, a tiempo con la que suena, y se funden sin corte.
// No arranca si otra app ya está sonando, ni en teléfonos con poca memoria (`Sonido.liviano`).

import 'dart:async';
import 'dart:math';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'imperio/minijuegos/sonido.dart';

/// Tempo y compases de cada loop (los mismos de scripts/sonidos_app.py).
const _rejilla = {'base': (109.98, 80), 'imperio': (116.66, 66), 'secreto': (118.67, 77)};

/// Por cada 4 compases de la primera canción, en qué compás de la segunda entrar: donde los acordes de lo que sigue se
/// parecen más (medido sobre las grabaciones; si cambia una canción, hay que volver a medir).
const _empalmes = {
  'base>imperio': [48, 42, 46, 26, 44, 48, 42, 46, 40, 44, 24, 42, 46, 40, 44, 48, 42, 46, 40, 44],
  'base>secreto': [4, 8, 28, 32, 28, 8, 8, 8, 32, 4, 4, 8, 8, 32, 28, 8, 8, 8, 32, 28],
  'imperio>base': [50, 50, 52, 56, 62, 66, 70, 34, 78, 58, 22, 26, 70, 34, 38, 48, 48],
  'imperio>secreto': [52, 52, 32, 52, 32, 28, 8, 8, 24, 28, 32, 28, 8, 8, 64, 8, 28],
  'secreto>base': [2, 2, 6, 2, 56, 32, 2, 2, 2, 6, 44, 48, 52, 6, 2, 6, 2, 2, 2, 56],
  'secreto>imperio': [38, 40, 42, 40, 42, 26, 40, 44, 40, 30, 42, 46, 8, 4, 26, 56, 56, 54, 8, 44],
};

/// Punto de [b] que corresponde a [ms] de [a], en milisegundos: compás equivalente y mismo punto dentro del compás.
double empalme(String a, String b, double ms) {
  final (bpmA, nA) = _rejilla[a]!;
  final (bpmB, nB) = _rejilla[b]!;
  final compas = (ms * bpmA / 240000) % nA;
  final bloque = compas ~/ 4;
  return (_empalmes['$a>$b']![bloque] + compas - bloque * 4) % nB * 240000 / bpmB;
}

class MusicaApp {
  MusicaApp._();

  static double get _volumen => .3 * Sonido.gananciaMusica;
  static const _canal = MethodChannel('rey_cagon/equipo');

  static final _pistas = <String, AudioPlayer>{};
  static String? _zona, _sonando;
  static double _fuerza = 0; // de la que suena, 0 a 1, antes de los ajustes
  static bool _secreto = false, _visible = true, _moviendo = false, _mirar = true;
  static int _tapas = 0;

  /// Cuánto tarda el teléfono en saltar a un punto de la canción. Se aprende en cada cambio.
  static double _demora = 120;

  static void iniciar() {
    if (Sonido.apagado) return;
    Sonido.niveles.addListener(_nivel);
    AppLifecycleListener(onHide: () => _ver(false), onShow: () => _ver(true));
  }

  static void _nivel() {
    // A mitad de un fundido no se toca: el fundido lee el nivel en cada paso.
    if (!_moviendo) _pistas[_sonando]?.setVolume(_v(_fuerza)).ignore();
    _ajustar();
  }

  /// La canción de la zona que se ve: 'trono', 'base', 'imperio', 'bano' o null (silencio).
  static void poner(String? zona) {
    _zona = zona;
    _ajustar();
  }

  /// El lado secreto del TRONO tiene la suya mientras se ve.
  static void secreto(bool si) {
    if (si == _secreto) return;
    _secreto = si;
    _ajustar();
  }

  /// Calla la música mientras hay algo con su propio audio (minijuego, racha, explosión). Cada [tapar] lleva su [destapar].
  static void tapar() {
    _tapas++;
    _ajustar();
  }

  static void destapar() {
    if (_tapas > 0) _tapas--;
    _ajustar();
  }

  static void _ver(bool si) {
    _visible = si;
    if (si) _mirar = true;
    _ajustar();
  }

  /// Qué canción toca y con cuánta fuerza. El baño no tiene la suya: sigue la base, bajita para leer.
  static (String?, double) get _toca {
    if (Sonido.mudo || Sonido.liviano || _volumen == 0 || !_visible || _tapas > 0) return (null, 0);
    return switch (_zona) {
      'trono' => (_secreto ? 'secreto' : 'base', 1),
      'bano' => ('base', .4),
      final z => (z, z == null ? 0 : 1),
    };
  }

  /// Lleva lo que suena a lo que toca. Uno a la vez: si algo cambia a mitad del fundido, el bucle lo alcanza.
  static Future<void> _ajustar() async {
    if (Sonido.apagado || _moviendo) return;
    _moviendo = true;
    try {
      while (_toca != (_sonando, _fuerza)) {
        final (nueva, fuerza) = _toca;
        final antes = _sonando, vieja = _pistas[antes], tenia = _fuerza;
        if (nueva == null) {
          if (_visible) await _fundir(400, (t) => [vieja!.setVolume(_v(tenia * (1 - t)))]);
          _sonando = null;
          _fuerza = 0;
          await vieja!.pause();
        } else if (nueva == antes) {
          _fuerza = fuerza;
          await _fundir(500, (t) => [vieja!.setVolume(_v(tenia + (fuerza - tenia) * t))]);
        } else {
          // Con música propia de la persona, la app no se mete. Solo se mira al abrir o volver: después, lo que
          // suena puede ser un efecto de aquí mismo. Si estaba ocupado, se vuelve a mirar en el próximo cambio.
          if (_mirar && (await _canal.invokeMethod<bool>('suena') ?? false)) return;
          _mirar = false;
          await Sonido.mezclar();
          final p = await _pista(nueva);
          await p.setVolume(0);
          if (vieja == null) {
            await p.resume();
          } else {
            await _alinear(antes!, vieja, nueva, p);
          }
          _sonando = nueva;
          _fuerza = fuerza;
          // Seno y coseno: la suma se oye pareja todo el cruce.
          await _fundir(vieja == null ? 400 : 1000, (t) => [
                p.setVolume(_v(fuerza * sin(t * pi / 2))),
                if (vieja != null) vieja.setVolume(_v(tenia * cos(t * pi / 2))),
              ]);
          await vieja?.pause();
        }
      }
    } catch (_) {
      // Sin audio la app sigue igual.
    } finally {
      _moviendo = false;
    }
  }

  /// Arranca [p] todavía muda en el punto que corresponde a [vieja] y corrige lo que tardó el salto.
  static Future<void> _alinear(String a, AudioPlayer vieja, String b, AudioPlayer p) async {
    final (bpm, n) = _rejilla[b]!;
    final largo = n * 240000 / bpm;
    Future<double> falta() async {
      final destino = empalme(a, b, (await vieja.getCurrentPosition())!.inMilliseconds.toDouble());
      return destino - (await p.getCurrentPosition())!.inMilliseconds;
    }

    for (var i = 0; i < 3; i++) {
      final destino = empalme(a, b, (await vieja.getCurrentPosition())!.inMilliseconds + _demora);
      await p.seek(Duration(milliseconds: (destino % largo).round()));
      if (i == 0) await p.resume();
      await Future<void>.delayed(const Duration(milliseconds: 150));
      final f = await falta();
      if (f.abs() < 25) return;
      // Más de un segundo no es demora: la vieja cruzó a otro bloque entre las dos medidas. Se repite el salto.
      if (f.abs() < 1000) _demora = (_demora + f).clamp(0, 800);
    }
  }

  static Future<AudioPlayer> _pista(String nombre) async {
    if (_pistas[nombre] case final ya?) return ya;
    final p = AudioPlayer();
    await p.setReleaseMode(ReleaseMode.loop);
    await p.setSource(AssetSource('sonidos/app_musica_$nombre.m4a'));
    return _pistas[nombre] = p;
  }

  static double _v(double fuerza) => (_volumen * fuerza).clamp(0.0, 1.0);

  static Future<void> _fundir(int ms, List<Future<void>> Function(double t) paso) async {
    final reloj = Stopwatch()..start();
    double t;
    do {
      t = min(1, reloj.elapsedMilliseconds / ms);
      await Future.wait(paso(t));
      if (t < 1) await Future<void>.delayed(const Duration(milliseconds: 30));
    } while (t < 1);
  }
}
