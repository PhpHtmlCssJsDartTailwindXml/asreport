import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../main.dart';
import '../models.dart';
import '../repo.dart';
import 'change_password_screen.dart';
import 'employees_screen.dart';
import 'report_editor_screen.dart';
import 'site_reports_screen.dart';
import 'sites_screen.dart';
import 'users_screen.dart';
import 'widgets.dart';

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

  void _open(Widget screen) {
    Navigator.pop(context);
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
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

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('dd-MM-yyyy');
    return Scaffold(
      appBar: AppBar(title: const Text('Reportes de jornada')),
      drawer: Drawer(
        child: ListView(
          children: [
            DrawerHeader(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Image.asset('assets/logo.png', height: 40),
                  const SizedBox(height: 8),
                  Text(
                    _repo.me?.displayName ?? '',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    '${_repo.me?.email ?? ''} · ${_repo.me?.roleLabel ?? ''}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.folder_shared),
              title: const Text('Reportes por sitio'),
              onTap: () => _open(const SitesReportsScreen()),
            ),
            ListTile(
              leading: const Icon(Icons.location_city),
              title: const Text('Sitios'),
              onTap: () => _open(const SitesScreen()),
            ),
            ListTile(
              leading: const Icon(Icons.badge),
              title: const Text('Personal'),
              onTap: () => _open(const EmployeesScreen()),
            ),
            if (_repo.isAdmin)
              ListTile(
                leading: const Icon(Icons.manage_accounts),
                title: const Text('Usuarios'),
                onTap: () => _open(const UsersScreen()),
              ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.key),
              title: const Text('Cambiar contraseña'),
              onTap: () => _open(const ChangePasswordScreen()),
            ),
            ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('Cerrar sesión'),
              onTap: _repo.signOut,
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _newReport,
        icon: const Icon(Icons.add),
        label: const Text('Nueva jornada'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: SearchField(
              hint: 'Buscar sitio, cliente, supervisor, jornada…',
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  FilterChip(
                    label: const Text('Solo míos'),
                    selected: _onlyMine,
                    onSelected: (v) => setState(() => _onlyMine = v),
                  ),
                  const SizedBox(width: 12),
                  for (final (value, label) in const [
                    ('borrador', 'Borrador'),
                    ('revision', 'En revisión'),
                    ('aprobado', 'Aprobado'),
                    ('enviado', 'Enviado'),
                  ]) ...[
                    ChoiceChip(
                      label: Text(label),
                      selected: _status == value,
                      onSelected: (v) =>
                          setState(() => _status = v ? value : null),
                    ),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Report>>(
              future: _future,
              builder: (context, snap) {
                if (snap.hasError) {
                  return Center(child: Text('Error: ${snap.error}'));
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final items = snap.data!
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
                    .where((r) => !_onlyMine || r.createdBy == _repo.myId)
                    .where((r) => _status == null || r.status == _status)
                    .toList();
                if (items.isEmpty) {
                  return Center(
                    child: Text(
                      _onlyMine || _status != null || _query.isNotEmpty
                          ? 'Ningún reporte coincide con el filtro'
                          : 'Sin reportes. Crea una nueva jornada con +',
                    ),
                  );
                }
                return RefreshIndicator(
                  onRefresh: () async => _reload(),
                  child: ListView.separated(
                    padding: const EdgeInsets.only(bottom: 88),
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final r = items[i];
                      return ListTile(
                        title: Text('${r.site.title} · Jornada ${r.jornada}'),
                        subtitle: Text(
                          [
                            fmt.format(r.startAt),
                            r.site.client,
                            if (_names[r.createdBy] != null)
                              _names[r.createdBy]!,
                          ].join(' · '),
                        ),
                        trailing: Chip(
                          label: Text(r.statusLabel),
                          backgroundColor: switch (r.status) {
                            'enviado' => Colors.green.shade100,
                            'aprobado' => Colors.teal.shade100,
                            'revision' => Colors.blue.shade100,
                            _ => Colors.amber.shade100,
                          },
                          visualDensity: VisualDensity.compact,
                        ),
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  ReportEditorScreen(reportId: r.id),
                            ),
                          );
                          _reload();
                        },
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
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
            maxHeight: MediaQuery.of(context).size.height * .75,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: '¿En qué sitio trabajaron?',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (v) => setState(() => _q = v),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final s in items)
                      ListTile(
                        title: Text(s.title),
                        subtitle: Text(s.address),
                        onTap: () => Navigator.pop(context, s),
                      ),
                    ListTile(
                      leading: const Icon(Icons.add),
                      title: const Text('Agregar sitio nuevo'),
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
