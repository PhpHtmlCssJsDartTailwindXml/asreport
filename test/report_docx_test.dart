import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reportes_terreno/models.dart';
import 'package:reportes_terreno/pdf/report_pdf.dart';
import 'package:reportes_terreno/screens/employees_screen.dart';
import 'package:reportes_terreno/word/report_docx.dart';

// Genera un Word de muestra con fotos locales. Uso:
//   flutter test test/report_docx_test.dart --dart-define=FOTOS=<carpeta> --dart-define=OUT=<archivo.docx>
void main() {
  test('RUT: valida y formatea', () {
    expect(isValidRut('16.473.970-8'), isTrue);
    expect(isValidRut('16.473.970-9'), isFalse);
    expect(formatRut('164739708'), '16.473.970-8');
    expect(formatRut('8775707-2'), '8.775.707-2');
  });

  test('nombre de archivo igual al que usaban a mano', () {
    expect(
      reportFileName(_report()),
      'ZU092 Hospital de Talca_Jornada5_18-05-2025.docx',
    );
  });

  test('genera Word con la estructura del original', () async {
    const dir = String.fromEnvironment('FOTOS');
    const out = String.fromEnvironment('OUT');
    final files = dir.isEmpty
        ? <String>[]
        : (Directory(
            dir,
          ).listSync().whereType<File>().map((f) => f.path).toList()..sort());
    final jpgs = files
        .where((f) => f.endsWith('.jpeg') || f.endsWith('.jpg'))
        .toList();
    final pngs = files.where((f) => f.endsWith('.png')).toList();

    var n = 0;
    ReportPhoto photo(PhotoSection s, String path, String caption) =>
        ReportPhoto(
          id: '${n++}',
          reportId: 'r',
          section: s,
          caption: caption,
          sortOrder: n,
          storagePath: path,
        );
    final avance = [
      'Antena n° 2',
      'Antena n° 2 conectores, sellado, rotulado',
      'Antena n°3',
      'Antena n° 3 conectores, sellado & rotulado <ok>',
      'Antena n°11',
    ];
    final photos = <ReportPhoto>[
      for (final (i, c) in avance.indexed)
        if (i < jpgs.length) photo(PhotoSection.avance, jpgs[i], c),
      for (final p in pngs.take(2)) photo(PhotoSection.diagrama, p, ''),
      for (final (i, c) in ['Charla Diaria', 'AST', 'Check list EPP'].indexed)
        if (5 + i < jpgs.length)
          photo(PhotoSection.documentacion, jpgs[5 + i], c),
      for (final (i, c) in ['Supervisor', 'Técnicos'].indexed)
        if (8 + i < jpgs.length) photo(PhotoSection.personal, jpgs[8 + i], c),
    ];
    // Un par de fotos sin descripción: no debe quedar fila de pies vacía.
    if (jpgs.length > 11) {
      photos.add(photo(PhotoSection.avance, jpgs[10], ''));
      photos.add(photo(PhotoSection.avance, jpgs[11], ''));
    }
    final images = {
      for (final p in photos)
        p.storagePath: File(p.storagePath).readAsBytesSync(),
    };

    final bytes = buildReportDocx(
      template: File('assets/plantilla_reporte.docx').readAsBytesSync(),
      report: _report(),
      staff: [
        Employee(
          id: '1',
          fullName: 'Rodrigo Galindo López',
          rut: '16.473.970-8',
          position: 'Supervisor RF',
        ),
        Employee(
          id: '2',
          fullName: 'Javier Saavedra Herrera',
          rut: '19.843.607-0',
          position: 'Técnico RF',
        ),
      ],
      photos: photos,
      images: images,
      progress: [
        for (final (i, s) in defaultProgressStages.indexed)
          ProgressItem(name: s, percent: (i * 13) % 101),
      ],
      cover: jpgs.isNotEmpty ? File(jpgs.last).readAsBytesSync() : null,
    );

    final zip = ZipDecoder().decodeBytes(bytes);
    final doc = String.fromCharCodes(
      zip.findFile('word/document.xml')!.content,
    );
    final header = String.fromCharCodes(
      zip.findFile('word/header1.xml')!.content,
    );
    expect(doc, isNot(contains('{{')));
    expect(header, isNot(contains('{{')));
    expect(doc, contains('NOMINA DE PERSONAL'));
    // La especialidad va solo en la portada, nunca en el encabezado.
    expect(doc, contains('ZU092 Hospital de Talca RF'));
    expect(header, isNot(contains(' RF<')));
    // Ni en la nómina: un cargo antiguo con especialidad sale limpio.
    expect(doc, isNot(contains('Técnico RF')));
    expect(doc, isNot(contains('Supervisor RF')));
    expect(doc, contains('Porcentaje TOTAL'));
    expect(doc, contains('Antena 3 &amp; 4 &lt;ok&gt;'));
    expect(
      zip.files.where((f) => f.name.startsWith('word/media/imagen')).length,
      photos.length + (jpgs.isNotEmpty ? 1 : 0),
    );
    if (out.isNotEmpty) File(out).writeAsBytesSync(bytes);

    // El PDF del reporte aprobado sale con los mismos datos.
    final pdf = await buildReportPdf(
      template: File('assets/plantilla_reporte.docx').readAsBytesSync(),
      report: _report(),
      staff: [
        Employee(
          id: '1',
          fullName: 'Rodrigo Galindo López',
          rut: '16.473.970-8',
          position: 'Supervisor RF',
        ),
        Employee(
          id: '2',
          fullName: 'Javier Saavedra Herrera',
          rut: '19.843.607-0',
          position: 'Técnico',
        ),
      ],
      photos: photos,
      images: images,
      progress: [
        for (final (i, s) in defaultProgressStages.indexed)
          ProgressItem(name: s, percent: (i * 13) % 101),
      ],
      cover: jpgs.isNotEmpty ? File(jpgs.last).readAsBytesSync() : null,
    );
    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    if (out.isNotEmpty) {
      File(out.replaceAll('.docx', '.pdf')).writeAsBytesSync(pdf);
    }
  });
}

Report _report() => Report(
  id: 'r',
  site: Site(
    id: 's',
    code: 'ZU092',
    name: 'Hospital de Talca',
    address: 'Calle 1 Norte 1990, Talca',
    city: 'Talca',
    client: 'Entel',
  ),
  jornada: 5,
  version: '1.0',
  startAt: DateTime(2025, 5, 18, 15, 25),
  endAt: DateTime(2025, 5, 19, 0, 30),
  description:
      'En sitio se realiza lo siguiente:\n'
      'Tendido de cable desde sp17,18,19,20 hasta antena 11 55 metros cada línea\n'
      'Conexión, sellado y rotulado de antena 11 Piso 6\n'
      'Tendido de fibra hacia sector 5 210 metros\n'
      'Antena 3 & 4 <ok>',
  observations:
      'Cables para Antena 10 de 2 mts aumentan a 16 mts.\n'
      'La Antena n°18 se cambia de posición, se deja aprox 8 metros más atrás.',
  progress: 40,
  status: 'borrador',
  docPath: null,
  updatedAt: DateTime(2025, 5, 19),
);
