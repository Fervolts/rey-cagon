import 'package:flutter/material.dart';

import 'idioma.dart';
import 'imperio/minijuegos/sonido.dart';
import 'sonidos_app.dart';
import 'tema.dart';

String _pct(double v) => '${(v * 100).round()}';

/// "General 100 · Efectos 80 · Música 60", o que está silenciado.
String resumenSonido() => Sonido.silencio.value
    ? tr('Silenciado', 'Muted')
    : tr('General ${_pct(Sonido.general.value)} · Efectos ${_pct(Sonido.efectos.value)} · Música ${_pct(Sonido.nivelMusica.value)}',
        'Master ${_pct(Sonido.general.value)} · Effects ${_pct(Sonido.efectos.value)} · Music ${_pct(Sonido.nivelMusica.value)}');

Future<void> elegirSonido(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: ListenableBuilder(
          listenable: Sonido.niveles,
          builder: (context, _) {
            final mudo = Sonido.silencio.value;
            Widget nivel(String clave, String nombre, IconData icono, ValueNotifier<double> v) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(children: [
                    Icon(icono, size: 22),
                    const SizedBox(width: 12),
                    SizedBox(width: 72, child: Text(nombre)),
                    Expanded(
                      child: Slider(
                        key: Key('volumen_$clave'),
                        value: v.value,
                        divisions: 20,
                        semanticFormatterCallback: (x) => '${_pct(x)} %',
                        onChanged: mudo ? null : (x) => v.value = x,
                        // El de música se oye solo; los otros dan una muestra al soltar.
                        onChangeEnd: (_) {
                          Sonido.guardarNiveles();
                          if (v != Sonido.nivelMusica) sonar('compra', variantes: 3);
                        },
                      ),
                    ),
                    SizedBox(width: 36, child: Text(_pct(v.value), textAlign: TextAlign.end, style: numeros(context, tamano: 14, weight: FontWeight.w800))),
                  ]),
                );
            return SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                SwitchListTile(
                  key: const Key('ajuste_sonido'),
                  secondary: Icon(mudo ? Icons.volume_off_outlined : Icons.volume_up_outlined),
                  title: Text(tr('Sonido', 'Sound')),
                  value: !mudo,
                  onChanged: (_) => Sonido.alternarSilencio(),
                ),
                nivel('general', tr('General', 'Master'), Icons.tune, Sonido.general),
                nivel('efectos', tr('Efectos', 'Effects'), Icons.graphic_eq, Sonido.efectos),
                nivel('musica', tr('Música', 'Music'), Icons.music_note_outlined, Sonido.nivelMusica),
                const SizedBox(height: 16),
              ]),
            );
          },
        ),
      ),
    );
