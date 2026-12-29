import 'package:flutter_test/flutter_test.dart';
import 'package:rey_cagon/musica_app.dart';

void main() {
  test('al cambiar de canción se entra en el compás equivalente y a tiempo', () {
    const rejilla = {'base': (109.98, 80), 'imperio': (116.66, 66), 'secreto': (118.67, 77)};
    for (final MapEntry(key: a, value: (bpmA, nA)) in rejilla.entries) {
      for (final MapEntry(key: b, value: (bpmB, nB)) in rejilla.entries) {
        if (a == b) continue;
        for (var c = 0.25; c < nA + 3; c += .5) {
          final compas = empalme(a, b, c * 240000 / bpmA) * bpmB / 240000;
          expect(compas, inInclusiveRange(0, nB), reason: '$a>$b en $c');
          expect(compas % 1, closeTo(c % 1, 1e-6), reason: '$a>$b en $c');
        }
      }
    }
    expect(empalme('base', 'imperio', 0) * 116.66 / 240000, closeTo(48, 1e-6));
  });
}
