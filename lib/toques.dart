// El clic de todo lo que se toca o se arrastra, desde un solo sitio: mira debajo del dedo si hay algo que responda
// (botones, filas, GestureDetector) sin tener que acordarse en cada pantalla. Los scrolls no cuentan.

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'imperio/minijuegos/sonido.dart';
import 'sonidos_app.dart';

enum Toque { boton, agarra, suelta }

void _sonarToque(Toque t) => sonar(t == Toque.suelta ? 'cancelar' : 'guardar');

class Toques {
  Toques([this.alTocar = _sonarToque]);

  final void Function(Toque) alTocar;
  final _dedos = <int, _Dedo>{};

  void iniciar() => GestureBinding.instance.pointerRouter.addGlobalRoute(_evento);
  void soltar() => GestureBinding.instance.pointerRouter.removeGlobalRoute(_evento);

  void _evento(PointerEvent e) {
    if (e is PointerDownEvent) {
      _dedos[e.pointer] = _Dedo.debajo(e);
    } else if (e is PointerMoveEvent) {
      final d = _dedos[e.pointer];
      if (d == null || d.movido) return;
      final v = e.position - d.inicio;
      if (v.distance <= kTouchSlop) return;
      d.movido = true;
      if (v.dx.abs() > v.dy.abs() ? d.horizontal : d.vertical) {
        d.arrastra = true;
        alTocar(Toque.agarra);
      }
    } else if (e is PointerUpEvent || e is PointerCancelEvent) {
      final d = _dedos.remove(e.pointer);
      if (d == null) return;
      if (d.arrastra) return alTocar(Toque.suelta);
      if (e is! PointerUpEvent || d.movido || !d.toca) return;
      if (d.mantiene && e.timeStamp - d.cuando >= kLongPressTimeout) return;
      final antes = Sonido.tocados;
      // El toque se resuelve después de esto: si puso su propio sonido (comprar, cancelar...), el clic sobra.
      Timer(const Duration(milliseconds: 30), () {
        if (Sonido.tocados == antes) alTocar(Toque.boton);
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
    var scroll = false; // del dedo hacia afuera: después de la vista que se desliza viene el gesto de su scroll
    for (final x in golpe.path) {
      switch (x.target) {
        case RenderAbstractViewport() || RenderEditable():
          scroll = true;
        case RenderSemanticsGestureHandler g when scroll && g.onTap == null && (g.onHorizontalDragUpdate ?? g.onVerticalDragUpdate) != null:
          scroll = false;
        case RenderSemanticsGestureHandler g:
          toca |= g.onTap != null;
          mantiene |= g.onLongPress != null;
          horizontal |= g.onHorizontalDragUpdate != null;
          vertical |= g.onVerticalDragUpdate != null;
        case RenderSemanticsAnnotations s:
          toca |= s.properties.onTap != null;
          mantiene |= s.properties.onLongPress != null;
      }
    }
  }

  final Offset inicio;
  final Duration cuando;
  bool toca = false, mantiene = false, horizontal = false, vertical = false, movido = false, arrastra = false;
}
