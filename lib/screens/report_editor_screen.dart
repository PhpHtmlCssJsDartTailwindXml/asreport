import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../main.dart';
import '../models.dart';
import '../repo.dart';
import 'employees_screen.dart';
import 'history_screen.dart';
import 'report_doc_screen.dart';
import 'widgets.dart';

class ReportEditorScreen extends StatefulWidget {
  const ReportEditorScreen({super.key, required this.reportId});
  final String reportId;

  @override
  State<ReportEditorScreen> createState() => _ReportEditorScreenState();
}

class _ReportEditorScreenState extends State<ReportEditorScreen> {
  final _repo = Repo.instance;
  Report? _report;
  List<Employee> _staff = [];
  List<ReportPhoto> _photos = [];
  List<ProgressItem> _progress = [];
  final _uploading = <PhotoSection, (int done, int total)>{};
  bool _dirty = false;
  bool _saving = false;

  final _version = TextEditingController();
  final _description = TextEditingController();
  final _observations = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        _repo.report(widget.reportId),
        _repo.reportStaff(widget.reportId),
        _repo.photos(widget.reportId),
        _repo.progress(widget.reportId),
      ]);
      final r = results[0] as Report;
      _version.text = r.version;
      _description.text = r.description;
      _observations.text = r.observations;
      setState(() {
        _report = r;
        _staff = results[1] as List<Employee>;
        _photos = results[2] as List<ReportPhoto>;
        _progress = results[3] as List<ProgressItem>;
      });
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _backToDraft() async {
    final r = _report!;
    if (!await confirmBackToDraft(context, r)) return;
    try {
      await _repo.backToDraft(r);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Reporte en borrador: ya puedes editarlo'),
        ),
      );
      setState(() {});
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  /// Solo el autor o un admin editan; el resto ve el reporte en modo lectura.
  bool get _canEdit => _report != null && _repo.canEdit(_report!);

  void _markDirty() {
    if (!_dirty) setState(() => _dirty = true);
  }

  Future<bool> _save({bool quiet = false}) async {
    final r = _report!;
    if (r.endAt.isBefore(r.startAt)) {
      showError(context, 'El término no puede ser anterior al inicio.');
      return false;
    }
    r
      ..version = _version.text.trim().isEmpty ? '1.0' : _version.text.trim()
      ..description = _description.text.trim()
      ..observations = _observations.text.trim();
    setState(() => _saving = true);
    try {
      await _repo.updateReport(r);
      await _repo.setReportStaff(r.id, _staff);
      await _repo.setProgress(r.id, _progress);
      setState(() => _dirty = false);
      if (!quiet && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Guardado')));
      }
      return true;
    } catch (e) {
      if (mounted) showError(context, e);
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openDoc() async {
    if (_canEdit) {
      if (_staff.isEmpty) {
        showError(context, 'Agrega al menos una persona a la nómina.');
        return;
      }
      if (_description.text.trim().isEmpty) {
        showError(context, 'Falta la descripción de los trabajos.');
        return;
      }
      if (!await _save(quiet: true) || !mounted) return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReportDocScreen(
          report: _report!,
          staff: _staff,
          photos: _photos,
          progress: _progress,
        ),
      ),
    );
    setState(() {}); // el estado pudo cambiar (revisión / enviado)
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Eliminar esta jornada?'),
        content: const Text(
          'Se borrarán sus datos y fotos. No se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _repo.deleteReport(_report!);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  // ---------- Fechas ----------

  Future<void> _pickDateTime({required bool start}) async {
    final r = _report!;
    final current = start ? r.startAt : r.endAt;
    final date = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (time == null) return;
    final value = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    setState(() {
      if (start) {
        r.startAt = value;
      } else {
        r.endAt = value;
      }
      _dirty = true;
    });
  }

  // ---------- Personal ----------

  Future<void> _editStaff() async {
    final all = await _repo.employees(onlyActive: true);
    if (!mounted) return;
    final selected = {for (final e in _staff) e.id};
    var query = '';
    final result = await showDialog<Set<String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text('Personal de la jornada (${selected.length})'),
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SearchField(
                    hint: 'Buscar nombre, RUT o cargo…',
                    onChanged: (v) => setState(() => query = v),
                  ),
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      // Los ya marcados se mantienen aunque el filtro los oculte.
                      for (final e in all.where(
                        (e) => matchesQuery(query, employeeSearchFields(e)),
                      ))
                        CheckboxListTile(
                          value: selected.contains(e.id),
                          title: Text(e.fullName),
                          subtitle: Text('${e.position} · ${e.rut}'),
                          onChanged: (v) => setState(
                            () =>
                                v! ? selected.add(e.id) : selected.remove(e.id),
                          ),
                        ),
                      ListTile(
                        leading: const Icon(Icons.person_add),
                        title: const Text('Agregar trabajador nuevo'),
                        onTap: () async {
                          if (await editEmployee(ctx) && ctx.mounted) {
                            Navigator.pop(ctx, {...selected, '__reload__'});
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, selected),
              child: const Text('Listo'),
            ),
          ],
        ),
      ),
    );
    if (result == null) return;
    if (result.remove('__reload__')) {
      _staff = all.where((e) => result.contains(e.id)).toList();
      return _editStaff();
    }
    setState(() {
      // Mantiene el orden previo y agrega los nuevos al final (supervisores primero).
      final kept = _staff.where((e) => result.contains(e.id)).toList();
      final added =
          all
              .where(
                (e) => result.contains(e.id) && !kept.any((k) => k.id == e.id),
              )
              .toList()
            ..sort(
              (a, b) => cargoRank(a.position).compareTo(cargoRank(b.position)),
            );
      _staff = [...kept, ...added];
      _dirty = true;
    });
  }

  // ---------- Fotos ----------

  List<ReportPhoto> _of(PhotoSection s) =>
      _photos.where((p) => p.section == s).toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  Future<void> _addPhotos(PhotoSection section) async {
    final files = await pickImages(context);
    if (files.isEmpty) return;
    final existing = _of(section);
    final usedCaptions = existing.map((p) => p.caption).toSet();
    final suggestions = section.suggestedCaptions
        .where((c) => !usedCaptions.contains(c))
        .iterator;

    setState(() => _uploading[section] = (0, files.length));
    var order = existing.isEmpty ? 0 : existing.last.sortOrder + 1;
    var failed = 0;
    for (final f in files) {
      try {
        final photo = await _repo.addPhoto(
          reportId: _report!.id,
          section: section,
          file: f,
          sortOrder: order++,
          caption: suggestions.moveNext() ? suggestions.current : '',
        );
        setState(() => _photos.add(photo));
      } catch (_) {
        failed++;
      }
      setState(() {
        final (done, total) = _uploading[section]!;
        _uploading[section] = (done + 1, total);
      });
    }
    setState(() => _uploading.remove(section));
    if (failed > 0 && mounted) {
      showError(
        context,
        'No se pudieron subir $failed foto(s). Revisa la conexión y vuelve a intentar.',
      );
    }
  }

  /// Intercambia dos fotos de la misma sección. En "Personal en Terreno" los
  /// pies (Supervisor / Técnicos) pertenecen a la celda, así que se quedan
  /// donde estaban; en el resto la descripción viaja con su foto.
  Future<void> _swap(ReportPhoto a, ReportPhoto b) async {
    final list = _of(a.section);
    final i = list.indexOf(a), j = list.indexOf(b);
    if (i < 0 || j < 0 || i == j) return;
    list[i] = b;
    list[j] = a;
    try {
      if (a.section == PhotoSection.personal) {
        final captionA = a.caption, captionB = b.caption;
        await _repo.updatePhotoCaption(a, captionB);
        await _repo.updatePhotoCaption(b, captionA);
      }
      await _repo.reorderPhotos(list);
    } catch (e) {
      if (mounted) showError(context, e);
    }
    if (mounted) setState(() {});
  }

  Future<void> _photoActions(ReportPhoto p) async {
    final list = _of(p.section);
    final i = list.indexOf(p);
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.edit),
              title: const Text('Editar descripción'),
              onTap: () => Navigator.pop(ctx, 'caption'),
            ),
            if (i > 0)
              ListTile(
                leading: const Icon(Icons.arrow_back),
                title: const Text('Mover antes'),
                onTap: () => Navigator.pop(ctx, 'left'),
              ),
            if (i < list.length - 1)
              ListTile(
                leading: const Icon(Icons.arrow_forward),
                title: const Text('Mover después'),
                onTap: () => Navigator.pop(ctx, 'right'),
              ),
            ListTile(
              leading: const Icon(Icons.delete, color: Colors.red),
              title: const Text('Eliminar foto'),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (action == null || !mounted) return;
    try {
      switch (action) {
        case 'caption':
          await _editCaption(p);
        case 'left' || 'right':
          await _swap(p, list[action == 'left' ? i - 1 : i + 1]);
        case 'delete':
          await _repo.deletePhoto(p);
          _photos.remove(p);
      }
      setState(() {});
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _editCaption(ReportPhoto p) async {
    final ctrl = TextEditingController(text: p.caption);
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Descripción de la foto'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: ctrl,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Ej: Antena n°3 conectores, sellado, rotulado',
              ),
              onSubmitted: (v) => Navigator.pop(ctx, v),
            ),
            if (p.section.suggestedCaptions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                children: [
                  for (final s in p.section.suggestedCaptions)
                    ActionChip(
                      label: Text(s),
                      onPressed: () => Navigator.pop(ctx, s),
                    ),
                ],
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    if (value != null) await _repo.updatePhotoCaption(p, value);
  }

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    final r = _report;
    if (r == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final fmt = DateFormat('dd-MM-yyyy  HH:mm');

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _save(quiet: true) && context.mounted) {
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text('${r.site.code} · Jornada ${r.jornada}'),
          actions: [
            if (_canEdit) ...[
              IconButton(
                tooltip: 'Guardar',
                onPressed: _saving || !_dirty ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save),
              ),
            ],
            PopupMenuButton<String>(
              onSelected: (v) => switch (v) {
                'delete' => _delete(),
                _ => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => HistoryScreen(report: r)),
                ),
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'history', child: Text('Historial')),
                if (_canEdit)
                  const PopupMenuItem(
                    value: 'delete',
                    child: Text('Eliminar jornada'),
                  ),
              ],
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: FilledButton.icon(
              onPressed: _uploading.isNotEmpty ? null : _openDoc,
              icon: const Icon(Icons.description),
              label: Text(
                _canEdit
                    ? 'Generar reporte (Word / PDF)'
                    : 'Ver reporte (Word / PDF)',
              ),
            ),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            // Lo que el admin pidió corregir al devolver el reporte.
            if (r.status == 'borrador' && r.reviewNote != null)
              Card(
                color: Colors.orange.shade50,
                child: ListTile(
                  leading: const Icon(Icons.feedback, color: Colors.orange),
                  title: const Text('Observaciones de la revisión'),
                  subtitle: Text(r.reviewNote!),
                ),
              ),
            if (!_canEdit)
              Card(
                color: Theme.of(context).colorScheme.secondaryContainer,
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(r.locked ? Icons.lock : Icons.visibility),
                      title: Text(
                        r.locked
                            ? 'Reporte ${r.statusLabel.toLowerCase()}'
                            : 'Solo lectura',
                      ),
                      subtitle: Text(
                        r.locked
                            ? (_repo.isAdmin
                                  ? 'Está bloqueado. Para editarlo, vuélvelo a '
                                        'borrador.'
                                  : 'Está bloqueado. Solo un administrador '
                                        'puede volverlo a borrador.')
                            : 'Este reporte lo creó otro supervisor. Puedes '
                                  'verlo y compartir el Word, pero no '
                                  'modificarlo.',
                      ),
                    ),
                    if (r.locked && _repo.isAdmin)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: OutlinedButton.icon(
                          onPressed: _backToDraft,
                          icon: const Icon(Icons.lock_open),
                          label: const Text('Volver a borrador para editar'),
                        ),
                      ),
                  ],
                ),
              ),
            _Section(
              title: r.site.title,
              subtitle: '${r.site.address} · ${r.site.client}',
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _DateField(
                          label: 'Inicio',
                          value: fmt.format(r.startAt),
                          onTap: _canEdit
                              ? () => _pickDateTime(start: true)
                              : null,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _DateField(
                          label: 'Término',
                          value: fmt.format(r.endAt),
                          onTap: _canEdit
                              ? () => _pickDateTime(start: false)
                              : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _version,
                    readOnly: !_canEdit,
                    decoration: const InputDecoration(
                      labelText: 'Versión',
                      isDense: true,
                    ),
                    onChanged: (_) => _markDirty(),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Expanded(child: Text('Especialidad')),
                      SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(value: 'RF', label: Text('RF')),
                          ButtonSegment(value: 'OO.EE', label: Text('OO.EE')),
                        ],
                        selected: {r.specialty},
                        onSelectionChanged: !_canEdit
                            ? null
                            : (v) => setState(() {
                                r.specialty = v.first;
                                _dirty = true;
                              }),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            _Section(
              title: 'Nómina de personal',
              trailing: !_canEdit
                  ? null
                  : TextButton.icon(
                      onPressed: _editStaff,
                      icon: const Icon(Icons.group_add),
                      label: const Text('Editar'),
                    ),
              child: _staff.isEmpty
                  ? const Text('Sin personal asignado')
                  : Column(
                      children: [
                        for (final e in _staff)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(e.fullName),
                            subtitle: Text('${e.rut} · ${e.position}'),
                          ),
                      ],
                    ),
            ),
            _Section(
              title: 'Descripción de los trabajos',
              child: Column(
                children: [
                  TextField(
                    controller: _description,
                    readOnly: !_canEdit,
                    minLines: 5,
                    maxLines: null,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Trabajos realizados (una línea por trabajo)',
                      hintText:
                          'Tendido de cable desde SP17 hasta antena 11, 55 m\n'
                          'Conexión, sellado y rotulado de antena 3 piso 7',
                      alignLabelWithHint: true,
                    ),
                    onChanged: (_) => _markDirty(),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _observations,
                    readOnly: !_canEdit,
                    minLines: 3,
                    maxLines: null,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText:
                          'A tener en consideración (se arrastra a la '
                          'siguiente jornada)',
                      alignLabelWithHint: true,
                    ),
                    onChanged: (_) => _markDirty(),
                  ),
                ],
              ),
            ),
            _progressSection(r),
            for (final s in PhotoSection.values) _photoSection(s),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  // ---------- Avance por etapas ----------

  int get _average => _progress.isEmpty
      ? 0
      : (_progress.fold<int>(0, (s, i) => s + i.percent) / _progress.length)
            .round();

  /// Edita (o agrega, si [index] es null) una etapa del avance.
  Future<void> _editStage([int? index]) async {
    final item = index == null ? null : _progress[index];
    final name = TextEditingController(text: item?.name);
    var percent = item?.percent ?? 0;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(item == null ? 'Nueva etapa' : 'Avance de la etapa'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                autofocus: item == null,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Etapa'),
              ),
              const SizedBox(height: 16),
              Text('$percent %', style: Theme.of(ctx).textTheme.headlineSmall),
              Slider(
                value: percent.toDouble(),
                max: 100,
                divisions: 100,
                label: '$percent %',
                onChanged: (v) => setState(() => percent = v.round()),
              ),
              Wrap(
                spacing: 6,
                children: [
                  for (final v in [0, 25, 50, 75, 100])
                    ActionChip(
                      label: Text('$v%'),
                      onPressed: () => setState(() => percent = v),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            if (item != null)
              TextButton(
                onPressed: () => Navigator.pop(ctx, 'delete'),
                child: const Text(
                  'Quitar',
                  style: TextStyle(color: Colors.red),
                ),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 'ok'),
              child: const Text('Listo'),
            ),
          ],
        ),
      ),
    );
    if (result == null) return;
    setState(() {
      if (result == 'delete') {
        _progress.removeAt(index!);
      } else if (name.text.trim().isNotEmpty) {
        if (item == null) {
          _progress.add(ProgressItem(name: name.text.trim(), percent: percent));
        } else {
          item
            ..name = name.text.trim()
            ..percent = percent;
        }
      }
      _dirty = true;
    });
  }

  /// El TOTAL lo fija el supervisor (en los reportes no es el promedio);
  /// si no lo fija, se usa el promedio de las etapas.
  Future<void> _editTotal() async {
    final r = _report!;
    var total = r.progress ?? _average;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Porcentaje TOTAL'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('$total %', style: Theme.of(ctx).textTheme.headlineSmall),
              Slider(
                value: total.toDouble(),
                max: 100,
                divisions: 100,
                label: '$total %',
                onChanged: (v) => setState(() => total = v.round()),
              ),
              TextButton(
                onPressed: () => setState(() => total = _average),
                child: Text('Usar el promedio de las etapas ($_average %)'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Listo'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    setState(() {
      r.progress = total;
      _dirty = true;
    });
  }

  /// Reemplaza las etapas por las de otro sitio (con avance en 0).
  Future<void> _copyStagesFromSite() async {
    final sites = (await _repo.sites())
        .where((s) => s.id != _report!.site.id)
        .toList();
    if (!mounted) return;
    var query = '';
    final site = await showDialog<Site>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Copiar etapas de…'),
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SearchField(
                    hint: 'Buscar sitio…',
                    onChanged: (v) => setState(() => query = v),
                  ),
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final s in sites.where(
                        (s) => matchesQuery(query, [s.title, s.client, s.city]),
                      ))
                        ListTile(
                          title: Text(s.title),
                          subtitle: Text(s.client),
                          onTap: () => Navigator.pop(ctx, s),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
          ],
        ),
      ),
    );
    if (site == null) return;
    try {
      final stages = await _repo.stagesOfSite(site.id);
      if (!mounted) return;
      if (stages.isEmpty) {
        showError(
          context,
          '${site.title} todavía no tiene jornadas con etapas.',
        );
        return;
      }
      if (!await _confirmReplaceStages()) return;
      setState(() {
        _progress = stages;
        _dirty = true;
      });
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _resetStages() async {
    if (!await _confirmReplaceStages()) return;
    setState(() {
      _progress = [
        for (final s in defaultProgressStages) ProgressItem(name: s),
      ];
      _dirty = true;
    });
  }

  Future<bool> _confirmReplaceStages() async {
    if (_progress.isEmpty) return true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Reemplazar las etapas?'),
        content: const Text(
          'Se reemplazará la lista actual de etapas y sus porcentajes.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reemplazar'),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  Widget _progressSection(Report r) {
    Widget pct(int v) => SizedBox(
      width: 52,
      child: Text(
        '$v %',
        textAlign: TextAlign.end,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
    );
    return _Section(
      title: 'Porcentaje de avances',
      subtitle: _canEdit
          ? 'Etapas propias de este sitio: se copian a la próxima jornada. '
                'Toca una para cambiar nombre o %; arrastra el ícono de la '
                'izquierda para ordenar.'
          : null,
      trailing: !_canEdit
          ? null
          : PopupMenuButton<String>(
              tooltip: 'Etapas',
              icon: const Icon(Icons.playlist_add),
              onSelected: (v) => switch (v) {
                'add' => _editStage(),
                'copy' => _copyStagesFromSite(),
                _ => _resetStages(),
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'add', child: Text('Agregar etapa')),
                PopupMenuItem(
                  value: 'copy',
                  child: Text('Copiar etapas de otro sitio'),
                ),
                PopupMenuItem(
                  value: 'reset',
                  child: Text('Usar la lista base de etapas'),
                ),
              ],
            ),
      child: Column(
        children: [
          ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            onReorder: (from, to) => setState(() {
              if (to > from) to--;
              _progress.insert(to, _progress.removeAt(from));
              _dirty = true;
            }),
            children: [
              for (final (i, it) in _progress.indexed)
                ListTile(
                  key: ObjectKey(it),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: !_canEdit
                      ? null
                      : ReorderableDragStartListener(
                          index: i,
                          child: const Icon(Icons.drag_handle),
                        ),
                  title: Text(it.name),
                  subtitle: LinearProgressIndicator(value: it.percent / 100),
                  trailing: pct(it.percent),
                  onTap: _canEdit ? () => _editStage(i) : null,
                ),
            ],
          ),
          const Divider(),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Porcentaje TOTAL',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: r.progress == null
                ? const Text('Promedio de las etapas (toca para fijarlo)')
                : null,
            trailing: pct(r.progress ?? _average),
            onTap: _canEdit ? _editTotal : null,
          ),
        ],
      ),
    );
  }

  Widget _photoTile(ReportPhoto p) {
    Widget tile({bool highlight = false}) => Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: highlight
            ? Border.all(color: Theme.of(context).colorScheme.primary, width: 3)
            : null,
      ),
      child: InkWell(
        onTap: _canEdit ? () => _photoActions(p) : null,
        child: Column(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox.expand(
                  child: StorageImage(path: p.storagePath),
                ),
              ),
            ),
            InkWell(
              onTap: _canEdit
                  ? () async {
                      try {
                        await _editCaption(p);
                        if (mounted) setState(() {});
                      } catch (e) {
                        if (mounted) showError(context, e);
                      }
                    }
                  : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (_canEdit) ...[
                      Icon(
                        p.caption.isEmpty ? Icons.add_comment : Icons.edit,
                        size: 14,
                        color: Colors.grey,
                      ),
                      const SizedBox(width: 4),
                    ],
                    Flexible(
                      child: Text(
                        p.caption.isEmpty
                            ? (_canEdit
                                  ? 'Agregar descripción (opcional)'
                                  : 'Sin descripción')
                            : p.caption,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: p.caption.isEmpty ? Colors.grey : null,
                          fontStyle: p.caption.isEmpty
                              ? FontStyle.italic
                              : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (!_canEdit) return tile();
    return DragTarget<ReportPhoto>(
      onWillAcceptWithDetails: (d) =>
          d.data.id != p.id && d.data.section == p.section,
      onAcceptWithDetails: (d) => _swap(d.data, p),
      builder: (context, candidates, _) => LongPressDraggable<ReportPhoto>(
        data: p,
        feedback: Material(
          elevation: 6,
          borderRadius: BorderRadius.circular(8),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            width: 120,
            height: 120,
            child: StorageImage(path: p.storagePath),
          ),
        ),
        childWhenDragging: Opacity(opacity: .3, child: tile()),
        child: tile(highlight: candidates.isNotEmpty),
      ),
    );
  }

  Widget _photoSection(PhotoSection section) {
    final items = _of(section);
    final up = _uploading[section];
    return _Section(
      title: section.label,
      subtitle: [
        if (section == PhotoSection.diagrama)
          'Se copian automáticamente desde la jornada anterior',
        if (_canEdit && items.length > 1)
          'Mantén presionada una foto y arrástrala para cambiarla de lugar',
      ].join('\n').ifEmpty,
      trailing: !_canEdit
          ? null
          : IconButton.filledTonal(
              onPressed: up != null ? null : () => _addPhotos(section),
              icon: const Icon(Icons.add_a_photo),
            ),
      child: Column(
        children: [
          if (up != null) ...[
            LinearProgressIndicator(value: up.$1 / up.$2),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text('Subiendo ${up.$1} de ${up.$2}…'),
            ),
          ],
          if (items.isEmpty && up == null)
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('Sin fotos'),
            ),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: .85,
            children: [for (final p in items) _photoTile(p)],
          ),
        ],
      ),
    );
  }
}

extension on String {
  String? get ifEmpty => isEmpty ? null : this;
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    this.subtitle,
    this.trailing,
    required this.child,
  });
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle!,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
                if (trailing != null) trailing!,
              ],
            ),
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.value,
    required this.onTap,
  });
  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(labelText: label, isDense: true),
        child: Text(value),
      ),
    );
  }
}
