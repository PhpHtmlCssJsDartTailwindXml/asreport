import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../repo.dart';
import '../theme.dart';
import 'widgets.dart';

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
    'editado' => Icons.edit_outlined,
    'enviado_revision' => Icons.rate_review_outlined,
    'devuelto' => Icons.undo,
    'aprobado' => Icons.verified_outlined,
    'enviado' => Icons.send_outlined,
    'vuelto_borrador' => Icons.lock_open,
    'word_corregido' => Icons.upload_file,
    _ => Icons.circle_outlined,
  };

  static Color _color(String action) => switch (action) {
    'aprobado' || 'enviado' => AppColors.success,
    'devuelto' || 'vuelto_borrador' => AppColors.warning,
    _ => AppColors.primary,
  };

  @override
  Widget build(BuildContext context) {
    final day = DateFormat("dd-MM-yyyy");
    final time = DateFormat('HH:mm');
    return Scaffold(
      appBar: AppBar(title: Text('Historial · Jornada ${report.jornada}')),
      body: FutureBuilder(
        future: _load(),
        builder: (context, snap) {
          if (snap.hasError) return ErrorState(error: snap.error);
          if (!snap.hasData) return const LoadingView();
          final (events, names) = snap.data!;
          if (events.isEmpty) {
            return const EmptyState(
              icon: Icons.history,
              title: 'Sin movimientos registrados',
              message:
                  'El historial comienza a registrarse desde esta versión '
                  'de la app.',
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
            itemCount: events.length,
            itemBuilder: (context, i) {
              final e = events[i];
              final who = e.userId == null
                  ? 'Sistema'
                  : (names[e.userId] ?? 'Usuario eliminado');
              final color = _color(e.action);
              final last = i == events.length - 1;
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Línea de tiempo: punto con ícono y conector.
                    SizedBox(
                      width: 40,
                      child: Column(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: .12),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              _icon(e.action),
                              size: 18,
                              color: color,
                            ),
                          ),
                          if (!last)
                            Expanded(
                              child: Container(
                                width: 2,
                                color: AppColors.border,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(bottom: last ? 0 : 14),
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        e.label,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      time.format(e.at),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '$who · ${day.format(e.at)}',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                                if (e.note != null && e.note!.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: AppColors.background,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      '“${e.note}”',
                                      style: const TextStyle(
                                        fontStyle: FontStyle.italic,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
