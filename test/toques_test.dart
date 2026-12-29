import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rey_cagon/ajustes_sonido.dart';
import 'package:rey_cagon/imperio/minijuegos/sonido.dart';
import 'package:rey_cagon/toques.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('suenan botones y arrastres; ni scroll, ni apagados, ni lo que ya puso su sonido', (t) async {
    final oidos = <Toque>[];
    final toques = Toques(oidos.add)..iniciar();
    addTearDown(toques.soltar);
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListView(children: [
          FilledButton(onPressed: () {}, child: const Text('boton')),
          const FilledButton(onPressed: null, child: Text('apagado')),
          GestureDetector(onTap: () {}, child: const Text('gesto')),
          FilledButton(onPressed: () => Sonido.tocados++, child: const Text('propio')),
          GestureDetector(onHorizontalDragUpdate: (_) {}, child: const SizedBox(height: 60, child: Text('cajon'))),
          const SizedBox(height: 2000, child: Text('fondo')),
        ]),
      ),
    ));
    Future<List<Toque>> tras(Future<void> Function() f) async {
      oidos.clear();
      await f();
      await t.pump(const Duration(milliseconds: 50));
      return List.of(oidos);
    }

    expect(await tras(() => t.tap(find.text('boton'))), [Toque.boton]);
    expect(await tras(() => t.tap(find.text('gesto'))), [Toque.boton]);
    expect(await tras(() => t.tap(find.text('apagado'), warnIfMissed: false)), isEmpty);
    expect(await tras(() => t.tap(find.text('propio'))), isEmpty);
    expect(await tras(() => t.tap(find.text('fondo'))), isEmpty);
    expect(await tras(() => t.drag(find.text('cajon'), const Offset(80, 0))), [Toque.agarra, Toque.suelta]);
    expect(await tras(() => t.drag(find.text('boton'), const Offset(0, -60))), isEmpty);
  });

  testWidgets('los tres volúmenes se mueven, se guardan y se apagan al silenciar', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(MaterialApp(
        home: Builder(builder: (c) => TextButton(onPressed: () => elegirSonido(c), child: const Text('abrir')))));
    await t.tap(find.text('abrir'));
    await t.pumpAndSettle();
    for (final (clave, v) in [('general', Sonido.general), ('efectos', Sonido.efectos), ('musica', Sonido.nivelMusica)]) {
      await t.drag(find.byKey(Key('volumen_$clave')), const Offset(-600, 0));
      await t.pumpAndSettle();
      expect(v.value, 0, reason: clave);
      expect((await SharedPreferences.getInstance()).getDouble('volumen_$clave'), 0);
    }
    await t.tap(find.byKey(const Key('ajuste_sonido')));
    await t.pumpAndSettle();
    expect(t.widget<Slider>(find.byKey(const Key('volumen_musica'))).onChanged, isNull);
    expect(t.takeException(), isNull);
  });
}
