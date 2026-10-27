class Site {
  final String id;
  final String code;
  final String name;
  final String address;
  final String city;
  final String client;
  final String? coverPhotoPath;

  Site({
    required this.id,
    required this.code,
    required this.name,
    required this.address,
    required this.city,
    required this.client,
    this.coverPhotoPath,
  });

  factory Site.fromMap(Map<String, dynamic> m) => Site(
    id: m['id'],
    code: m['code'],
    name: m['name'],
    address: m['address'] ?? '',
    city: m['city'] ?? '',
    client: m['client'] ?? '',
    coverPhotoPath: m['cover_photo_path'],
  );

  String get title => '$code $name';
}

class Employee {
  final String id;
  final String fullName;
  final String rut;
  final String position;
  final bool active;

  Employee({
    required this.id,
    required this.fullName,
    required this.rut,
    required this.position,
    this.active = true,
  });

  factory Employee.fromMap(Map<String, dynamic> m) => Employee(
    id: m['id'],
    fullName: m['full_name'],
    rut: m['rut'],
    position: m['position'] ?? '',
    active: m['active'] ?? true,
  );
}

enum PhotoSection {
  avance('avance', 'Fotografías de Avances'),
  diagrama('diagrama', 'Diagrama Unilineal de Avances'),
  documentacion('documentacion', 'Documentación Diaria'),
  personal('personal', 'Personal en Terreno');

  const PhotoSection(this.value, this.label);
  final String value;
  final String label;

  static PhotoSection parse(String v) =>
      PhotoSection.values.firstWhere((s) => s.value == v);

  /// Pies de foto sugeridos para agilizar el llenado.
  List<String> get suggestedCaptions => switch (this) {
    PhotoSection.documentacion => [
      'Charla Diaria',
      'AST',
      'Check list EPP',
      'Pendón en área de trabajo',
    ],
    PhotoSection.personal => ['Supervisor', 'Técnicos'],
    _ => const [],
  };
}

class ReportPhoto {
  final String id;
  final String reportId;
  final PhotoSection section;
  String caption;
  int sortOrder;
  final String storagePath;

  ReportPhoto({
    required this.id,
    required this.reportId,
    required this.section,
    required this.caption,
    required this.sortOrder,
    required this.storagePath,
  });

  factory ReportPhoto.fromMap(Map<String, dynamic> m) => ReportPhoto(
    id: m['id'],
    reportId: m['report_id'],
    section: PhotoSection.parse(m['section']),
    caption: m['caption'] ?? '',
    sortOrder: m['sort_order'] ?? 0,
    storagePath: m['storage_path'],
  );
}

class Report {
  final String id;
  final Site site;
  final int jornada;
  String version;
  String specialty; // 'RF' u 'OO.EE'; solo va en la portada
  DateTime startAt;
  DateTime endAt;
  String description;
  String observations;
  int? progress;
  String status;
  String? docPath;
  String? pdfPath;
  final DateTime? approvedAt;
  final DateTime? sentAt;
  final String? createdBy;
  final DateTime updatedAt;

  Report({
    required this.id,
    required this.site,
    required this.jornada,
    required this.version,
    this.specialty = 'RF',
    required this.startAt,
    required this.endAt,
    required this.description,
    required this.observations,
    required this.progress,
    required this.status,
    required this.docPath,
    this.pdfPath,
    this.approvedAt,
    this.sentAt,
    this.createdBy,
    required this.updatedAt,
  });

  factory Report.fromMap(Map<String, dynamic> m) => Report(
    id: m['id'],
    site: Site.fromMap(m['site']),
    jornada: m['jornada'],
    version: m['version'] ?? '1.0',
    specialty: m['specialty'] ?? 'RF',
    startAt: DateTime.parse(m['start_at']).toLocal(),
    endAt: DateTime.parse(m['end_at']).toLocal(),
    description: m['description'] ?? '',
    observations: m['observations'] ?? '',
    progress: m['progress'],
    status: m['status'],
    docPath: m['doc_path'],
    pdfPath: m['pdf_path'],
    approvedAt: m['approved_at'] == null
        ? null
        : DateTime.parse(m['approved_at']).toLocal(),
    sentAt: m['sent_at'] == null
        ? null
        : DateTime.parse(m['sent_at']).toLocal(),
    createdBy: m['created_by'],
    updatedAt: DateTime.parse(m['updated_at']).toLocal(),
  );

  bool get enRevision => status == 'revision';
  bool get aprobado => status == 'aprobado';
  bool get enviado => status == 'enviado';

  /// Aprobado o enviado: ya no lo modifica un supervisor y se puede exportar a PDF.
  bool get locked => aprobado || enviado;

  String get statusLabel => switch (status) {
    'revision' => 'En revisión',
    'aprobado' => 'Aprobado',
    'enviado' => 'Enviado',
    _ => 'Borrador',
  };
}

class UserProfile {
  final String id;
  final String email;
  final String fullName;
  final String role;
  final bool active;
  final bool mustChangePassword;

  UserProfile({
    required this.id,
    required this.email,
    required this.fullName,
    required this.role,
    required this.active,
    required this.mustChangePassword,
  });

  factory UserProfile.fromMap(Map<String, dynamic> m) => UserProfile(
    id: m['id'],
    email: m['email'],
    fullName: m['full_name'] ?? '',
    role: m['role'],
    active: m['active'] ?? true,
    mustChangePassword: m['must_change_password'] ?? false,
  );

  bool get isAdmin => role == 'admin';
  String get displayName => fullName.isEmpty ? email : fullName;
  String get roleLabel => isAdmin ? 'Administrador' : 'Supervisor';
}

/// Una etapa de la tabla "Porcentaje de Avances" (Visita Inicial, BBU, ...).
class ProgressItem {
  String name;
  int percent;

  ProgressItem({required this.name, this.percent = 0});

  factory ProgressItem.fromMap(Map<String, dynamic> m) =>
      ProgressItem(name: m['name'], percent: m['percent'] ?? 0);
}

/// Etapas con que parte un sitio nuevo; luego cada jornada copia las de la anterior.
const defaultProgressStages = [
  'Visita Inicial',
  'Instalación de BBU',
  'Canalizaciones para cableado (EPC/BPC)',
  'Instalación de Antenas',
  'Instalación de RRU',
  'Tendido de líneas de coaxial',
  'Conectorización',
  'Instalación elementos pasivos',
  'Mediciones de Líneas',
  'Fibra óptica',
  'Energización de equipos',
  'Aterramientos',
  'Integración',
  'Activación',
];

/// Cuántos reportes tiene un sitio y cuándo se envió el último.
class SiteSummary {
  int total = 0;
  int sent = 0;
  DateTime? lastSent;
}
