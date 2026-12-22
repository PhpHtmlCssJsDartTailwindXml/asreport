import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../main.dart';
import '../models.dart';
import '../repo.dart';
import '../theme.dart';
import 'change_password_screen.dart';
import 'report_editor_screen.dart';
import 'sites_screen.dart';
import 'widgets.dart';

const _statuses = [
  ('borrador', 'Borrador'),
  ('revision', 'En revisión'),
  ('aprobado', 'Aprobado'),
  ('enviado', 'Enviado'),
];

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _repo = Repo.instance;
  late Future<List<Report>> _future = _repo.reports();
  String _query = '';
  bool _onlyMine = false;
  String? _status; // null = todos
  String? _specialty; // null = todas
  // Nombres de los autores para mostrar quién hizo cada reporte.
  Map<String, String> _names = {};

  @override
  void initState() {
    super.initState();
    _loadNames();
  }

  Future<void> _loadNames() async {
    try {
      final users = await _repo.profiles();
      if (mounted) {
        setState(() => _names = {for (final u in users) u.id: u.displayName});
      }
    } catch (_) {
      // Solo es informativo; la lista funciona sin nombres.
    }
  }

  void _reload() => setState(() => _future = _repo.reports());

  /// Hoja con la cuenta del usuario: perfil, contraseña y salir.
  void _account() {
    final me = _repo.me;
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  InitialsAvatar(
                    name: me?.displayName ?? '',
                    size: 52,
                    color: Colors.white,
                    background: AppColors.primary,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          me?.displayName ?? '',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -.2,
                          ),
                        ),
                        Text(
                          '${me?.email ?? ''} · ${me?.roleLabel ?? ''}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(
                        Icons.key_outlined,
                        color: AppColors.primary,
                      ),
                      title: const Text('Cambiar contraseña'),
                      trailing: const Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.textMuted,
                      ),
                      onTap: () {
                        Navigator.pop(ctx);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const ChangePasswordScreen(),
                          ),
                        );
                      },
                    ),
                    const Divider(indent: 56),
                    ListTile(
                      leading: const Icon(
                        Icons.logout_rounded,
                        color: AppColors.danger,
                      ),
                      title: const Text(
                        'Cerrar sesión',
                        style: TextStyle(color: AppColors.danger),
                      ),
                      onTap: () {
                        Navigator.pop(ctx);
                        _repo.signOut();
                      },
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

  Future<void> _newReport() async {
    final sites = await _repo.sites();
    if (!mounted) return;
    final site = await showModalBottomSheet<Site>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _SitePicker(sites: sites),
    );
    if (site == null || !mounted) return;
    try {
      final report = await _repo.createNextJornada(site);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ReportEditorScreen(reportId: report.id),
        ),
      );
      _reload();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _openReport(Report r) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ReportEditorScreen(reportId: r.id)),
    );
    _reload();
  }

  String get _greeting {
    final h = DateTime.now().hour;
    final first = (_repo.me?.displayName ?? '').split(' ').first;
    final hello = h < 12
        ? 'Buenos días'
        : h < 20
        ? 'Buenas tardes'
        : 'Buenas noches';
    return first.isEmpty || first.contains('@') ? hello : '$hello, $first';
  }

  /// Lo que espera una acción del usuario: sus jornadas devueltas para
  /// corregir y, si es administrador, las que están en revisión.
  List<Report> _pending(List<Report> all) => all
      .where(
        (r) =>
            (_repo.isAdmin && r.enRevision) ||
            (r.status == 'borrador' &&
                r.reviewNote != null &&
                r.createdBy == _repo.myId),
      )
      .toList();

  Future<void> _showPending(List<Report> pending) async {
    final report = await showModalBottomSheet<Report>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * .7,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SheetHeader(
                title: 'Pendientes',
                subtitle: pending.isEmpty
                    ? 'No tienes nada pendiente.'
                    : 'Jornadas que esperan una acción tuya',
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 12),
                  children: [
                    for (final r in pending)
                      SheetOption(
                        icon: StatusStyle.of(r.status).icon,
                        color: StatusStyle.of(r.status).color,
                        background: StatusStyle.of(r.status).background,
                        title: '${r.site.name} · Jornada ${r.jornada}',
                        subtitle: r.enRevision
                            ? 'Espera tu revisión'
                            : 'Por corregir: ${r.reviewNote}',
                        onTap: () => Navigator.pop(ctx, r),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (report != null && mounted) await _openReport(report);
  }

  /// Hoja de filtros: estado y especialidad.
  void _showFilters() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          void update(VoidCallback change) {
            setState(change);
            setSheet(() {});
          }

          Widget chip(String label, bool selected, VoidCallback change) =>
              ChoiceChip(
                label: Text(label),
                labelStyle: TextStyle(
                  fontFamily: 'Poppins',
                  fontWeight: FontWeight.w500,
                  color: selected ? Colors.white : AppColors.textPrimary,
                ),
                showCheckmark: false,
                selected: selected,
                onSelected: (_) => update(change),
              );

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SheetHeader(title: 'Filtrar jornadas'),
                  const SectionLabel(
                    'Estado',
                    padding: EdgeInsets.fromLTRB(20, 4, 20, 8),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        chip('Todos', _status == null, () => _status = null),
                        for (final (value, label) in _statuses)
                          chip(label, _status == value, () => _status = value),
                      ],
                    ),
                  ),
                  const SectionLabel(
                    'Especialidad',
                    padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        chip(
                          'Todas',
                          _specialty == null,
                          () => _specialty = null,
                        ),
                        for (final s in const ['RF', 'OO.EE'])
                          chip(s, _specialty == s, () => _specialty = s),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => update(() {
                              _status = null;
                              _specialty = null;
                            }),
                            child: const Text('Limpiar'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('Listo'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// "Hoy · vie 4 dic", "Ayer · jue 3 dic" o solo la fecha.
  String _dayLabel(DateTime d) {
    final now = DateTime.now();
    // Se compara en UTC para que un cambio de hora no altere los días.
    final days = DateTime.utc(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime.utc(d.year, d.month, d.day)).inDays;
    final date = DateFormat(
      d.year == now.year ? 'EEE d MMM' : 'EEE d MMM y',
      'es_CL',
    ).format(d).replaceAll('.', '').replaceAll(',', '');
    return switch (days) {
      0 => 'Hoy · $date',
      1 => 'Ayer · $date',
      _ => '${date[0].toUpperCase()}${date.substring(1)}',
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _newReport,
        icon: const Icon(Icons.add),
        label: const Text('Nueva jornada'),
      ),
      body: SafeArea(
        bottom: false,
        child: FutureBuilder<List<Report>>(
          future: _future,
          builder: (context, snap) {
            final all = snap.data ?? const <Report>[];
            return Column(
              children: [
                _topBar(_pending(all)),
                Expanded(
                  child: snap.hasError
                      ? ErrorState(error: snap.error, onRetry: _reload)
                      : !snap.hasData
                      ? const LoadingView()
                      : _content(all),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Encabezado blanco fijo: logo, pendientes, cuenta, saludo y buscador.
  Widget _topBar(List<Report> pending) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Image.asset('assets/logo_transparente.png', height: 30),
              const Spacer(),
              SquareIconButton(
                icon: Icons.notifications_none_rounded,
                tooltip: 'Pendientes',
                dot: pending.isNotEmpty,
                onTap: () => _showPending(pending),
              ),
              const SizedBox(width: 10),
              Tooltip(
                message: 'Mi cuenta',
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppRadius.button),
                  onTap: _account,
                  child: InitialsAvatar(
                    name: _repo.me?.displayName ?? '',
                    size: 44,
                    color: Colors.white,
                    background: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            DateFormat(
              "EEEE d 'de' MMMM",
              'es_CL',
            ).format(DateTime.now()).toUpperCase(),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: .8,
              color: AppColors.textSecondary,
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  _greeting,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.4,
                    height: 1.3,
                  ),
                ),
              ),
              if (_repo.me != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    _repo.me!.roleLabel,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SearchField(
                  hint: 'Buscar sitio, cliente, jornada…',
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              const SizedBox(width: 10),
              SquareIconButton(
                icon: Icons.tune_rounded,
                tooltip: 'Filtrar',
                size: 48,
                dot: _status != null || _specialty != null,
                onTap: _showFilters,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _content(List<Report> all) {
    final mine = all
        .where((r) => !_onlyMine || r.createdBy == _repo.myId)
        .toList();
    final items = mine
        .where(
          (r) => matchesQuery(_query, [
            r.site.title,
            r.site.client,
            r.site.city,
            r.site.address,
            'jornada ${r.jornada}',
            r.statusLabel,
            r.specialty,
            _names[r.createdBy] ?? '',
            DateFormat('dd-MM-yyyy').format(r.startAt),
          ]),
        )
        .where((r) => _status == null || r.status == _status)
        .where((r) => _specialty == null || r.specialty == _specialty)
        .toList();
    final filtered =
        _onlyMine ||
        _status != null ||
        _specialty != null ||
        _query.isNotEmpty;

    // Filas de la lista: un título por día (String) y sus jornadas (Report).
    final rows = <Object>[];
    String? lastDay;
    for (final r in items) {
      final day = _dayLabel(r.startAt);
      if (day != lastDay) rows.add(lastDay = day);
      rows.add(r);
    }

    return RefreshIndicator(
      onRefresh: () async => _reload(),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(child: _header(mine, items.length)),
          if (items.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: filtered
                  ? const EmptyState(
                      icon: Icons.filter_alt_off_outlined,
                      title: 'Sin coincidencias',
                      message:
                          'Ningún reporte coincide con el filtro aplicado.',
                    )
                  : const EmptyState(
                      icon: Icons.assignment_outlined,
                      title: 'Aún no hay reportes',
                      message: 'Crea el primero con el botón "Nueva jornada".',
                    ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 96),
              sliver: SliverList.builder(
                itemCount: rows.length,
                itemBuilder: (context, i) => switch (rows[i]) {
                  final Report r => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: ReportCard(
                      report: r,
                      author: _names[r.createdBy],
                      onTap: () => _openReport(r),
                    ),
                  ),
                  final row => SectionLabel(
                    '$row',
                    padding: const EdgeInsets.fromLTRB(0, 8, 0, 8),
                  ),
                },
              ),
            ),
        ],
      ),
    );
  }

  /// Panel de resumen por estado y filtro "solo míos".
  Widget _header(List<Report> reports, int shown) {
    int count(String s) => reports.where((r) => r.status == s).length;
    final total = reports.length;
    final sent = count('enviado');
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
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
                              'RESUMEN DE JORNADAS',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                letterSpacing: .8,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            Text(
                              total == 0
                                  ? 'Sin jornadas'
                                  : '${(sent * 100 / total).round()} % enviadas al cliente',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '$total',
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          height: 1.1,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Distribución por estado en una sola barra.
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: SizedBox(
                      height: 8,
                      child: total == 0
                          ? const ColoredBox(color: AppColors.background)
                          : Row(
                              children: [
                                for (final (value, _) in _statuses)
                                  if (count(value) > 0)
                                    Expanded(
                                      flex: count(value),
                                      child: ColoredBox(
                                        color: StatusStyle.of(value).color,
                                      ),
                                    ),
                              ],
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      for (final (i, (value, label)) in _statuses.indexed) ...[
                        if (i > 0) const SizedBox(width: 6),
                        Expanded(
                          child: _StatTile(
                            status: value,
                            label: label,
                            count: count(value),
                            selected: _status == value,
                            onTap: () => setState(
                              () => _status = _status == value ? null : value,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: 'Jornadas recientes',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                    children: [
                      TextSpan(
                        text: ' · $shown',
                        style: const TextStyle(
                          fontWeight: FontWeight.w500,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              _MineSwitch(
                value: _onlyMine,
                onChanged: (v) => setState(() => _onlyMine = v),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Interruptor "Solo míos" dentro de una cápsula blanca.
class _MineSwitch extends StatelessWidget {
  const _MineSwitch({required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Material(
        color: AppColors.surface,
        shape: const StadiumBorder(side: BorderSide(color: AppColors.border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onChanged(!value),
          child: Padding(
            padding: const EdgeInsets.only(left: 14, right: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Solo míos',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  height: 36,
                  width: 40,
                  child: FittedBox(
                    child: Switch(
                      value: value,
                      onChanged: onChanged,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      thumbColor: const WidgetStatePropertyAll(Colors.white),
                      trackColor: WidgetStateProperty.resolveWith(
                        (s) => s.contains(WidgetState.selected)
                            ? AppColors.primary
                            : const Color(0xFFCBD5E1),
                      ),
                      trackOutlineColor: const WidgetStatePropertyAll(
                        Colors.transparent,
                      ),
                      // Mismo tamaño de círculo encendido y apagado.
                      thumbIcon: const WidgetStatePropertyAll(
                        Icon(Icons.circle, color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Indicador de un estado dentro del panel: cantidad y nombre. Al tocarlo
/// filtra la lista.
class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.status,
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });
  final String status;
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final st = StatusStyle.of(status);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? st.background : AppColors.background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: selected ? st.color : Colors.transparent),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(9, 7, 9, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '$count',
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                        ),
                      ),
                    ),
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: st.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                      color: selected ? st.text : AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tarjeta de un reporte: sitio, estado y, en el pie, autor, horario y
/// especialidad.
class ReportCard extends StatelessWidget {
  const ReportCard({
    super.key,
    required this.report,
    this.author,
    required this.onTap,
  });
  final Report report;
  final String? author;
  final VoidCallback onTap;

  static final _time = DateFormat('HH:mm');

  @override
  Widget build(BuildContext context) {
    final r = report;
    const meta = TextStyle(fontSize: 12, color: AppColors.textSecondary);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  Flexible(child: CodeChip(r.site.code)),
                                  const SizedBox(width: 8),
                                  Text('Jornada ${r.jornada}', style: meta),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            StatusBadge(status: r.status, label: r.statusLabel),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          r.site.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            height: 1.3,
                          ),
                        ),
                        if (r.site.client.isNotEmpty)
                          Text(
                            r.site.client,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: meta,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.textMuted,
                  ),
                ],
              ),
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 9),
              child: Row(
                children: [
                  if (author != null) ...[
                    InitialsAvatar(
                      name: author!,
                      size: 20,
                      color: AppColors.textSecondary,
                      background: AppColors.border,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        author!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: meta,
                      ),
                    ),
                  ] else
                    const Spacer(),
                  const Icon(
                    Icons.schedule_rounded,
                    size: 14,
                    color: AppColors.textMuted,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${_time.format(r.startAt)}–${_time.format(r.endAt)}',
                    style: meta,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    r.specialty,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}


class _SitePicker extends StatefulWidget {
  const _SitePicker({required this.sites});
  final List<Site> sites;

  @override
  State<_SitePicker> createState() => _SitePickerState();
}

class _SitePickerState extends State<_SitePicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final items = widget.sites
        .where((s) => matchesQuery(_q, [s.title, s.address, s.city, s.client]))
        .toList();
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * .8,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SheetHeader(
                title: 'Nueva jornada',
                subtitle: '¿En qué sitio trabajaron hoy?',
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: SearchField(
                  hint: 'Buscar código, nombre o ciudad…',
                  autofocus: true,
                  onChanged: (v) => setState(() => _q = v),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 12),
                  children: [
                    for (final s in items)
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20,
                        ),
                        leading: const IconTile(
                          icon: Icons.location_on_outlined,
                        ),
                        title: Text(
                          s.title,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          [
                            s.address,
                            s.city,
                          ].where((t) => t.isNotEmpty).join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.pop(context, s),
                      ),
                    if (items.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(20),
                        child: Text(
                          'Ningún sitio coincide. Puedes agregarlo abajo.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      ),
                    const Divider(indent: 20, endIndent: 20),
                    SheetOption(
                      icon: Icons.add_location_alt_outlined,
                      title: 'Agregar sitio nuevo',
                      subtitle: 'Si el sitio no está en la lista',
                      onTap: () async {
                        final site = await editSite(context);
                        if (site != null && context.mounted) {
                          Navigator.pop(context, site);
                        }
                      },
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
