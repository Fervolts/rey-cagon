// Música de fondo de la app: una canción por zona (assets/sonidos/app_musica_*.m4a). Cada una guarda por dónde iba.
// No arranca si otra app ya está sonando, ni en teléfonos con poca memoria (`Sonido.liviano`).

import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'imperio/minijuegos/sonido.dart';

class MusicaApp {
  MusicaApp._();

  static double get _volumen => (.3 * Sonido.gananciaMusica).clamp(0.0, 1.0);
  static const _canal = MethodChannel('rey_cagon/equipo');

  static final _pistas = <String, AudioPlayer>{};
  static String? _zona, _sonando;
  static bool _fiebre = false, _visible = true, _moviendo = false, _mirar = true;
  static int _tapas = 0;

  static void iniciar() {
    if (Sonido.apagado) return;
    Sonido.niveles.addListener(_nivel);
    AppLifecycleListener(onHide: () => _ver(false), onShow: () => _ver(true));
  }

  static void _nivel() {
    // A mitad de un fundido no se toca: el fundido lee el nivel en cada paso.
    if (!_moviendo) _pistas[_sonando]?.setVolume(_volumen).ignore();
    _ajustar();
  }

  /// La canción de la zona que se ve: 'base', 'imperio' o null (silencio).
  static void poner(String? zona) {
    _zona = zona;
    _ajustar();
  }

  /// La fiebre dorada cambia la canción del Imperio mientras dura.
  static void fiebre(bool si) {
    if (si == _fiebre) return;
    _fiebre = si;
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

  static String? get _toca {
    if (Sonido.mudo || Sonido.liviano || _volumen == 0 || !_visible || _tapas > 0) return null;
    return _zona == 'imperio' && _fiebre ? 'fiebre' : _zona;
  }

  /// Lleva lo que suena a lo que toca. Uno a la vez: si algo cambia a mitad del fundido, el bucle lo alcanza.
  static Future<void> _ajustar() async {
    if (Sonido.apagado || _moviendo) return;
    _moviendo = true;
    try {
      while (_toca != _sonando) {
        final antes = _pistas[_sonando];
        if (antes != null) {
          if (_visible) await _fundir(antes, sube: false);
          await antes.pause();
        }
        _sonando = null;
        final nueva = _toca;
        if (nueva == null) continue;
        // Con música propia de la persona, la app no se mete. Solo se mira al abrir o volver: después, lo que
        // suena puede ser un efecto de aquí mismo. Si estaba ocupado, se vuelve a mirar en el próximo cambio.
        if (_mirar && (await _canal.invokeMethod<bool>('suena') ?? false)) return;
        _mirar = false;
        await Sonido.mezclar();
        final p = await _pista(nueva);
        await p.setVolume(0);
        await p.resume();
        _sonando = nueva;
        await _fundir(p, sube: true);
      }
    } catch (_) {
      // Sin audio la app sigue igual.
    } finally {
      _moviendo = false;
    }
  }

  static Future<AudioPlayer> _pista(String nombre) async {
    if (_pistas[nombre] case final ya?) return ya;
    final p = AudioPlayer();
    await p.setReleaseMode(ReleaseMode.loop);
    await p.setSource(AssetSource('sonidos/app_musica_$nombre.m4a'));
    return _pistas[nombre] = p;
  }

  static Future<void> _fundir(AudioPlayer p, {required bool sube}) async {
    for (var i = 1; i <= 8; i++) {
      await p.setVolume(_volumen * (sube ? i : 8 - i) / 8);
      await Future<void>.delayed(const Duration(milliseconds: 45));
    }
  }
}
