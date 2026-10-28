import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reportes_terreno/files.dart';

Uint8List _zip(Map<String, String> files) {
  final a = Archive();
  files.forEach((name, text) => a.add(ArchiveFile.string(name, text)));
  return ZipEncoder().encodeBytes(a);
}

void main() {
  test('acepta un Word real (la plantilla)', () {
    final bytes = File('assets/plantilla_reporte.docx').readAsBytesSync();
    expect(FileCheck.docx(bytes), isNull);
  });

  test('rechaza un archivo que no es Word aunque se llame .docx', () {
    expect(FileCheck.docx(Uint8List.fromList('hola'.codeUnits)), isNotNull);
    expect(FileCheck.docx(_zip({'otra/cosa.xml': '<x/>'})), isNotNull);
  });

  test('rechaza un Word con macros', () {
    final bytes = _zip({
      'word/document.xml': '<w:document/>',
      'word/vbaProject.bin': 'macro',
    });
    expect(FileCheck.docx(bytes), contains('macros'));
  });

  test('PDF: valida la cabecera y el tamaño', () {
    expect(FileCheck.pdf(Uint8List.fromList('%PDF-1.7 ...'.codeUnits)), isNull);
    expect(FileCheck.pdf(Uint8List.fromList('<html>'.codeUnits)), isNotNull);
    expect(FileCheck.pdf(Uint8List(FileCheck.maxPdfBytes + 1)), isNotNull);
  });
}
