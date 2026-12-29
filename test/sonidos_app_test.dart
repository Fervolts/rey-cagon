import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rey_cagon/imperio/minijuegos/sonido.dart';

/// `sonar` nunca lanza: un nombre mal escrito quedaría mudo sin que nadie lo note.
void main() {
  test('cada sonido que pide la app existe en assets', () {
    final pedido = RegExp(r'\bsonar\(((?:[^()]|\([^()]*\))*)\)');
    final faltan = <String>{};
    var vistos = 0;
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart') && !f.path.endsWith('sonidos_app.dart') && !f.path.contains('minijuegos'))) {
      for (final m in pedido.allMatches(f.readAsStringSync())) {
        final llamada = m[1]!.replaceAll(r'explosion_$n', 'explosion_1');
        final n = int.parse(RegExp(r'variantes: (\d+)').firstMatch(llamada)?[1] ?? '1');
        for (final nombre in RegExp("'([a-z_0-9]+)'").allMatches(llamada).map((x) => x[1]!)) {
          vistos++;
          for (var i = 1; i <= n; i++) {
            final a = 'assets/${archivoEfecto('app_$nombre${n > 1 ? '_$i' : ''}')}';
            if (!File(a).existsSync()) faltan.add(a);
          }
        }
      }
    }
    for (final m in ['base', 'imperio', 'secreto']) {
      expect(File('assets/sonidos/app_musica_$m.m4a').existsSync(), isTrue, reason: m);
    }
    expect(vistos, greaterThan(20));
    expect(faltan, isEmpty);
  });
}
