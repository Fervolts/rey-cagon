// Sonido de los minijuegos: efectos cortos y un loop de música por juego.
// Los archivos salen de scripts/sonidos.py (efectos) y scripts/musica_cagar.py (músicas), síntesis propia, y viven en assets/sonidos/.
// Nunca lanza: en tests o sin audio no suena y ya. El silencio se guarda en el teléfono.
// Modo liviano (teléfonos con poca RAM): un solo reproductor SoundPool por efecto en vez de hasta 4 MediaPlayer, y sin música.
// Los efectos se sueltan al salir del juego (`liberar`).

import 'dart:async';
import 'dart:io' show Platform;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Efectos de los minijuegos: existen en `assets/sonidos/NOMBRE.wav`.
const efectosMinijuegos = <String>[
  'plop', 'chapuzon', 'descarga', 'pujo', 'pujo_largo', 'destapador', 'glug', 'burbuja', 'rollo', 'dorado',
  'combo', 'fusion1', 'fusion2', 'fusion3', 'fusion4', 'cucaracha', 'fallo', 'perdiste', 'gana', 'boton', 'alerta', 'viento',
];

/// Efectos largos de la app que van en .m4a para que pese menos (scripts/achicar.py). Los demás son .wav.
const efectosM4a = <String>{
  'app_cadena', 'app_compra_1', 'app_compra_2', 'app_compra_3', 'app_deshecho', 'app_doble', 'app_error', 'app_explosion_1', 'app_explosion_2',
  'app_explosion_3', 'app_guardado', 'app_hexa', 'app_secreto', 'app_tapada_1', 'app_tapada_2', 'app_triple',
};

/// El archivo de un efecto, dentro de `assets/`.
String archivoEfecto(String nombre) => 'sonidos/$nombre.${efectosM4a.contains(nombre) ? 'm4a' : 'wav'}';

/// Músicas en `assets/sonidos/NOMBRE.m4a` (loops sin corte; la de Fusión dura 96 s).
const musicasMinijuegos = <String>['musica_tuberia', 'musica_destapa', 'musica_fusion'];

class Sonido {
  Sonido._();

  /// Apagado a la fuerza. En `flutter test` arranca apagado para no tocar el plugin.
  static bool apagado = Platform.environment.containsKey('FLUTTER_TEST');

  /// Lo que eligió la persona con el botón de la bocina.
  static final silencio = ValueNotifier<bool>(false);
  static const _clave = 'minijuegos_silencio';

  /// Volúmenes de 0 a 1 de los ajustes. El general multiplica a los otros dos.
  static final general = ValueNotifier<double>(1);
  static final efectos = ValueNotifier<double>(.1);
  static final nivelMusica = ValueNotifier<double>(.6);
  static final niveles = Listenable.merge([silencio, general, efectos, nivelMusica]);

  /// Cuánto queda la música después de los ajustes (con el nivel de fábrica, igual que antes de que existieran).
  static double get gananciaMusica => general.value * nivelMusica.value / .6;

  /// Cuántos efectos se han pedido. Sirve para saber si un toque ya puso su propio sonido.
  static int tocados = 0;
  static bool _leido = false;

  /// Teléfono con poca memoria (lo prende el diagnóstico al arrancar).
  static bool liviano = false;

  static final _pools = <String, AudioPool>{};
  static final _cargando = <String, Future<AudioPool?>>{};
  static final _sueltos = <String, AudioPlayer>{};
  static final _cargandoSuelto = <String, Future<AudioPlayer?>>{};
  static AudioPlayer? _musica;
  static String? _musicaActual;
  static AppLifecycleListener? _ciclo;
  static Future<void>? _contexto;

  // Sin pedir el foco de audio: si no, cada efecto pausa la música del juego (y la de otras apps).
  static Future<void> mezclar() => _contexto ??= () async {
        try {
          await AudioPlayer.global.setAudioContext(AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build());
        } catch (_) {}
      }();

  static Future<void> leerPreferencia() async {
    if (_leido) return;
    _leido = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      silencio.value = prefs.getBool(_clave) ?? false;
      general.value = prefs.getDouble('volumen_general') ?? general.value;
      efectos.value = prefs.getDouble('volumen_efectos') ?? efectos.value;
      nivelMusica.value = prefs.getDouble('volumen_musica') ?? nivelMusica.value;
    } catch (_) {}
  }

  static Future<void> guardarNiveles() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('volumen_general', general.value);
      await prefs.setDouble('volumen_efectos', efectos.value);
      await prefs.setDouble('volumen_musica', nivelMusica.value);
    } catch (_) {}
  }

  static Future<void> alternarSilencio() async {
    silencio.value = !silencio.value;
    // Pausa en vez de parar: al quitar el silencio sigue el loop del juego que está abierto.
    try {
      if (silencio.value) {
        await _musica?.pause();
      } else if (_musicaActual != null && !apagado) {
        await _musica?.resume();
      }
    } catch (_) {}
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_clave, silencio.value);
    } catch (_) {}
  }

  static bool get mudo => apagado || silencio.value;

  static Future<AudioPool?> _pool(String nombre) {
    final ya = _pools[nombre];
    if (ya != null) return Future.value(ya);
    return _cargando[nombre] ??= () async {
      try {
        await mezclar();
        final p = await AudioPool.createFromAsset(path: archivoEfecto(nombre), maxPlayers: 4);
        _pools[nombre] = p;
        return p;
      } catch (_) {
        return null;
      } finally {
        _cargando.remove(nombre);
      }
    }();
  }

  // Liviano: un reproductor de baja latencia (SoundPool, el audio ya decodificado y compartido) por efecto.
  static Future<AudioPlayer?> _suelto(String nombre) {
    final ya = _sueltos[nombre];
    if (ya != null) return Future.value(ya);
    return _cargandoSuelto[nombre] ??= () async {
      try {
        await mezclar();
        final p = AudioPlayer();
        await p.setPlayerMode(PlayerMode.lowLatency);
        await p.setReleaseMode(ReleaseMode.stop);
        await p.setSource(AssetSource(archivoEfecto(nombre)));
        _sueltos[nombre] = p;
        return p;
      } catch (_) {
        return null;
      } finally {
        _cargandoSuelto.remove(nombre);
      }
    }();
  }

  /// Carga de antemano los efectos de un juego para que el primero no llegue tarde.
  static Future<void> precargar(Iterable<String> nombres, {bool corto = false}) async {
    if (apagado) return;
    await leerPreferencia();
    await Future.wait(liviano || corto ? nombres.map(_suelto) : nombres.map(_pool));
  }

  /// Toca un efecto. [volumen] de 0 a 1. [corto] usa SoundPool en cualquier teléfono: los efectos de la app son muchos
  /// y un MediaPlayer por cada uno no cabe.
  static void tocar(String nombre, {double volumen = 1, bool corto = false}) {
    if (mudo) return;
    tocados++;
    final v = (volumen * general.value * efectos.value).clamp(0.0, 1.0);
    if (v == 0) return;
    unawaited(() async {
      try {
        if (liviano || corto) {
          final p = await _suelto(nombre);
          if (p == null) return;
          // SoundPool no avisa cuando termina: se para y se vuelve a tocar desde el principio.
          await p.stop();
          await p.setVolume(v);
          await p.resume();
          return;
        }
        final p = await _pool(nombre);
        await p?.start(volume: v);
      } catch (_) {}
    }());
  }

  /// Suelta todos los efectos cargados (al salir de un juego o con poca memoria). Se vuelven a cargar al tocarlos.
  static Future<void> liberar() async {
    final pools = _pools.values.toList();
    final sueltos = _sueltos.values.toList();
    _pools.clear();
    _sueltos.clear();
    for (final p in pools) {
      try {
        await p.dispose();
      } catch (_) {}
    }
    for (final p in sueltos) {
      try {
        await p.dispose();
      } catch (_) {}
    }
  }

  /// Arranca el loop de un juego (si ya suena ese, no hace nada).
  static Future<void> musica(String nombre, {double volumen = 0.45}) async {
    if (mudo || liviano) return;
    if (_musicaActual == nombre && _musica?.state == PlayerState.playing) return;
    try {
      _ciclo ??= AppLifecycleListener(
        onHide: () => _musica?.pause(),
        onShow: () {
          if (_musicaActual != null && !mudo) _musica?.resume();
        },
      );
      await mezclar();
      final m = _musica ??= AudioPlayer();
      _musicaActual = nombre;
      await m.stop();
      await m.setReleaseMode(ReleaseMode.loop);
      await m.setVolume((volumen * gananciaMusica).clamp(0.0, 1.0));
      await m.play(AssetSource('sonidos/$nombre.m4a'));
    } catch (_) {}
  }

  static Future<void> pararMusica() async {
    _musicaActual = null;
    try {
      await _musica?.stop();
    } catch (_) {}
  }

  /// Al salir del juego: para la música, suelta su reproductor y los efectos.
  static Future<void> soltarTodo() async {
    _musicaActual = null;
    final m = _musica;
    _musica = null;
    try {
      await m?.dispose();
    } catch (_) {}
    await liberar();
  }
}
