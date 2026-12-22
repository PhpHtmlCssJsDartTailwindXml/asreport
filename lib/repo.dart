import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'models.dart';

const _photosBucket = 'fotos';
const _docBucket = 'reportes';
const docxMime =
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
const _reportSelect = '*, site:sites(*)';

/// Acceso a datos de Supabase. Todas las pantallas pasan por aquí.
class Repo {
  Repo._();
  static final instance = Repo._();

  SupabaseClient get _db => Supabase.instance.client;

  // Las URLs firmadas duran 1 hora; se cachean para no pedirlas en cada build.
  final _signedUrls = <String, (String, DateTime)>{};
  final _bytesCache = <String, Uint8List>{};

  // ---------- Usuario actual ----------

  /// Perfil del usuario con sesión; se carga al entrar y lo usan las pantallas
  /// para saber qué puede hacer cada uno.
  UserProfile? me;

  String? get myId => _db.auth.currentUser?.id;
  bool get isAdmin => me?.isAdmin ?? false;

  /// Un reporte aprobado o enviado no lo edita nadie (ni el admin) hasta que
  /// vuelva a borrador. Si no, el admin edita todo y el autor los suyos.
  /// Lo mismo exige la base de datos.
  bool canEdit(Report r) =>
      !r.locked && (isAdmin || (r.createdBy != null && r.createdBy == myId));

  Future<UserProfile?> loadMe() async {
    final id = myId;
    if (id == null) return me = null;
    final row = await _db.from('profiles').select().eq('id', id).maybeSingle();
    return me = row == null ? null : UserProfile.fromMap(row);
  }

  Future<void> changePassword(String password) async {
    await _db.auth.updateUser(UserAttributes(password: password));
    await _db.rpc('password_changed');
    await loadMe();
  }

  Future<void> signOut() async {
    me = null;
    _signedUrls.clear();
    _bytesCache.clear();
    await _db.auth.signOut();
  }

  // ---------- Usuarios (admin) ----------

  Future<List<UserProfile>> profiles() async {
    final rows = await _db.from('profiles').select().order('full_name');
    return rows.map(UserProfile.fromMap).toList();
  }

  Future<void> _adminUsers(Map<String, dynamic> body) async {
    await _db.functions.invoke('admin-users', body: body);
  }

  Future<void> createUser({
    required String email,
    required String fullName,
    required String role,
    required String password,
    String signoff = 'atento',
  }) => _adminUsers({
    'action': 'create',
    'signoff': signoff,
    'email': email,
    'full_name': fullName,
    'role': role,
    'password': password,
  });

  Future<void> updateUser(
    String id, {
    String? fullName,
    String? role,
    bool? active,
    String? signoff,
  }) => _adminUsers({
    'action': 'update',
    'signoff': ?signoff,
    'id': id,
    'full_name': ?fullName,
    'role': ?role,
    'active': ?active,
  });

  Future<void> resetPassword(String id, String password) =>
      _adminUsers({'action': 'reset_password', 'id': id, 'password': password});

  // ---------- Sitios ----------

  Future<List<Site>> sites() async {
    final rows = await _db.from('sites').select().order('code');
    return rows.map(Site.fromMap).toList();
  }

  Future<Site> saveSite({
    String? id,
    required String code,
    required String name,
    required String address,
    required String city,
    required String client,
    List<String> clientTo = const [],
    List<String> clientCc = const [],
    String clientGreeting = '',
  }) async {
    final data = {
      'code': code.trim(),
      'name': name.trim(),
      'address': address.trim(),
      'city': city.trim(),
      'client': client.trim(),
      'client_to': clientTo,
      'client_cc': clientCc,
      'client_greeting': clientGreeting.trim(),
    };
    final row = id == null
        ? await _db.from('sites').insert(data).select().single()
        : await _db.from('sites').update(data).eq('id', id).select().single();
    return Site.fromMap(row);
  }

  Future<void> setSiteCover(Site site, XFile file) async {
    final path = await _uploadImage('sitios/${site.id}', file);
    await _db
        .from('sites')
        .update({'cover_photo_path': path})
        .eq('id', site.id);
    if (site.coverPhotoPath != null) {
      await _deleteIfUnreferenced(site.coverPhotoPath!);
    }
  }

  // ---------- Personal ----------

  Future<List<Employee>> employees({bool onlyActive = false}) async {
    var q = _db.from('employees').select();
    if (onlyActive) q = q.eq('active', true);
    final rows = await q.order('full_name');
    return rows.map(Employee.fromMap).toList();
  }

  Future<void> saveEmployee({
    String? id,
    required String fullName,
    required String rut,
    required String position,
    bool active = true,
  }) async {
    final data = {
      'full_name': fullName.trim(),
      'rut': rut.trim(),
      'position': position.trim(),
      'active': active,
    };
    if (id == null) {
      await _db.from('employees').insert(data);
    } else {
      await _db.from('employees').update(data).eq('id', id);
    }
  }

  // ---------- Reportes ----------

  Future<List<Report>> reports() async {
    final rows = await _db
        .from('reports')
        .select(_reportSelect)
        .order('start_at', ascending: false)
        .limit(200);
    return rows.map(Report.fromMap).toList();
  }

  /// Reportes de un sitio: los enviados primero, el último enviado arriba;
  /// luego el resto por fecha de jornada.
  Future<List<Report>> reportsOfSite(String siteId) async {
    final rows = await _db
        .from('reports')
        .select(_reportSelect)
        .eq('site_id', siteId)
        .order('sent_at', ascending: false, nullsFirst: false)
        .order('jornada', ascending: false);
    return rows.map(Report.fromMap).toList();
  }

  /// Resumen liviano por sitio para la vista "Reportes por sitio".
  Future<Map<String, SiteSummary>> siteSummaries() async {
    final rows = await _db.from('reports').select('site_id, status, sent_at');
    final out = <String, SiteSummary>{};
    for (final r in rows) {
      final s = out.putIfAbsent(r['site_id'] as String, SiteSummary.new);
      s.total++;
      if (r['status'] == 'enviado') {
        s.sent++;
        final at = r['sent_at'] == null
            ? null
            : DateTime.parse(r['sent_at'] as String).toLocal();
        if (at != null && (s.lastSent == null || at.isAfter(s.lastSent!))) {
          s.lastSent = at;
        }
      }
    }
    return out;
  }

  /// Descarga el Word o PDF guardado de un reporte.
  Future<Uint8List> reportFile(String path) =>
      _db.storage.from(_docBucket).download(path);

  Future<Report> report(String id) async {
    final row = await _db
        .from('reports')
        .select(_reportSelect)
        .eq('id', id)
        .single();
    return Report.fromMap(row);
  }

  /// Crea la jornada siguiente del sitio, arrastrando desde la anterior lo que
  /// normalmente se repite: personal, observaciones acumuladas, diagramas y
  /// el avance por etapas.
  Future<Report> createNextJornada(Site site) async {
    final prev = await _db
        .from('reports')
        .select('id, jornada, observations, version, progress, specialty')
        .eq('site_id', site.id)
        .order('jornada', ascending: false)
        .limit(1)
        .maybeSingle();

    final prevProgress = prev == null
        ? <ProgressItem>[]
        : await progress(prev['id'] as String);

    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day, now.hour);
    final row = await _db
        .from('reports')
        .insert({
          'site_id': site.id,
          'jornada': (prev?['jornada'] as int? ?? 0) + 1,
          'start_at': start.toUtc().toIso8601String(),
          'end_at': now.toUtc().toIso8601String(),
          'observations': prev?['observations'] ?? '',
          'version': prev?['version'] ?? '1.0',
          // Si las etapas se miden por cantidad, el total se calcula solo;
          // si no, se arrastra el que se fijó a mano.
          'progress': prevProgress.any((p) => p.byQuantity)
              ? null
              : prev?['progress'],
          'specialty': prev?['specialty'] ?? 'RF',
        })
        .select(_reportSelect)
        .single();
    final report = Report.fromMap(row);

    await setProgress(
      report.id,
      prevProgress.isNotEmpty
          ? [for (final p in prevProgress) p.copy()]
          : [for (final s in defaultProgressStages) ProgressItem(name: s)],
    );

    if (prev != null) {
      final prevId = prev['id'] as String;
      final staff = await _db
          .from('report_staff')
          .select('employee_id, sort_order')
          .eq('report_id', prevId);
      if (staff.isNotEmpty) {
        await _db.from('report_staff').insert([
          for (final s in staff) {...s, 'report_id': report.id},
        ]);
      }
      final diagrams = await _db
          .from('report_photos')
          .select('caption, sort_order, storage_path, section')
          .eq('report_id', prevId)
          .eq('section', PhotoSection.diagrama.value);
      if (diagrams.isNotEmpty) {
        await _db.from('report_photos').insert([
          for (final d in diagrams) {...d, 'report_id': report.id},
        ]);
      }
    }
    return report;
  }

  Future<void> updateReport(Report r) async {
    await _db
        .from('reports')
        .update({
          'version': r.version.trim(),
          'specialty': r.specialty,
          'start_at': r.startAt.toUtc().toIso8601String(),
          'end_at': r.endAt.toUtc().toIso8601String(),
          'description': r.description,
          'observations': r.observations,
          'progress': r.progress,
        })
        .eq('id', r.id);
  }

  /// borrador -> revision -> aprobado -> enviado. Aprobar y enviar: solo admin.
  Future<void> setStatus(Report r, String status) async {
    await _db.from('reports').update({'status': status}).eq('id', r.id);
    r.status = status;
  }

  /// Desbloquea un reporte aprobado o enviado (solo admin). El PDF aprobado
  /// deja de valer: se borra y se vuelve a generar al aprobar de nuevo.
  Future<void> backToDraft(Report r, {String? note}) async {
    final oldPdf = r.pdfPath;
    await _setStatusWithNote(r, 'borrador', note);
    r.pdfPath = null;
    if (oldPdf != null) {
      await _db.storage.from(_docBucket).remove([oldPdf]);
    }
  }

  /// Admin devuelve a borrador un reporte en revisión, indicando qué corregir.
  Future<void> returnForCorrection(Report r, String note) =>
      _setStatusWithNote(r, 'borrador', note);

  Future<void> _setStatusWithNote(Report r, String status, String? note) async {
    final clean = note?.trim();
    await _db
        .from('reports')
        .update({
          'status': status,
          'review_note': (clean == null || clean.isEmpty) ? null : clean,
        })
        .eq('id', r.id);
    r.status = status;
    r.reviewNote = (clean == null || clean.isEmpty) ? null : clean;
  }

  // ---------- Historial ----------

  Future<List<ReportEvent>> events(String reportId) async {
    final rows = await _db
        .from('report_events')
        .select('action, user_id, note, created_at')
        .eq('report_id', reportId)
        .order('created_at', ascending: false)
        .limit(200);
    return rows.map(ReportEvent.fromMap).toList();
  }

  // ---------- Avance por etapas ----------

  Future<List<ProgressItem>> progress(String reportId) async {
    final rows = await _db
        .from('report_progress')
        .select('name, percent, done, total, unit')
        .eq('report_id', reportId)
        .order('sort_order');
    return rows.map(ProgressItem.fromMap).toList();
  }

  /// Etapas de la última jornada de [siteId] (con su avance en 0), para que
  /// un sitio nuevo parta de la lista de uno parecido.
  Future<List<ProgressItem>> stagesOfSite(String siteId) async {
    final last = await _db
        .from('reports')
        .select('id')
        .eq('site_id', siteId)
        .order('jornada', ascending: false)
        .limit(1)
        .maybeSingle();
    if (last == null) return [];
    final items = await progress(last['id'] as String);
    return [for (final i in items) i.copy(keepProgress: false)];
  }

  Future<void> setProgress(String reportId, List<ProgressItem> items) async {
    await _db.from('report_progress').delete().eq('report_id', reportId);
    if (items.isEmpty) return;
    await _db.from('report_progress').insert([
      for (var i = 0; i < items.length; i++)
        {
          'report_id': reportId,
          'sort_order': i,
          'name': items[i].name.trim(),
          'percent': items[i].percent,
          'done': items[i].byQuantity ? items[i].done : null,
          'total': items[i].byQuantity ? items[i].total : null,
          'unit': items[i].byQuantity ? items[i].unit : '',
        },
    ]);
  }

  Future<void> deleteReport(Report r) async {
    final photos = await this.photos(r.id);
    await _db.from('reports').delete().eq('id', r.id);
    for (final p in photos) {
      await _deleteIfUnreferenced(p.storagePath);
    }
    await _db.storage.from(_docBucket).remove([?r.docPath, ?r.pdfPath]);
  }

  Future<List<Employee>> reportStaff(String reportId) async {
    final rows = await _db
        .from('report_staff')
        .select('sort_order, employee:employees(*)')
        .eq('report_id', reportId)
        .order('sort_order');
    return rows
        .map((r) => Employee.fromMap(r['employee'] as Map<String, dynamic>))
        .toList();
  }

  Future<void> setReportStaff(String reportId, List<Employee> staff) async {
    await _db.from('report_staff').delete().eq('report_id', reportId);
    if (staff.isEmpty) return;
    await _db.from('report_staff').insert([
      for (var i = 0; i < staff.length; i++)
        {'report_id': reportId, 'employee_id': staff[i].id, 'sort_order': i},
    ]);
  }

  // ---------- Fotos ----------

  Future<List<ReportPhoto>> photos(String reportId) async {
    final rows = await _db
        .from('report_photos')
        .select()
        .eq('report_id', reportId)
        .order('sort_order')
        .order('created_at');
    return rows.map(ReportPhoto.fromMap).toList();
  }

  Future<ReportPhoto> addPhoto({
    required String reportId,
    required PhotoSection section,
    required XFile file,
    required int sortOrder,
    String caption = '',
  }) async {
    final path = await _uploadImage(
      'reportes/$reportId/${section.value}',
      file,
    );
    final row = await _db
        .from('report_photos')
        .insert({
          'report_id': reportId,
          'section': section.value,
          'caption': caption,
          'sort_order': sortOrder,
          'storage_path': path,
        })
        .select()
        .single();
    return ReportPhoto.fromMap(row);
  }

  Future<void> updatePhotoCaption(ReportPhoto p, String caption) async {
    await _db
        .from('report_photos')
        .update({'caption': caption.trim()})
        .eq('id', p.id);
    p.caption = caption.trim();
  }

  Future<void> reorderPhotos(List<ReportPhoto> ordered) async {
    for (var i = 0; i < ordered.length; i++) {
      if (ordered[i].sortOrder == i) continue;
      ordered[i].sortOrder = i;
      await _db
          .from('report_photos')
          .update({'sort_order': i})
          .eq('id', ordered[i].id);
    }
  }

  Future<void> deletePhoto(ReportPhoto p) async {
    await _db.from('report_photos').delete().eq('id', p.id);
    await _deleteIfUnreferenced(p.storagePath);
  }

  // ---------- Storage ----------

  Future<String> signedUrl(String path) async {
    final cached = _signedUrls[path];
    if (cached != null && cached.$2.isAfter(DateTime.now())) return cached.$1;
    final url = await _db.storage
        .from(_photosBucket)
        .createSignedUrl(path, 3600);
    _signedUrls[path] = (url, DateTime.now().add(const Duration(minutes: 55)));
    return url;
  }

  Future<Uint8List> imageBytes(String path) async {
    return _bytesCache[path] ??= await _db.storage
        .from(_photosBucket)
        .download(path);
  }

  /// Guarda el Word en la nube (reemplaza la versión anterior de la jornada).
  /// Guarda el Word oficial. [manual]: es un Word corregido a mano y subido,
  /// no el que genera la app.
  Future<String> uploadDoc(
    Report r,
    Uint8List bytes, {
    bool manual = false,
  }) async {
    // Storage no acepta tildes en las rutas; el nombre bonito se usa al compartir.
    final path = 'reportes/${r.id}/jornada_${r.jornada}.docx';
    await _db.storage
        .from(_docBucket)
        .uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(contentType: docxMime, upsert: true),
        );
    await _db
        .from('reports')
        .update({'doc_path': path, 'doc_manual': manual})
        .eq('id', r.id);
    r.docPath = path;
    r.docManual = manual;
    return path;
  }

  /// Vuelve a usar el Word que genera la app (deja de valer el corregido a mano).
  Future<void> useGeneratedDoc(Report r, Uint8List generated) =>
      uploadDoc(r, generated);

  /// Guarda el PDF del reporte aprobado junto al Word.
  Future<String> uploadPdf(Report r, Uint8List bytes) async {
    final path = 'reportes/${r.id}/jornada_${r.jornada}.pdf';
    await _db.storage
        .from(_docBucket)
        .uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(
            contentType: 'application/pdf',
            upsert: true,
          ),
        );
    await _db.from('reports').update({'pdf_path': path}).eq('id', r.id);
    r.pdfPath = path;
    return path;
  }

  Future<String> _uploadImage(String prefix, XFile file) async {
    final bytes = await file.readAsBytes();
    final isPng =
        file.name.toLowerCase().endsWith('.png') ||
        file.mimeType == 'image/png';
    final ext = isPng ? 'png' : 'jpg';
    final path = '$prefix/${DateTime.now().microsecondsSinceEpoch}.$ext';
    await _db.storage
        .from(_photosBucket)
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            contentType: isPng ? 'image/png' : 'image/jpeg',
          ),
        );
    _bytesCache[path] = bytes;
    return path;
  }

  /// Los diagramas se comparten entre jornadas (misma ruta), así que solo se
  /// borra el archivo cuando ya ninguna fila lo usa.
  Future<void> _deleteIfUnreferenced(String path) async {
    final photoRefs = await _db
        .from('report_photos')
        .select('id')
        .eq('storage_path', path)
        .limit(1);
    final siteRefs = await _db
        .from('sites')
        .select('id')
        .eq('cover_photo_path', path)
        .limit(1);
    if (photoRefs.isEmpty && siteRefs.isEmpty) {
      await _db.storage.from(_photosBucket).remove([path]);
      _bytesCache.remove(path);
      _signedUrls.remove(path);
    }
  }
}
