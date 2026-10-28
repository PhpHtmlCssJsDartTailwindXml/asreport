import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../repo.dart';

/// Historial del reporte: quién hizo qué y cuándo. Lo registra el servidor.
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key, required this.report});
  final Report report;

  Future<(List<ReportEvent>, Map<String, String>)> _load() async {
    final results = await Future.wait([
      Repo.instance.events(report.id),
      Repo.instance.profiles(),
    ]);
    final users = results[1] as List<UserProfile>;
    return (
      results[0] as List<ReportEvent>,
      {for (final u in users) u.id: u.displayName},
    );
  }

  static IconData _icon(String action) => switch (action) {
    'creado' => Icons.add_circle_outline,
    'editado' => Icons.edit,
    'enviado_revision' => Icons.rate_review,
    'devuelto' => Icons.undo,
    'aprobado' => Icons.verified,
    'enviado' => Icons.send,
    'vuelto_borrador' => Icons.lock_open,
    'word_corregido' => Icons.upload_file,
    _ => Icons.circle_outlined,
  };

  static Color? _color(String action) => switch (action) {
    'aprobado' || 'enviado' => Colors.green,
    'devuelto' || 'vuelto_borrador' => Colors.orange,
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat("dd-MM-yyyy 'a las' HH:mm");
    return Scaffold(
      appBar: AppBar(title: Text('Historial · Jornada ${report.jornada}')),
      body: FutureBuilder(
        future: _load(),
        builder: (context, snap) {
          if (!snap.hasData) {
            return snap.hasError
                ? Center(child: Text('Error: ${snap.error}'))
                : const Center(child: CircularProgressIndicator());
          }
          final (events, names) = snap.data!;
          if (events.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Sin movimientos registrados.\nEl historial comienza a '
                  'registrarse desde esta versión de la app.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return ListView.separated(
            itemCount: events.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final e = events[i];
              final who = e.userId == null
                  ? 'Sistema'
                  : (names[e.userId] ?? 'Usuario eliminado');
              return ListTile(
                leading: Icon(_icon(e.action), color: _color(e.action)),
                title: Text(e.label),
                subtitle: Text(
                  [
                    '$who · ${fmt.format(e.at)}',
                    if (e.note != null && e.note!.isNotEmpty) '“${e.note}”',
                  ].join('\n'),
                ),
                isThreeLine: e.note != null && e.note!.isNotEmpty,
              );
            },
          );
        },
      ),
    );
  }
}
