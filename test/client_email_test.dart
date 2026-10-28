import 'package:flutter_test/flutter_test.dart';
import 'package:reportes_terreno/client_email.dart';
import 'package:reportes_terreno/models.dart';
import 'package:reportes_terreno/pdf/report_pdf.dart';

final _site = Site(
  id: 's',
  code: 'FG444',
  name: 'Estación Los Héroes L2',
  address: '',
  city: 'Santiago',
  client: 'Entel',
  clientTo: const ['mkc_eperez@externos.entel.cl'],
  clientGreeting: 'Emerson',
);

Report _r(int jornada, DateTime start) => Report(
  id: '$jornada',
  site: _site,
  jornada: jornada,
  version: '1.0',
  specialty: 'OO.EE',
  startAt: start,
  endAt: start.add(const Duration(hours: 8)),
  description: '',
  observations: '',
  progress: null,
  status: 'aprobado',
  docPath: null,
  updatedAt: start,
);

void main() {
  final reports = [
    _r(5, DateTime(2026, 10, 20, 9)),
    _r(3, DateTime(2026, 10, 15, 9)),
    _r(4, DateTime(2026, 10, 17, 9)),
  ];

  test('asunto igual al que usan hoy, fechas en orden', () {
    final mail = ClientEmail(
      site: _site,
      reports: reports,
      senderName: 'Grace Álvarez',
      signoff: 'atenta',
    );
    expect(
      mail.subject,
      'Sitio FG444 Estación Los Héroes L2 OO.EE Jornadas 15-10-2026 // 17-10-2026 // 20-10-2026',
    );
  });

  test('una sola jornada: singular', () {
    final mail = ClientEmail(
      site: _site,
      reports: [reports.first],
      senderName: 'X',
      signoff: 'atento',
    );
    expect(
      mail.subject,
      'Sitio FG444 Estación Los Héroes L2 OO.EE Jornada 20-10-2026',
    );
    expect(mail.body, contains('Adjunto reporte de avances'));
  });

  test('saludo según la hora y firma del usuario', () {
    String saludo(int h) => ClientEmail(
      site: _site,
      reports: reports,
      senderName: 'Grace Álvarez',
      signoff: 'atenta',
      now: DateTime(2026, 10, 22, h),
    ).greeting;
    expect(saludo(9), 'Buenos días Emerson,');
    expect(saludo(16), 'Buenas tardes Emerson,');
    expect(saludo(21), 'Buenas noches Emerson,');
    final body = ClientEmail(
      site: _site,
      reports: reports,
      senderName: 'Grace Álvarez',
      signoff: 'atenta',
      now: DateTime(2026, 10, 22, 16),
    ).body;
    expect(
      body,
      'Buenas tardes Emerson,\n\n'
      'Adjunto reportes de avances del sitio según describe el asunto.\n\n'
      'Quedo atenta a sus comentarios.\nSaludos.\n\nGrace Álvarez.',
    );
  });

  test('nombre del PDF: Reporte de Avances + sitio + especialidad + fecha', () {
    expect(
      reportFileNamePdf(reports[1]),
      'Reporte de Avances FG444 Estación Los Héroes L2 OO.EE 15-10-2026.pdf',
    );
  });

  test('lista de correos escrita a mano', () {
    expect(parseEmails('A@x.cl; b@y.cl,  c@z.cl\nA@x.cl'), [
      'a@x.cl',
      'b@y.cl',
      'c@z.cl',
    ]);
    expect(firstInvalidEmail(['a@x.cl', 'malo@', 'c@z.cl']), 'malo@');
    expect(firstInvalidEmail(['a@x.cl']), isNull);
  });
}
