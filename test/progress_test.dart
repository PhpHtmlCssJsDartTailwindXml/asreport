import 'package:flutter_test/flutter_test.dart';
import 'package:reportes_terreno/models.dart';

void main() {
  test('el porcentaje sale de la cantidad', () {
    final p = ProgressItem(name: 'Antenas', done: 5, total: 10, unit: 'antenas');
    expect(p.byQuantity, isTrue);
    expect(p.percent, 50);
    expect(p.quantityLabel, '5 / 10 antenas');

    p.setQuantity(1, 3);
    expect(p.percent, 33);
    p.setQuantity(3, 3);
    expect(p.percent, 100);
  });

  test('por porcentaje se olvida la cantidad', () {
    final p = ProgressItem(name: 'Visita', done: 2, total: 4)..setPercent(80);
    expect(p.byQuantity, isFalse);
    expect(p.percent, 80);
    expect(p.quantityLabel, isEmpty);
  });

  test('desde la base de datos', () {
    final q = ProgressItem.fromMap({
      'name': 'Coaxial',
      'percent': 0,
      'done': 120,
      'total': 400,
      'unit': 'm',
    });
    expect(q.percent, 30);
    final old = ProgressItem.fromMap({'name': 'BBU', 'percent': 40});
    expect(old.byQuantity, isFalse);
    expect(old.percent, 40);
  });

  test('copiar para otra jornada o sitio', () {
    final p = ProgressItem(name: 'Antenas', done: 5, total: 10, unit: 'antenas');
    final next = p.copy();
    expect((next.done, next.total, next.percent), (5, 10, 50));
    final other = p.copy(keepProgress: false);
    expect((other.done, other.total, other.unit, other.percent),
        (0, 10, 'antenas', 0));
    final manual = ProgressItem(name: 'Visita', percent: 100).copy(keepProgress: false);
    expect((manual.byQuantity, manual.percent), (false, 0));
  });

  test('el total es el promedio de las etapas', () {
    expect(ProgressItem.average([]), 0);
    expect(
      ProgressItem.average([
        ProgressItem(name: 'a', percent: 100),
        ProgressItem(name: 'b', done: 5, total: 10),
        ProgressItem(name: 'c', done: 0, total: 24),
      ]),
      50,
    );
  });
}
