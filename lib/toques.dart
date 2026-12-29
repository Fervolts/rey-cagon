// El clic de todo botón, desde un solo sitio: mira debajo del dedo si hay algo que responda (botones, filas,
// GestureDetector) sin tener que acordarse en cada pantalla. Deslizar y arrastrar no suenan.

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'imperio/minijuegos/sonido.dart';
import 'sonidos_app.dart';

void _sonarToque() => sonar('toque', variantes: 4);

class Toques {
  Toques([this.alTocar = _sonarToque]);

  final void Function() alTocar;
  final _dedos = <int, _Dedo>{};

  void iniciar() => GestureBinding.instance.pointerRouter.addGlobalRoute(_evento);
  void soltar() => GestureBinding.instance.pointerRouter.removeGlobalRoute(_evento);

  void _evento(PointerEvent e) {
    if (e is PointerDownEvent) {
      _dedos[e.pointer] = _Dedo.debajo(e);
    } else if (e is PointerMoveEvent) {
      final d = _dedos[e.pointer];
      if (d != null && (e.position - d.inicio).distance > kTouchSlop) _dedos.remove(e.pointer);
    } else if (e is PointerUpEvent || e is PointerCancelEvent) {
      final d = _dedos.remove(e.pointer);
      if (d == null || e is! PointerUpEvent || !d.toca) return;
      if (d.mantiene && e.timeStamp - d.cuando >= kLongPressTimeout) return;
      final antes = Sonido.tocados;
      // El toque se resuelve después de esto: si puso su propio sonido (comprar, cancelar...), el clic sobra.
      Timer(const Duration(milliseconds: 30), () {
        if (Sonido.tocados == antes) alTocar();
      });
    }
  }
}

class _Dedo {
  _Dedo.debajo(PointerDownEvent e)
      : inicio = e.position,
        cuando = e.timeStamp {
    final golpe = HitTestResult();
    WidgetsBinding.instance.hitTestInView(golpe, e.position, e.viewId);
    for (final x in golpe.path) {
      switch (x.target) {
        case RenderSemanticsGestureHandler g:
          toca |= g.onTap != null;
          mantiene |= g.onLongPress != null;
        case RenderSemanticsAnnotations s:
          toca |= s.properties.onTap != null;
          mantiene |= s.properties.onLongPress != null;
      }
    }
  }

  final Offset inicio;
  final Duration cuando;
  bool toca = false, mantiene = false;
}
