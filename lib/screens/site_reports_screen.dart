import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../main.dart';
import '../models.dart';
import '../pdf/report_pdf.dart' show reportFileNamePdf;
import '../repo.dart';
import '../theme.dart';
import '../word/report_docx.dart' show reportFileName;
import 'pdf_viewer_screen.dart';
import 'report_editor_screen.dart';
import 'send_to_client.dart';
import 'widgets.dart';

final _date = DateFormat('dd-MM-yyyy');
final _dateTime = DateFormat('dd-MM-yyyy HH:mm');

/// Sitios ordenados por su último envío (el más reciente arriba).
class SitesReportsScreen extends StatefulWidget {
  const SitesReportsScreen({super.key});

  @override
  State<SitesReportsScreen> createState() => _SitesReportsScreenState();
}

class _SitesReportsScreenState extends State<SitesReportsScreen> {
  final _repo = Repo.instance;
  late Future<(List<Site>, Map<String, SiteSummary>)> _future = _load();
  String _query = '';

  Future<(List<Site>, Map<String, SiteSummary>)> _load() async {
    final results = await Future.wait([_repo.sites(), _repo.siteSummaries()]);
    return (results[0] as List<Site>, results[1] as Map<String, SiteSummary>);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Reportes por sitio'),
        bottom: searchBarBottom(
          hint: 'Buscar sitio, cliente, ciudad…',
          onChanged: (v) => setState(() => _query = v),
        ),
      ),
      body: FutureBuilder(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) {
            return ErrorState(
              error: snap.error,
              onRetry: () => setState(() => _future = _load()),
            );
          }
          if (!snap.hasData) return const LoadingView();
          final (sites, summaries) = snap.data!;
          final empty = SiteSummary();
          final items =
              sites
                  .where(
                    (s) => matchesQuery(_query, [
                      s.title,
                      s.client,
                      s.city,
                      s.address,
                    ]),
                  )
                  .toList()
                // Último envío más reciente arriba; sin envíos al final.
                ..sort((a, b) {
                  final la = summaries[a.id]?.lastSent;
                  final lb = summaries[b.id]?.lastSent;
                  if (la == null && lb == null) {
                    return a.title.compareTo(b.title);
                  }
                  if (la == null) return 1;
                  if (lb == null) return -1;
                  return lb.compareTo(la);
                });
          if (items.isEmpty) {
            return _query.isEmpty
                ? const EmptyState(
                    icon: Icons.folder_off_outlined,
                    title: 'Aún no hay sitios',
                  )
                : noResults(_query);
          }
          return RefreshIndicator(
            onRefresh: () async => setState(() => _future = _load()),
            child: ListView.separated(
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                24 + MediaQuery.paddingOf(context).bottom,
              ),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final s = items[i];
                final sum = summaries[s.id] ?? empty;
                final sent = sum.sent > 0;
                return Card(
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => SiteReportListScreen(site: s),
                        ),
                      );
                      setState(() => _future = _load());
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          IconTile(
                            icon: sent
                                ? Icons.folder_shared
                                : Icons.folder_outlined,
                            size: 46,
                            color: sent ? AppColors.primary : AppColors.textMuted,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                CodeChip(s.code),
                                const SizedBox(height: 6),
                                Text(
                                  s.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 15,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  sum.lastSent == null
                                      ? 'Sin envíos al cliente'
                                      : 'Último envío: ${_dateTime.format(sum.lastSent!)}',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    _Pill(
                                      '${sum.total} reporte${sum.total == 1 ? '' : 's'}',
                                    ),
                                    _Pill(
                                      '${sum.sent} enviado${sum.sent == 1 ? '' : 's'}',
                                      color: sent ? StatusStyle.of('enviado').color : null,
                                    ),
                                    if (s.client.isNotEmpty) _Pill(s.client),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right,
                            color: AppColors.textMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

/// Reportes de un sitio: enviados (el último arriba), aprobados y en proceso.
class SiteReportListScreen extends StatefulWidget {
  const SiteReportListScreen({super.key, required this.site});
  final Site site;

  @override
  State<SiteReportListScreen> createState() => _SiteReportListScreenState();
}

class _SiteReportListScreenState extends State<SiteReportListScreen> {
  final _repo = Repo.instance;
  late Future<List<Report>> _future = _repo.reportsOfSite(widget.site.id);

  /// Jornadas marcadas para enviar al cliente (solo admin, solo aprobadas
  /// o ya enviadas, que tienen su PDF guardado).
  final _selected = <String>{};
  bool _sending = false;

  void _reload() => setState(() {
    _selected.clear();
    _future = _repo.reportsOfSite(widget.site.id);
  });

  bool _selectable(Report r) => canSendToClient(r);

  void _toggle(Report r) => setState(() {
    if (!_selected.remove(r.id)) _selected.add(r.id);
  });

  Future<void> _sendToClient(List<Report> all) async {
    final reports = all.where((r) => _selected.contains(r.id)).toList();
    if (reports.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Marca las jornadas que quieres enviar al cliente'),
        ),
      );
      return;
    }
    setState(() => _sending = true);
    await sendReportsToClient(context, reports);
    if (!mounted) return;
    setState(() => _sending = false);
    _reload();
  }

  Future<void> _open(Report r) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            SheetHeader(
              title: 'Jornada ${r.jornada} · ${_date.format(r.startAt)}',
              subtitle: _statusLine(r),
            ),
            if (r.pdfPath != null)
              SheetOption(
                icon: Icons.picture_as_pdf_outlined,
                color: AppColors.danger,
                background: AppColors.primaryLight,
                title: 'Ver PDF',
                subtitle: 'Versión guardada al aprobar',
                onTap: () => Navigator.pop(ctx, 'pdf'),
              ),
            if (r.docPath != null)
              SheetOption(
                icon: Icons.description_outlined,
                title: 'Ver Word',
                subtitle: 'Se abre con Word u otra app',
                onTap: () => Navigator.pop(ctx, 'word'),
              ),
            SheetOption(
              icon: Icons.edit_note,
              color: AppColors.textPrimary,
              background: AppColors.background,
              title: 'Abrir la jornada',
              subtitle: 'Ver o editar sus datos y fotos',
              onTap: () => Navigator.pop(ctx, 'edit'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'pdf':
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PdfViewerScreen(
              title: '${r.site.code} · Jornada ${r.jornada}',
              fileName: reportFileNamePdf(r),
              load: () => _repo.reportFile(r.pdfPath!),
            ),
          ),
        );
      case 'word':
        await _openWord(r);
      case 'edit':
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ReportEditorScreen(reportId: r.id)),
        );
        _reload();
    }
  }

  Future<void> _openWord(Report r) async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(const SnackBar(content: Text('Descargando Word…')));
    try {
      final bytes = await _repo.reportFile(r.docPath!);
      final name = reportFileName(r);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, mimeType: docxMime, name: name)],
          fileNameOverrides: [name],
          subject: name,
        ),
      );
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      messenger.hideCurrentSnackBar();
    }
  }

  String _statusLine(Report r) => switch (r.status) {
    'enviado' =>
      r.sentAt == null
          ? 'Enviado'
          : 'Enviado el ${_dateTime.format(r.sentAt!)}',
    'aprobado' =>
      r.approvedAt == null
          ? 'Aprobado, sin enviar'
          : 'Aprobado el ${_dateTime.format(r.approvedAt!)}, sin enviar',
    _ => r.statusLabel,
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _selected.isEmpty
              ? widget.site.title
              : '${_selected.length} seleccionada${_selected.length == 1 ? '' : 's'}',
        ),
        actions: [
          if (_selected.isNotEmpty)
            IconButton(
              tooltip: 'Quitar selección',
              icon: const Icon(Icons.close),
              onPressed: () => setState(_selected.clear),
            ),
        ],
      ),
      floatingActionButton: FutureBuilder<List<Report>>(
        future: _future,
        builder: (context, snap) =>
            !snap.hasData || !snap.data!.any(_selectable)
            ? const SizedBox.shrink()
            : FloatingActionButton.extended(
                onPressed: _sending ? null : () => _sendToClient(snap.data!),
                icon: _sending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.forward_to_inbox),
                label: const Text('Enviar al cliente'),
              ),
      ),
      body: FutureBuilder<List<Report>>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) {
            return ErrorState(error: snap.error, onRetry: _reload);
          }
          if (!snap.hasData) return const LoadingView();
          final all = snap.data!;
          if (all.isEmpty) {
            return const EmptyState(
              icon: Icons.description_outlined,
              title: 'Sin reportes',
              message: 'Este sitio aún no tiene jornadas registradas.',
            );
          }
          final groups = [
            ('Enviados', all.where((r) => r.enviado).toList()),
            ('Aprobados, sin enviar', all.where((r) => r.aprobado).toList()),
            ('En proceso', all.where((r) => !r.locked).toList()),
          ];
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              children: [
                _SiteHeader(site: widget.site, reports: all),
                if (_repo.isAdmin && all.any(_selectable))
                  const InfoBanner(
                    icon: Icons.forward_to_inbox_outlined,
                    title: 'Envío al cliente',
                    message:
                        'Marca las jornadas aprobadas y toca "Enviar al '
                        'cliente": se abre tu correo con todo listo.',
                  ),
                for (final (title, items) in groups)
                  if (items.isNotEmpty) ...[
                    SectionLabel(
                      '$title · ${items.length}',
                      padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                    ),
                    for (final r in items)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _ReportRow(
                          report: r,
                          statusLine: _statusLine(r),
                          selectable: _selectable(r),
                          selected: _selected.contains(r.id),
                          onToggle: () => _toggle(r),
                          onTap: () => _open(r),
                        ),
                      ),
                  ],
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Etiqueta gris pequeña ("5 reportes").
class _Pill extends StatelessWidget {
  const _Pill(this.text, {this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.textSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color == null ? AppColors.background : c.withValues(alpha: .1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 12, color: c, fontWeight: FontWeight.w500),
      ),
    );
  }
}

/// Resumen del sitio arriba de su lista de reportes.
class _SiteHeader extends StatelessWidget {
  const _SiteHeader({required this.site, required this.reports});
  final Site site;
  final List<Report> reports;

  @override
  Widget build(BuildContext context) {
    Widget stat(String value, String label, Color color) => Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
    final location = [
      site.address,
      site.city,
    ].where((t) => t.isNotEmpty).join(', ');
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(site.name, style: Theme.of(context).textTheme.titleMedium),
            if (location.isNotEmpty || site.client.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                [location, site.client].where((t) => t.isNotEmpty).join(' · '),
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ],
            const SizedBox(height: 14),
            const Divider(),
            const SizedBox(height: 12),
            Row(
              children: [
                stat('${reports.length}', 'Jornadas', AppColors.primary),
                stat(
                  '${reports.where((r) => r.aprobado).length}',
                  'Por enviar',
                  StatusStyle.of('aprobado').color,
                ),
                stat(
                  '${reports.where((r) => r.enviado).length}',
                  'Enviadas',
                  StatusStyle.of('enviado').color,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Fila de una jornada del sitio, con casilla si se puede enviar al cliente.
class _ReportRow extends StatelessWidget {
  const _ReportRow({
    required this.report,
    required this.statusLine,
    required this.selectable,
    required this.selected,
    required this.onToggle,
    required this.onTap,
  });
  final Report report;
  final String statusLine;
  final bool selectable;
  final bool selected;
  final VoidCallback onToggle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final r = report;
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: selected ? AppColors.primary : AppColors.border,
          width: selected ? 1.5 : 1,
        ),
      ),
      color: selected ? AppColors.primaryLight : null,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 12, 10),
          child: Row(
            children: [
              if (selectable)
                Checkbox(value: selected, onChanged: (_) => onToggle())
              else
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: IconTile(
                    icon: r.pdfPath != null
                        ? Icons.picture_as_pdf_outlined
                        : Icons.description_outlined,
                    size: 36,
                    color: StatusStyle.of(r.status).color,
                    background: StatusStyle.of(r.status).background,
                  ),
                ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Jornada ${r.jornada} · ${_date.format(r.startAt)}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      statusLine,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              StatusBadge(status: r.status, label: r.statusLabel),
            ],
          ),
        ),
      ),
    );
  }
}
