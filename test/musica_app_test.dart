import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rey_cagon/imperio/minijuegos/sonido.dart';
import 'package:rey_cagon/musica_app.dart';

void main() {
  testWidgets('cada zona pide su canción, y con otra app sonando no se mete', (tester) async {
    Sonido.apagado = false;
    addTearDown(() => Sonido.apagado = true);
    final pedidas = <String>[];
    var ocupado = true;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('rey_cagon/equipo'), (c) async {
      if (c.method == 'suena') return ocupado;
      final a = c.arguments as Map;
      pedidas.add('${a['cancion']} ${a['fuerza']}');
      return null;
    });
    Future<void> ver(void Function() que, List<String> espera) async {
      pedidas.clear();
      que();
      await tester.pump();
      await tester.pump();
      expect(pedidas, espera);
    }

    await ver(() => MusicaApp.poner('trono'), []);
    ocupado = false;
    await ver(() => MusicaApp.poner('trono'), ['base 1.0']);
    await ver(() => MusicaApp.poner('base'), []);
    await ver(() => MusicaApp.poner('imperio'), ['imperio 1.0']);
    await ver(() => MusicaApp.poner('bano'), ['base 0.4']);
    await ver(() => MusicaApp.poner('trono'), ['base 1.0']);
    await ver(() => MusicaApp.secreto(true), ['secreto 1.0']);
    await ver(MusicaApp.tapar, ['null 0.0']);
    await ver(MusicaApp.destapar, ['secreto 1.0']);
    await ver(() => MusicaApp.secreto(false), ['base 1.0']);
    await ver(() => MusicaApp.poner(null), ['null 0.0']);
  });
}
