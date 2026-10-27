import 'package:flutter_test/flutter_test.dart';
import 'package:reportes_terreno/models.dart';
import 'package:reportes_terreno/screens/employees_screen.dart';
import 'package:reportes_terreno/screens/widgets.dart';

void main() {
  test('ignora tildes y mayúsculas', () {
    expect(matchesQuery('tecnico', ['Técnico']), isTrue);
    expect(matchesQuery('CONCEPCIÓN', ['Teletón Concepción']), isTrue);
  });

  test('todas las palabras, en cualquier campo y orden', () {
    final fields = ['ZU092 Hospital de Talca', 'Entel', 'jornada 5'];
    expect(matchesQuery('talca jornada 5', fields), isTrue);
    expect(matchesQuery('entel zu092', fields), isTrue);
    expect(matchesQuery('talca claro', fields), isFalse);
  });

  test('búsqueda vacía muestra todo', () {
    expect(matchesQuery('   ', ['lo que sea']), isTrue);
  });

  test('RUT con o sin puntos y guion', () {
    final e = Employee(
      id: '1',
      fullName: 'Cristian Galindo',
      rut: '15.417.607-1',
      position: 'Supervisor',
    );
    expect(matchesQuery('154176071', employeeSearchFields(e)), isTrue);
    expect(matchesQuery('15.417', employeeSearchFields(e)), isTrue);
    expect(matchesQuery('galindo super', employeeSearchFields(e)), isTrue);
  });
}
