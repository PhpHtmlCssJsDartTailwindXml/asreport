import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../files.dart';
import '../main.dart';
import '../models.dart';
import '../pdf/report_pdf.dart';
import '../repo.dart';
import '../theme.dart';
import '../word/report_docx.dart';
import 'history_screen.dart';
import 'pdf_viewer_screen.dart';
import 'send_to_client.dart';
import 'widgets.dart';

/// Genera el Word del reporte y maneja el flujo:
/// borrador → en revisión → aprobado (habilita el PDF) → enviado al cliente.
class ReportDocScreen extends StatefulWidget {
  const ReportDocScreen({
    super.key,
    required this.report,
    required this.staff,
    required this.photos,
    required this.progress,
  });
  final Report report;
  final List<Employee> staff;
  final List<ReportPhoto> photos;
  final List<ProgressItem> progress;

  @override
  State<ReportDocScreen> createState() => _ReportDocScreenState();
}

class _ReportDocScreenState extends State<ReportDocScreen> {
  final _repo = Repo.instance;
  // Plantilla y fotos se descargan una vez y sirven para el Word y el PDF.
  late final Future<_DocArgs> _args = _loadArgs();
  late Future<Uint8List> _doc = _generateDoc();
  Future<Uint8List>? _pdf;
  bool _busy = false;

  Report get r => widget.report;
  bool get _canEdit => _repo.canEdit(r);

  static final _dateTime = DateFormat("dd-MM-yyyy 'a las' HH:mm");

  Future<_DocArgs> _loadArgs() async {
    final template = (await rootBundle.load(
      'assets/plantilla_reporte.docx',
    )).buffer.asUint8List();
    final paths = {
      for (final p in widget.photos) p.storagePath,
      if (r.site.coverPhotoPath != null) r.site.coverPhotoPath!,
    };
    final images = <String, Uint8List>{};
    await Future.wait(
      paths.map((p) async {
        images[p] = await _repo.imageBytes(p);
      }),
    );
    return (
      template: template,
      report: r,
      staff: widget.staff,
      photos: widget.photos,
      images: images,
      progress: widget.progress,
      cover: r.site.coverPhotoPath == null
          ? null
          : images[r.site.coverPhotoPath!],
    );
  }

  // Armar el Word / PDF (y enderezar fotos) es pesado: va en otro hilo para
  // no congelar la pantalla.
  Future<Uint8List> _generateDoc() async =>
      compute(_buildDocInIsolate, await _args);

  Future<Uint8List> _generatePdf() =>
      _pdf ??= _args.then((a) => compute(_buildPdfInIsolate, a));

  Future<void> _shareFile(Uint8List bytes, String name, String mime) =>
      SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, mimeType: mime, name: name)],
          fileNameOverrides: [name],
          subject: name,
        ),
      );

  /// El Word oficial: el corregido a mano si existe, si no el generado.
  Future<Uint8List> _officialDoc() async =>
      r.docManual && r.docPath != null ? _repo.reportFile(r.docPath!) : _doc;

  Future<void> _shareDoc() async {
    setState(() => _busy = true);
    try {
      await _shareFile(await _officialDoc(), reportFileName(r), docxMime);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Elige un archivo del teléfono y lo devuelve si pasa la validación.
  Future<Uint8List?> _pickFile(
    String ext,
    String? Function(Uint8List) check,
  ) async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: [ext],
      withData: true,
    );
    final bytes = result?.files.single.bytes;
    if (bytes == null) return null;
    final error = check(bytes);
    if (error != null) {
      if (mounted) showError(context, error);
      return null;
    }
    return bytes;
  }

  Future<void> _uploadManualDoc() async {
    final bytes = await _pickFile('docx', FileCheck.docx);
    if (bytes == null || !mounted) return;
    if (!await _confirm(
      '¿Usar este Word como oficial?',
      'El Word que subes reemplaza al generado por la app y será el que se '
          'comparta y revise. Queda registrado en el historial.',
      'Usar este Word',
    )) {
      return;
    }
    setState(() => _busy = true);
    try {
      await _repo.uploadDoc(r, bytes, manual: true);
      _done('Word corregido guardado como versión oficial');
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _useGeneratedDoc() async {
    if (!await _confirm(
      '¿Volver al Word de la app?',
      'Se descarta el Word corregido a mano y vuelve a valer el que genera la '
          'app con los datos de la jornada.',
      'Usar Word de la app',
    )) {
      return;
    }
    setState(() => _busy = true);
    try {
      await _repo.useGeneratedDoc(r, await _doc);
      _done('Ahora vale el Word generado por la app');
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// El admin devuelve el reporte indicando qué corregir.
  Future<void> _returnForCorrection() async {
    final ctrl = TextEditingController();
    final note = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Devolver para corregir'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: 4,
          maxLength: 2000,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: '¿Qué hay que corregir?',
            hintText: 'Ej: falta foto de antena 5',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (ctrl.text.trim().length < 3) return;
              Navigator.pop(ctx, ctrl.text.trim());
            },
            child: const Text('Devolver'),
          ),
        ],
      ),
    );
    if (note == null) return;
    setState(() => _busy = true);
    try {
      await _repo.returnForCorrection(r, note);
      _done('Reporte devuelto con tus observaciones');
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Aprobado: el PDF guardado al aprobar. Si no: vista previa recién generada.
  Future<Uint8List> _pdfToView() async {
    if (r.locked && r.pdfPath != null) {
      try {
        return await _repo.reportFile(r.pdfPath!);
      } catch (_) {
        // Si el archivo guardado no está, se genera con los mismos datos.
      }
    }
    return _generatePdf();
  }

  Future<void> _viewPdf() => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => PdfViewerScreen(
        title: '${r.site.code} · Jornada ${r.jornada}',
        fileName: reportFileNamePdf(r),
        load: _pdfToView,
        allowExport: r.locked,
      ),
    ),
  );

  Future<void> _exportPdf() async {
    setState(() => _busy = true);
    try {
      final Uint8List bytes;
      if (r.pdfPath != null) {
        bytes = await _repo.reportFile(r.pdfPath!);
      } else {
        bytes = await _generatePdf();
        // La primera exportación deja también una copia en la nube.
        if (_repo.isAdmin) await _repo.uploadPdf(r, bytes);
      }
      await _shareFile(bytes, reportFileNamePdf(r), 'application/pdf');
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Guarda el Word actual en la nube y, si corresponde, cambia el estado.
  Future<void> _saveAndSet(String? status, String done) async {
    setState(() => _busy = true);
    try {
      if (!r.docManual) await _repo.uploadDoc(r, await _doc);
      if (status != null && status != r.status) {
        await _repo.setStatus(r, status);
      }
      _done(done);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Aprobar: guarda el Word y el PDF definitivos y bloquea el reporte.
  Future<void> _approve() async {
    if (!await _confirm(
      '¿Aprobar el reporte?',
      'Se guardarán el Word y el PDF de esta versión. Los supervisores ya no '
          'podrán modificarlo.',
      'Aprobar',
    )) {
      return;
    }
    Uint8List? manualPdf;
    if (!mounted) return;
    if (r.docManual) {
      final choice = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('PDF del Word corregido'),
          content: const Text(
            'El Word oficial fue corregido a mano. Para que el PDF tenga esas '
            'correcciones, súbelo exportado desde Word (Archivo → Guardar como '
            '→ PDF). Si no, se genera con los datos de la app.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'app'),
              child: const Text('Generar con la app'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 'upload'),
              child: const Text('Subir PDF'),
            ),
          ],
        ),
      );
      if (choice == null) return;
      if (choice == 'upload') {
        manualPdf = await _pickFile('pdf', FileCheck.pdf);
        if (manualPdf == null) return;
      }
    }
    setState(() => _busy = true);
    try {
      if (!r.docManual) await _repo.uploadDoc(r, await _doc);
      await _repo.uploadPdf(r, manualPdf ?? await _generatePdf());
      await _repo.setStatus(r, 'aprobado');
      _done('Reporte aprobado. Ya puedes exportarlo a PDF.');
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _backToDraft() async {
    if (!await confirmBackToDraft(context, r)) return;
    setState(() => _busy = true);
    try {
      await _repo.backToDraft(r);
      _pdf = null;
      _done('Reporte en borrador: ya puedes editarlo');
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setStatusOnly(String status, String done) async {
    setState(() => _busy = true);
    try {
      await _repo.setStatus(r, status);
      _done(done);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _done(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
    setState(() {});
  }

  Future<bool> _confirm(String title, String body, String action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  List<Widget> _actions() {
    final admin = _repo.isAdmin;
    final w = <Widget>[];
    void primary(String label, IconData icon, VoidCallback onTap) => w.add(
      FilledButton.icon(
        onPressed: _busy ? null : onTap,
        icon: Icon(icon),
        label: Text(label),
      ),
    );
    void secondary(String label, IconData icon, VoidCallback onTap) => w.add(
      OutlinedButton.icon(
        onPressed: _busy ? null : onTap,
        icon: Icon(icon),
        label: Text(label),
      ),
    );

    switch (r.status) {
      case 'borrador' when _canEdit:
        primary(
          'Enviar a revisión',
          Icons.rate_review,
          () => _saveAndSet('revision', 'Reporte enviado a revisión'),
        );
      case 'revision':
        if (admin) {
          primary('Aprobar reporte', Icons.verified_outlined, _approve);
          secondary('Devolver para corregir', Icons.undo, _returnForCorrection);
        }
        if (_canEdit) {
          if (!r.docManual) {
            secondary(
              'Guardar esta versión del Word',
              Icons.cloud_upload,
              () => _saveAndSet(null, 'Word actualizado en la nube'),
            );
          }
        }
      case 'aprobado':
        if (admin) {
          primary('Marcar como enviado al cliente', Icons.send, () async {
            if (await _confirm(
              '¿Marcar como enviado?',
              'Confirma que ya enviaste el reporte al cliente.',
              'Marcar enviado',
            )) {
              await _setStatusOnly('enviado', 'Reporte marcado como enviado');
            }
          });
          secondary(
            'Volver a borrador para editar',
            Icons.lock_open,
            _backToDraft,
          );
        }
      case 'enviado' when admin:
        secondary(
          'Volver a borrador para editar',
          Icons.lock_open,
          _backToDraft,
        );
    }
    return w;
  }

  String _statusHelp() => switch (r.status) {
    'borrador' =>
      _canEdit
          ? 'Revisa el Word. Cuando esté completo, envíalo a revisión.'
          : 'El supervisor aún está completando este reporte.',
    'revision' =>
      _repo.isAdmin
          ? 'Revisa el Word. Si hay que corregir algo, edita el reporte en la '
                'app (o devuélvelo a borrador) y vuelve aquí. Cuando esté '
                'listo, apruébalo para poder exportarlo a PDF.'
          : 'Un administrador está revisando este reporte.',
    'aprobado' =>
      'Aprobado${r.approvedAt == null ? '' : ' el ${_dateTime.format(r.approvedAt!)}'}. '
          'Exporta el PDF y envíalo al cliente.',
    _ =>
      r.sentAt == null
          ? 'Este reporte ya fue enviado al cliente.'
          : 'Enviado al cliente el ${_dateTime.format(r.sentAt!)}.',
  };

  @override
  Widget build(BuildContext context) {
    final count = widget.photos.length;
    return Scaffold(
      appBar: AppBar(title: Text('${r.site.code} · Jornada ${r.jornada}')),
      body: FutureBuilder<Uint8List>(
        future: _doc,
        builder: (context, snap) {
          if (snap.hasError) {
            return EmptyState(
              icon: Icons.error_outline,
              title: 'No se pudo generar el Word',
              message: '${snap.error}',
              action: FilledButton.icon(
                onPressed: () => setState(() => _doc = _generateDoc()),
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar'),
              ),
            );
          }
          if (!snap.hasData) {
            return LoadingView(
              message:
                  'Generando Word con $count foto${count == 1 ? '' : 's'}…\n'
                  'Esto puede tardar unos segundos.',
            );
          }
          final kb = snap.data!.length / 1024;
          final size = kb > 1024
              ? '${(kb / 1024).toStringAsFixed(1)} MB'
              : '${kb.round()} KB';
          final actions = _actions();
          final canSend = canSendToClient(r);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              if (_busy)
                const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: LinearProgressIndicator(),
                ),
              // Estado del flujo de aprobación.
              SectionCard(
                title: 'Estado del reporte',
                icon: Icons.flag_outlined,
                trailing: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: StatusBadge(status: r.status, label: r.statusLabel),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _StatusStepper(status: r.status),
                    const SizedBox(height: 14),
                    Text(
                      _statusHelp(),
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                        height: 1.45,
                      ),
                    ),
                    if (actions.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      for (final (i, a) in actions.indexed) ...[
                        if (i > 0) const SizedBox(height: 8),
                        a,
                      ],
                    ],
                  ],
                ),
              ),
              // Documento Word.
              SectionCard(
                title: 'Documento Word',
                icon: Icons.description_outlined,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(AppRadius.field),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.insert_drive_file_outlined,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  reportFileName(r),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                                Text(
                                  r.docManual
                                      ? 'Corregido a mano (versión oficial)'
                                      : '$count foto${count == 1 ? '' : 's'} · $size',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.tonalIcon(
                      onPressed: _busy ? null : _shareDoc,
                      icon: const Icon(Icons.share_outlined),
                      label: const Text('Abrir / compartir Word'),
                    ),
                    // Corrección a mano: solo mientras el reporte se puede editar.
                    if (_canEdit) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _uploadManualDoc,
                        icon: const Icon(Icons.upload_file),
                        label: Text(
                          r.docManual
                              ? 'Subir otra versión corregida'
                              : 'Subir Word corregido a mano',
                        ),
                      ),
                      if (r.docManual) ...[
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: _busy ? null : _useGeneratedDoc,
                          icon: const Icon(Icons.restore),
                          label: const Text('Volver a usar el Word de la app'),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
              // PDF y envío al cliente.
              SectionCard(
                title: 'PDF y envío',
                icon: Icons.picture_as_pdf_outlined,
                subtitle: r.locked
                    ? null
                    : 'El PDF se habilita al aprobar el reporte',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: _busy ? null : _viewPdf,
                      icon: const Icon(Icons.chrome_reader_mode_outlined),
                      label: Text(r.locked ? 'Ver PDF' : 'Vista previa en PDF'),
                    ),
                    // Exportar el PDF: solo reportes aprobados (o ya enviados).
                    if (r.locked) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _exportPdf,
                        icon: const Icon(Icons.ios_share),
                        label: const Text('Exportar PDF'),
                      ),
                    ],
                    // Enviar el PDF oficial al cliente desde el correo del usuario.
                    if (canSend) ...[
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.success,
                        ),
                        onPressed: _busy
                            ? null
                            : () async {
                                setState(() => _busy = true);
                                await sendReportsToClient(context, [r]);
                                if (mounted) setState(() => _busy = false);
                              },
                        icon: const Icon(Icons.forward_to_inbox),
                        label: Text(
                          r.enviado
                              ? 'Reenviar al cliente por correo'
                              : 'Enviar al cliente por correo',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.history, color: AppColors.primary),
                  title: const Text(
                    'Historial del reporte',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text('Quién hizo qué y cuándo'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => HistoryScreen(report: r)),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Pasos del flujo del reporte con el actual destacado.
class _StatusStepper extends StatelessWidget {
  const _StatusStepper({required this.status});
  final String status;

  static const _steps = [
    ('borrador', 'Borrador'),
    ('revision', 'Revisión'),
    ('aprobado', 'Aprobado'),
    ('enviado', 'Enviado'),
  ];

  @override
  Widget build(BuildContext context) {
    final current = _steps.indexWhere((s) => s.$1 == status);
    const color = AppColors.primary;
    final children = <Widget>[];
    for (final (i, (_, label)) in _steps.indexed) {
      final done = i < current;
      final active = i == current;
      if (i > 0) {
        children.add(
          Expanded(
            child: Container(
              height: 2,
              margin: const EdgeInsets.only(bottom: 20),
              color: i <= current ? color : AppColors.border,
            ),
          ),
        );
      }
      children.add(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done || active ? color : AppColors.surface,
                border: Border.all(
                  color: done || active ? color : AppColors.border,
                  width: 2,
                ),
              ),
              child: Center(
                child: done
                    ? const Icon(Icons.check, size: 16, color: Colors.white)
                    : Text(
                        '${i + 1}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: active ? Colors.white : AppColors.textMuted,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                color: active ? color : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: children,
    );
  }
}

typedef _DocArgs = ({
  Uint8List template,
  Report report,
  List<Employee> staff,
  List<ReportPhoto> photos,
  Map<String, Uint8List> images,
  List<ProgressItem> progress,
  Uint8List? cover,
});

Uint8List _buildDocInIsolate(_DocArgs a) => buildReportDocx(
  template: a.template,
  report: a.report,
  staff: a.staff,
  photos: a.photos,
  images: a.images,
  progress: a.progress,
  cover: a.cover,
);

Future<Uint8List> _buildPdfInIsolate(_DocArgs a) => buildReportPdf(
  template: a.template,
  report: a.report,
  staff: a.staff,
  photos: a.photos,
  images: a.images,
  progress: a.progress,
  cover: a.cover,
);
