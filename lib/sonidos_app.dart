// Efectos grabados de la app (fuera de los minijuegos): assets/sonidos/app_* (.wav, los largos .m4a), hechos con scripts/sonidos_app.py y scripts/achicar.py.
// Respetan la misma bocina de los minijuegos (`Sonido.silencio`).

import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';

import 'imperio/minijuegos/sonido.dart';

final _azar = Random();
final _ultima = <String, int>{};

/// Toca `app_NOMBRE`. Con [variantes] > 1 elige una de `app_NOMBRE_1..n`, nunca la misma dos veces seguidas.
/// [tras] espera a que la animación llegue al golpe.
void sonar(String nombre, {int variantes = 1, double volumen = 1, Duration? tras}) {
  if (Sonido.mudo) return;
  if (tras != null) {
    Timer(tras, () => sonar(nombre, variantes: variantes, volumen: volumen));
    return;
  }
  // Con la app en segundo plano el Imperio puede seguir un momento: que no suene desde el bolsillo.
  if ((WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) != AppLifecycleState.resumed) return;
  var archivo = 'app_$nombre';
  if (variantes > 1) {
    final antes = _ultima[nombre];
    final n = antes == null ? 1 + _azar.nextInt(variantes) : (antes + _azar.nextInt(variantes - 1)) % variantes + 1;
    _ultima[nombre] = n;
    archivo = '${archivo}_$n';
  }
  Sonido.tocar(archivo, volumen: volumen, corto: true);
}

/// Los que suenan en cada toque del Imperio, para que el primero no llegue tarde.
void precargarImperio() => unawaited(Sonido.precargar([
      for (var i = 1; i <= 7; i++) 'app_pujo_$i',
      for (var i = 1; i <= 4; i++) 'app_mojon_$i',
    ], corto: true));
