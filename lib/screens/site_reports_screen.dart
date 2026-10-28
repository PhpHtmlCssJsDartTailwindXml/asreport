import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../main.dart';
import '../models.dart';
import '../pdf/report_pdf.dart' show reportFileNamePdf;
import '../repo.dart';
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
          if (!snap.hasData) {
            return snap.hasError
                ? Center(child: Text('Error: ${snap.error}'))
                : const Center(child: CircularProgressIndicator());
          }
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
                ? const Center(child: Text('Aún no hay sitios'))
                : noResults(_query);
          }
          return RefreshIndicator(
            onRefresh: () async => setState(() => _future = _load()),
            child: ListView.separated(
              itemCount: items.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final s = items[i];
                final sum = summaries[s.id] ?? empty;
                return ListTile(
                  leading: CircleAvatar(
                    backgroundColor: sum.sent > 0
                        ? Colors.green.shade100
                        : Colors.grey.shade200,
                    child: Text('${sum.sent}'),
                  ),
                  title: Text(s.title),
                  subtitle: Text(
                    sum.lastSent == null
                        ? '${s.client} · ${sum.total} reporte${sum.total == 1 ? '' : 's'}, ninguno enviado'
                        : '${s.client} · último envío ${_dateTime.format(sum.lastSent!)}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => SiteReportListScreen(site: s),
                      ),
                    );
                    setState(() => _future = _load());
                  },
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
            ListTile(
              title: Text('Jornada ${r.jornada} · ${_date.format(r.startAt)}'),
              subtitle: Text(_statusLine(r)),
            ),
            const Divider(height: 1),
            if (r.pdfPath != null)
              ListTile(
                leading: const Icon(Icons.picture_as_pdf, color: Colors.red),
                title: const Text('Ver PDF'),
                subtitle: const Text('Versión guardada al aprobar'),
                onTap: () => Navigator.pop(ctx, 'pdf'),
              ),
            if (r.docPath != null)
              ListTile(
                leading: const Icon(
                  Icons.description,
                  color: Color(0xFF215E99),
                ),
                title: const Text('Ver Word'),
                subtitle: const Text('Se abre con Word u otra app'),
                onTap: () => Navigator.pop(ctx, 'word'),
              ),
            ListTile(
              leading: const Icon(Icons.edit_note),
              title: const Text('Abrir la jornada'),
              subtitle: const Text('Ver o editar sus datos y fotos'),
              onTap: () => Navigator.pop(ctx, 'edit'),
            ),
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
          if (!snap.hasData) {
            return snap.hasError
                ? Center(child: Text('Error: ${snap.error}'))
                : const Center(child: CircularProgressIndicator());
          }
          final all = snap.data!;
          if (all.isEmpty) {
            return const Center(
              child: Text('Este sitio aún no tiene reportes'),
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
              padding: const EdgeInsets.only(bottom: 88),
              children: [
                if (_repo.isAdmin && all.any(_selectable))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Text(
                      'Marca las jornadas aprobadas y toca "Enviar al cliente": '
                      'se abre tu correo con todo listo.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                for (final (title, items) in groups)
                  if (items.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                      child: Text(
                        '$title (${items.length})',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    for (final r in items)
                      ListTile(
                        leading: _selectable(r)
                            ? Checkbox(
                                value: _selected.contains(r.id),
                                onChanged: (_) => _toggle(r),
                              )
                            : Icon(
                                r.pdfPath != null
                                    ? Icons.picture_as_pdf
                                    : Icons.description,
                                color: r.enviado ? Colors.green : null,
                              ),
                        title: Text(
                          'Jornada ${r.jornada} · ${_date.format(r.startAt)}',
                        ),
                        subtitle: Text(_statusLine(r)),
                        trailing: const Icon(Icons.more_vert),
                        onTap: () => _open(r),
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
