import 'package:intl/intl.dart';

import 'models.dart';

/// Correo de envío de reportes al cliente, con el mismo formato que usa hoy
/// el equipo en Outlook:
///
///   Asunto: Sitio FG444 Estación Los Héroes L2 OO.EE Jornadas 15-10-2026 // 17-10-2026
///   Buenas tardes Emerson,
///   Adjunto reportes de avances del sitio según describe el asunto.
///   Quedo atenta a sus comentarios.
///   Saludos.
///   Grace Álvarez.
class ClientEmail {
  ClientEmail({
    required this.site,
    required this.reports,
    required this.senderName,
    required this.signoff,
    DateTime? now,
  }) : now = now ?? DateTime.now();

  final Site site;
  final List<Report> reports;
  final String senderName;
  final String signoff; // 'atenta' | 'atento'
  final DateTime now;

  static final _date = DateFormat('dd-MM-yyyy');

  /// Jornadas en orden cronológico (así van en el asunto y los adjuntos).
  List<Report> get ordered =>
      [...reports]..sort((a, b) => a.startAt.compareTo(b.startAt));

  String get subject {
    final specialties = {for (final r in ordered) r.specialty}.join(' ');
    final dates = ordered.map((r) => _date.format(r.startAt)).toList();
    final label = dates.length == 1 ? 'Jornada' : 'Jornadas';
    return 'Sitio ${site.code} ${site.name} $specialties $label ${dates.join(' // ')}'
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  String get greeting {
    final h = now.hour;
    final saludo = h < 12
        ? 'Buenos días'
        : h < 20
        ? 'Buenas tardes'
        : 'Buenas noches';
    final name = site.clientGreeting.trim();
    return name.isEmpty ? '$saludo,' : '$saludo $name,';
  }

  String get body {
    final one = reports.length == 1;
    final firma = senderName.trim();
    return [
      greeting,
      '',
      one
          ? 'Adjunto reporte de avances del sitio según describe el asunto.'
          : 'Adjunto reportes de avances del sitio según describe el asunto.',
      '',
      'Quedo $signoff a sus comentarios.',
      'Saludos.',
      '',
      if (firma.isNotEmpty) firma.endsWith('.') ? firma : '$firma.',
    ].join('\n');
  }
}

/// Separa una lista escrita a mano ("a@x.cl; b@y.cl, c@z.cl") en correos.
List<String> parseEmails(String text) => text
    .split(RegExp(r'[\s,;]+'))
    .map((e) => e.trim().toLowerCase())
    .where((e) => e.isNotEmpty)
    .toSet()
    .toList();

final _emailRe = RegExp(r"^[A-Za-z0-9._%+'-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$");

/// null si todos los correos son válidos; si no, el primero que no lo es.
String? firstInvalidEmail(List<String> emails) {
  for (final e in emails) {
    if (!_emailRe.hasMatch(e) || e.length > 254) return e;
  }
  return null;
}
