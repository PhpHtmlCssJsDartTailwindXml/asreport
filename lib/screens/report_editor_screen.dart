import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../main.dart';
import '../models.dart';
import '../repo.dart';
import '../theme.dart';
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
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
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
            SheetHeader(
              title: 'Foto ${i + 1} de ${list.length}',
              subtitle: p.caption.isEmpty ? 'Sin descripción' : p.caption,
            ),
            SheetOption(
              icon: Icons.edit_outlined,
              title: 'Editar descripción',
              onTap: () => Navigator.pop(ctx, 'caption'),
            ),
            if (i > 0)
              SheetOption(
                icon: Icons.arrow_back,
                title: 'Mover antes',
                onTap: () => Navigator.pop(ctx, 'left'),
              ),
            if (i < list.length - 1)
              SheetOption(
                icon: Icons.arrow_forward,
                title: 'Mover después',
                onTap: () => Navigator.pop(ctx, 'right'),
              ),
            SheetOption(
              icon: Icons.delete_outline,
              color: AppColors.danger,
              background: AppColors.primaryLight,
              title: 'Eliminar foto',
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
            const SizedBox(height: 8),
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
        appBar: AppBar(title: const Text('Jornada')),
        body: const LoadingView(message: 'Cargando la jornada…'),
      );
    }
    final fmt = DateFormat('dd-MM-yyyy · HH:mm');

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
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Jornada ${r.jornada}'),
              Text(
                r.site.code,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          actions: [
            if (_canEdit)
              _saving
                  ? const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : _dirty
                  ? Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 38),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                        ),
                        onPressed: _save,
                        icon: const Icon(Icons.save_outlined, size: 18),
                        label: const Text('Guardar'),
                      ),
                    )
                  : const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Tooltip(
                        message: 'Todo guardado',
                        child: Icon(
                          Icons.cloud_done_outlined,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
            PopupMenuButton<String>(
              onSelected: (v) => switch (v) {
                'delete' => _delete(),
                _ => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => HistoryScreen(report: r)),
                ),
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'history',
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.history),
                    title: Text('Historial'),
                  ),
                ),
                if (_canEdit)
                  const PopupMenuItem(
                    value: 'delete',
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.delete_outline,
                        color: AppColors.danger,
                      ),
                      title: Text(
                        'Eliminar jornada',
                        style: TextStyle(color: AppColors.danger),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
        bottomNavigationBar: Container(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: FilledButton.icon(
                onPressed: _uploading.isNotEmpty ? null : _openDoc,
                icon: const Icon(Icons.description_outlined),
                label: Text(
                  _canEdit
                      ? 'Generar reporte (Word / PDF)'
                      : 'Ver reporte (Word / PDF)',
                ),
              ),
            ),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            _summary(r),
            // Lo que el admin pidió corregir al devolver el reporte.
            if (r.status == 'borrador' && r.reviewNote != null)
              InfoBanner(
                icon: Icons.feedback_outlined,
                color: AppColors.warning,
                background: AppColors.primaryLight,
                title: 'Observaciones de la revisión',
                message: r.reviewNote!,
              ),
            if (!_canEdit)
              InfoBanner(
                icon: r.locked ? Icons.lock_outline : Icons.visibility_outlined,
                title: r.locked
                    ? 'Reporte ${r.statusLabel.toLowerCase()}'
                    : 'Solo lectura',
                message: r.locked
                    ? (_repo.isAdmin
                          ? 'Está bloqueado. Para editarlo, vuélvelo a '
                                'borrador.'
                          : 'Está bloqueado. Solo un administrador '
                                'puede volverlo a borrador.')
                    : 'Este reporte lo creó otro supervisor. Puedes '
                          'verlo y compartir el Word, pero no '
                          'modificarlo.',
                action: r.locked && _repo.isAdmin
                    ? OutlinedButton.icon(
                        onPressed: _backToDraft,
                        icon: const Icon(Icons.lock_open),
                        label: const Text('Volver a borrador para editar'),
                      )
                    : null,
              ),
            _Section(
              step: 1,
              title: 'Datos de la jornada',
              icon: Icons.event_note_outlined,
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _DateField(
                          label: 'Inicio',
                          icon: Icons.play_circle_outline,
                          value: fmt.format(r.startAt),
                          onTap: _canEdit
                              ? () => _pickDateTime(start: true)
                              : null,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _DateField(
                          label: 'Término',
                          icon: Icons.stop_circle_outlined,
                          value: fmt.format(r.endAt),
                          onTap: _canEdit
                              ? () => _pickDateTime(start: false)
                              : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _version,
                    readOnly: !_canEdit,
                    decoration: const InputDecoration(
                      labelText: 'Versión',
                      isDense: true,
                      prefixIcon: Icon(Icons.numbers),
                    ),
                    onChanged: (_) => _markDirty(),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Especialidad',
                          style: TextStyle(
                            fontWeight: FontWeight.w500,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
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
              step: 2,
              title: 'Nómina de personal',
              icon: Icons.groups_outlined,
              subtitle: _staff.isEmpty
                  ? null
                  : '${_staff.length} persona${_staff.length == 1 ? '' : 's'}',
              trailing: !_canEdit
                  ? null
                  : TextButton.icon(
                      onPressed: _editStaff,
                      icon: const Icon(Icons.group_add_outlined),
                      label: const Text('Editar'),
                    ),
              child: _staff.isEmpty
                  ? _EmptyBox(
                      icon: Icons.group_add_outlined,
                      text: _canEdit
                          ? 'Toca para agregar al personal de la jornada'
                          : 'Sin personal asignado',
                      onTap: _canEdit ? _editStaff : null,
                    )
                  : Column(
                      children: [
                        for (final e in _staff)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: InitialsAvatar(name: e.fullName, size: 36),
                            title: Text(
                              e.fullName,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                            subtitle: Text('RUT ${e.rut}'),
                            trailing: Text(
                              e.position,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
            _Section(
              step: 3,
              title: 'Descripción de los trabajos',
              icon: Icons.construction_outlined,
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
                  const SizedBox(height: 12),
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
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 8, 4, 10),
              child: Row(
                children: [
                  StepBadge(5),
                  SizedBox(width: 12),
                  Text(
                    'Registro fotográfico',
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            for (final s in PhotoSection.values) _photoSection(s),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  /// Ficha de la jornada: sitio, estado, datos clave y qué falta completar.
  Widget _summary(Report r) {
    final location = [
      r.site.address,
      r.site.city,
    ].where((t) => t.isNotEmpty).join(', ');
    final total = r.progress ?? _average;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CodeChip(r.site.code),
                    const SizedBox(width: 8),
                    Text(
                      'Jornada ${r.jornada}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const Spacer(),
                    StatusBadge(status: r.status, label: r.statusLabel),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  r.site.name,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.2,
                    height: 1.25,
                  ),
                ),
                if (location.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    location,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Row(
              children: [
                Expanded(child: KeyValue('Cliente', r.site.client)),
                Expanded(child: KeyValue('Especialidad', r.specialty)),
                Expanded(
                  child: KeyValue(
                    'Avance',
                    '$total %',
                    valueColor: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
          // Lo que necesita el reporte, para ver de un vistazo qué falta.
          Container(
            color: AppColors.background,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: ListenableBuilder(
              listenable: _description,
              builder: (context, _) => Wrap(
                spacing: 14,
                runSpacing: 6,
                children: [
                  _Check('Nómina', _staff.isNotEmpty),
                  _Check('Descripción', _description.text.trim().isNotEmpty),
                  _Check('Avance', _progress.isNotEmpty),
                  _Check(
                    'Fotos (${_photos.length})',
                    _photos.isNotEmpty,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Avance por etapas ----------

  int get _average => ProgressItem.average(_progress);

  /// Edita (o agrega, si [index] es null) una etapa del avance.
  Future<void> _editStage([int? index]) async {
    final item = index == null ? null : _progress[index];
    final result = await showDialog<_StageResult>(
      context: context,
      builder: (_) => _StageDialog(item: item),
    );
    if (result == null) return;
    setState(() {
      if (result.delete) {
        _progress.removeAt(index!);
      } else {
        final target = item ?? ProgressItem(name: result.name);
        target.name = result.name;
        if (result.total != null) {
          target.setQuantity(result.done!, result.total!, unit: result.unit);
        } else {
          target.setPercent(result.percent);
        }
        if (item == null) _progress.add(target);
      }
      _dirty = true;
    });
  }

  /// El TOTAL se calcula como el promedio de las etapas; si hace falta, el
  /// supervisor puede fijarlo a mano.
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
              Text(
                'Calculado según las etapas: $_average %',
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            if (r.progress != null)
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Usar el cálculo'),
              ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Fijar'),
            ),
          ],
        ),
      ),
    );
    if (ok == null) return;
    setState(() {
      // Fijar el mismo valor del cálculo equivale a dejarlo calculado.
      r.progress = ok && total != _average ? total : null;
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
    final total = r.progress ?? _average;
    final measured = _progress.where((p) => p.byQuantity).length;
    return _Section(
      step: 4,
      title: 'Porcentaje de avances',
      icon: Icons.trending_up,
      subtitle: _progress.isEmpty
          ? null
          : '${_progress.length} etapas'
                '${measured == 0 ? '' : ' · $measured por cantidad'}',
      trailing: !_canEdit
          ? null
          : PopupMenuButton<String>(
              tooltip: 'Etapas',
              icon: const Icon(Icons.more_horiz),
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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Avance total arriba: es el dato que más se mira.
          Material(
            color: AppColors.primaryLight,
            borderRadius: BorderRadius.circular(AppRadius.field),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.field),
              onTap: _canEdit ? _editTotal : null,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'AVANCE TOTAL',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: .8,
                                  color: AppColors.primary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                r.progress == null
                                    ? 'Promedio de las etapas'
                                    : 'Fijado a mano · calculado $_average %',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '$total %',
                          style: const TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                            height: 1.1,
                            color: AppColors.ink,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _Bar(value: total, height: 8, track: AppColors.surface),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          if (_progress.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: _EmptyBox(
                icon: Icons.playlist_add,
                text: _canEdit ? 'Toca para agregar una etapa' : 'Sin etapas',
                onTap: _canEdit ? _editStage : null,
              ),
            ),
          ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            onReorderItem: (from, to) => setState(() {
              _progress.insert(to, _progress.removeAt(from));
              _dirty = true;
            }),
            children: [
              for (final (i, it) in _progress.indexed)
                _StageRow(
                  key: ObjectKey(it),
                  item: it,
                  index: i,
                  divider: i > 0,
                  canEdit: _canEdit,
                  onTap: () => _editStage(i),
                ),
            ],
          ),
          if (_canEdit && _progress.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Toca una etapa para registrar su avance. Para ordenarlas, '
                    'arrastra desde el ícono de la izquierda.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textMuted,
                      height: 1.4,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: _editStage,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Etapa'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _photoTile(ReportPhoto p) {
    Widget tile({bool highlight = false}) => Container(
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: highlight ? AppColors.primary : AppColors.border,
          width: highlight ? 3 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _canEdit ? () => _photoActions(p) : null,
        child: Column(
          children: [
            Expanded(
              child: SizedBox.expand(child: StorageImage(path: p.storagePath)),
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
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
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
      icon: Icons.photo_library_outlined,
      count: items.length,
      subtitle: [
        if (section == PhotoSection.diagrama)
          'Se copian automáticamente desde la jornada anterior',
        if (_canEdit && items.length > 1)
          'Mantén presionada una foto y arrástrala para cambiarla de lugar',
      ].join('\n').ifEmpty,
      trailing: !_canEdit
          ? null
          : IconButton.filledTonal(
              tooltip: 'Agregar fotos',
              onPressed: up != null ? null : () => _addPhotos(section),
              icon: const Icon(Icons.add_a_photo_outlined),
            ),
      child: Column(
        children: [
          if (up != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: up.$1 / up.$2,
                minHeight: 6,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Subiendo ${up.$1} de ${up.$2}…',
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ),
          ],
          if (items.isEmpty && up == null)
            _EmptyBox(
              icon: Icons.add_a_photo_outlined,
              text: _canEdit ? 'Toca para agregar fotos' : 'Sin fotos',
              onTap: _canEdit ? () => _addPhotos(section) : null,
            ),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: .82,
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
    this.step,
    this.icon,
    this.count,
    this.subtitle,
    this.trailing,
    required this.child,
  });
  final String title;
  final int? step;
  final IconData? icon;
  final int? count;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: count == null || count == 0 ? title : '$title ($count)',
      step: step,
      icon: icon,
      subtitle: subtitle,
      trailing: trailing,
      child: child,
    );
  }
}

/// Barra de avance redondeada; verde al llegar a 100 %.
class _Bar extends StatelessWidget {
  const _Bar({
    required this.value,
    this.height = 6,
    this.track = AppColors.background,
  });
  final int value;
  final double height;
  final Color track;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: LinearProgressIndicator(
        value: value / 100,
        minHeight: height,
        backgroundColor: track,
        color: value >= 100 ? AppColors.success : AppColors.primary,
      ),
    );
  }
}

/// Fila de una etapa: nombre, cantidad, barra y porcentaje.
class _StageRow extends StatelessWidget {
  const _StageRow({
    super.key,
    required this.item,
    required this.index,
    required this.divider,
    required this.canEdit,
    required this.onTap,
  });
  final ProgressItem item;
  final int index;
  final bool divider;
  final bool canEdit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final it = item;
    return Material(
      color: AppColors.surface,
      child: InkWell(
        onTap: canEdit ? onTap : null,
        child: Container(
          decoration: BoxDecoration(
            border: divider
                ? const Border(top: BorderSide(color: AppColors.border))
                : null,
          ),
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(
            children: [
              if (canEdit)
                ReorderableDragStartListener(
                  index: index,
                  child: const Padding(
                    padding: EdgeInsets.only(right: 10),
                    child: Icon(
                      Icons.drag_indicator,
                      size: 20,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            it.name,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              height: 1.3,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          '${it.percent} %',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: it.percent >= 100
                                ? AppColors.success
                                : AppColors.ink,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    _Bar(value: it.percent),
                    const SizedBox(height: 5),
                    Text(
                      it.byQuantity ? it.quantityLabel : 'Por porcentaje',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: it.byQuantity
                            ? FontWeight.w500
                            : FontWeight.w400,
                        color: it.byQuantity
                            ? AppColors.textSecondary
                            : AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Resultado del diálogo de una etapa.
class _StageResult {
  const _StageResult.delete()
    : delete = true,
      name = '',
      percent = 0,
      done = null,
      total = null,
      unit = '';
  const _StageResult({
    required this.name,
    this.percent = 0,
    this.done,
    this.total,
    this.unit = '',
  }) : delete = false;
  final bool delete;
  final String name;
  final int percent;
  final int? done;
  final int? total;
  final String unit;
}

/// Registra el avance de una etapa: por cantidad (5 de 10) o por porcentaje.
class _StageDialog extends StatefulWidget {
  const _StageDialog({this.item});
  final ProgressItem? item;

  @override
  State<_StageDialog> createState() => _StageDialogState();
}

class _StageDialogState extends State<_StageDialog> {
  late final _name = TextEditingController(text: widget.item?.name);
  late final _done = TextEditingController(
    text: widget.item?.byQuantity == true ? '${widget.item!.done}' : '0',
  );
  late final _total = TextEditingController(
    text: widget.item?.byQuantity == true ? '${widget.item!.total}' : '',
  );
  late final _unit = TextEditingController(text: widget.item?.unit);
  // Una etapa nueva parte por cantidad; una existente, como estaba.
  late bool _byQuantity =
      widget.item == null || widget.item!.byQuantity || widget.item!.percent == 0;
  late int _percent = widget.item?.percent ?? 0;

  @override
  void dispose() {
    for (final c in [_name, _done, _total, _unit]) {
      c.dispose();
    }
    super.dispose();
  }

  int? get _doneValue => int.tryParse(_done.text.trim());
  int? get _totalValue => int.tryParse(_total.text.trim());

  /// null si la cantidad es válida; si no, qué corregir.
  String? get _quantityError {
    final d = _doneValue, t = _totalValue;
    if (t == null || t <= 0) return 'Indica el total (mayor que 0).';
    if (d == null || d < 0) return 'Indica cuánto se lleva.';
    if (d > t) return 'El avance no puede superar el total.';
    return null;
  }

  int get _result => _byQuantity
      ? (_quantityError == null ? ProgressItem.percentOf(_doneValue!, _totalValue!) : 0)
      : _percent;

  bool get _valid =>
      _name.text.trim().isNotEmpty && (!_byQuantity || _quantityError == null);

  void _step(int delta) {
    final next = ((_doneValue ?? 0) + delta).clamp(0, _totalValue ?? 1 << 30);
    setState(() => _done.text = '$next');
  }

  void _submit() {
    if (!_valid) return;
    Navigator.pop(
      context,
      _byQuantity
          ? _StageResult(
              name: _name.text.trim(),
              done: _doneValue,
              total: _totalValue,
              unit: _unit.text.trim(),
            )
          : _StageResult(name: _name.text.trim(), percent: _percent),
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final error = _byQuantity && _total.text.trim().isNotEmpty
        ? _quantityError
        : null;
    InputDecoration number(String label) => InputDecoration(
      labelText: label,
      isDense: true,
      counterText: '',
    );
    return AlertDialog(
      title: Text(item == null ? 'Nueva etapa' : 'Avance de la etapa'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _name,
            autofocus: item == null,
            maxLength: 150,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Etapa',
              counterText: '',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: true, label: Text('Por cantidad')),
              ButtonSegment(value: false, label: Text('Por %')),
            ],
            selected: {_byQuantity},
            onSelectionChanged: (v) => setState(() => _byQuantity = v.first),
          ),
          const SizedBox(height: 16),
          if (_byQuantity) ...[
            Row(
              children: [
                IconButton.outlined(
                  tooltip: 'Uno menos',
                  onPressed: () => _step(-1),
                  icon: const Icon(Icons.remove),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _done,
                    keyboardType: TextInputType.number,
                    maxLength: 7,
                    textAlign: TextAlign.center,
                    decoration: number('Avance'),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.outlined(
                  tooltip: 'Uno más',
                  onPressed: () => _step(1),
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _total,
                    keyboardType: TextInputType.number,
                    maxLength: 7,
                    decoration: number('Total'),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _unit,
                    maxLength: 20,
                    decoration: const InputDecoration(
                      labelText: 'Unidad',
                      hintText: 'antenas, m…',
                      isDense: true,
                      counterText: '',
                    ),
                  ),
                ),
              ],
            ),
            if (error != null) ...[
              const SizedBox(height: 8),
              Text(
                error,
                style: const TextStyle(color: AppColors.danger, fontSize: 12.5),
              ),
            ],
          ] else ...[
            Slider(
              value: _percent.toDouble(),
              max: 100,
              divisions: 100,
              label: '$_percent %',
              onChanged: (v) => setState(() => _percent = v.round()),
            ),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 6,
              children: [
                for (final v in [0, 25, 50, 75, 100])
                  ChoiceChip(
                    label: Text('$v %'),
                    selected: _percent == v,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _percent = v),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 18),
          // Resultado: el % que irá al reporte.
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(AppRadius.field),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Avance de la etapa',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    Text(
                      '$_result %',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _Bar(value: _result, track: AppColors.border),
              ],
            ),
          ),
        ],
      ),
      actions: [
        if (item != null)
          TextButton(
            onPressed: () => Navigator.pop(context, const _StageResult.delete()),
            child: const Text(
              'Quitar',
              style: TextStyle(color: AppColors.danger),
            ),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _valid ? _submit : null,
          child: const Text('Listo'),
        ),
      ],
    );
  }
}

/// Recuadro punteado para una sección vacía; al tocarlo agrega contenido.
class _EmptyBox extends StatelessWidget {
  const _EmptyBox({required this.icon, required this.text, this.onTap});
  final IconData icon;
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.background,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            children: [
              Icon(
                icon,
                color: onTap == null ? AppColors.textMuted : AppColors.primary,
              ),
              const SizedBox(height: 6),
              Text(
                text,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: onTap == null
                      ? AppColors.textMuted
                      : AppColors.primary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ítem de la lista de lo que necesita el reporte: listo o pendiente.
class _Check extends StatelessWidget {
  const _Check(this.label, this.done);
  final String label;
  final bool done;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          done ? Icons.check_circle : Icons.radio_button_unchecked,
          size: 15,
          color: done ? AppColors.success : AppColors.textMuted,
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: done ? AppColors.ink : AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.icon,
    required this.value,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          prefixIcon: Icon(icon, size: 20),
          prefixIconConstraints: const BoxConstraints(minWidth: 40),
        ),
        child: Text(
          value,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
        ),
      ),
    );
  }
}
