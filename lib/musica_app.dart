// Música de fondo de la app: una canción por zona (assets/sonidos/app_musica_*.m4a). Son versiones del mismo tema, así
// que al cambiar de zona la nueva entra en el compás equivalente, a tiempo con la que suena, y se funden sin corte. Las
// mezcla Android en un hilo suyo (MezcladorMusica.kt): aquí solo se decide cuál toca. En otros sistemas no hay música.
// No arranca si otra app ya está sonando, ni en teléfonos con poca memoria (`Sonido.liviano`).

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'imperio/minijuegos/sonido.dart';

class MusicaApp {
  MusicaApp._();

  static double get _volumen => .3 * Sonido.gananciaMusica;
  static const _canal = MethodChannel('rey_cagon/equipo');

  static String? _zona, _sonando;
  static double _fuerza = 0; // de la que suena, 0 a 1, antes de los ajustes
  static bool _secreto = false, _visible = true, _moviendo = false, _mirar = true;
  static double _nivel = 0;
  static final _fuera = Stopwatch();
  static int _tapas = 0;

  static void iniciar() {
    if (Sonido.apagado) return;
    Sonido.niveles.addListener(_ajustar);
    AppLifecycleListener(onHide: () => _ver(false), onShow: () => _ver(true));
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
    // Salió y volvió enseguida: lo que todavía suena puede ser la cola de esta misma música.
    if (si) _mirar = _mirar || _fuera.elapsedMilliseconds > 1500;
    _fuera
      ..reset()
      ..start();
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

  /// Lleva lo que suena a lo que toca. Uno a la vez: si algo cambia mientras tanto, el bucle lo alcanza.
  static Future<void> _ajustar() async {
    if (Sonido.apagado || _moviendo) return;
    _moviendo = true;
    try {
      while (_toca != (_sonando, _fuerza) || (_sonando != null && _nivel != _volumen)) {
        final (nueva, fuerza) = _toca;
        // Con música propia de la persona, la app no se mete. Solo se mira al abrir o volver: después, lo que suena
        // puede ser un efecto de aquí mismo. Si estaba ocupado, se vuelve a mirar en el próximo cambio.
        if (nueva != null && _mirar) {
          if (await _canal.invokeMethod<bool>('suena') ?? false) return;
          _mirar = false;
        }
        final ms = nueva == null || _sonando == null ? 400 : (nueva == _sonando ? 500 : 2100); // un compás para cruzarse
        // En silencio no se baja el volumen de golpe: el fundido lo hace.
        if (nueva != null) _nivel = _volumen;
        await _canal.invokeMethod<void>('musica', {'cancion': nueva, 'fuerza': fuerza.toDouble(), 'ms': ms, 'volumen': _nivel.clamp(0.0, 1.0)});
        _sonando = nueva;
        _fuerza = fuerza;
      }
    } catch (_) {
      // Sin audio la app sigue igual.
    } finally {
      _moviendo = false;
    }
  }
}
