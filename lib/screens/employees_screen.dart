import 'package:flutter/material.dart';

import '../main.dart';
import '../models.dart';
import '../repo.dart';
import '../theme.dart';
import 'widgets.dart';

// Sin especialidad: RF / OO.EE se elige por jornada y va solo en la portada.
const cargos = ['Supervisor', 'Técnico', 'Ayudante', 'Prevencionista'];

/// Orden en la nómina: supervisores primero, luego técnicos y el resto.
int cargoRank(String position) {
  final i = cargos.indexOf(position);
  return i < 0 ? cargos.length : i;
}

class EmployeesScreen extends StatefulWidget {
  const EmployeesScreen({super.key});

  @override
  State<EmployeesScreen> createState() => _EmployeesScreenState();
}

class _EmployeesScreenState extends State<EmployeesScreen> {
  late Future<List<Employee>> _future = Repo.instance.employees();

  String _query = '';

  void _reload() => setState(() => _future = Repo.instance.employees());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Personal'),
        bottom: searchBarBottom(
          hint: 'Buscar nombre, RUT o cargo…',
          onChanged: (v) => setState(() => _query = v),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          if (await editEmployee(context)) _reload();
        },
        icon: const Icon(Icons.person_add_alt_1_outlined),
        label: const Text('Nuevo trabajador'),
      ),
      body: FutureBuilder<List<Employee>>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) {
            return ErrorState(error: snap.error, onRetry: _reload);
          }
          if (!snap.hasData) return const LoadingView();
          final items = snap.data!
              .where((e) => matchesQuery(_query, employeeSearchFields(e)))
              .toList();
          if (items.isEmpty) {
            return _query.isNotEmpty
                ? noResults(_query)
                : const EmptyState(
                    icon: Icons.badge_outlined,
                    title: 'Sin personal registrado',
                    message: 'Agrega a los trabajadores que van a terreno.',
                  );
          }
          final active = items.where((e) => e.active).length;
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                16,
                4,
                16,
                96 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                SectionLabel(
                  '$active activo${active == 1 ? '' : 's'} · '
                  '${items.length - active} inactivo'
                  '${items.length - active == 1 ? '' : 's'}',
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                ),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (final (i, e) in items.indexed) ...[
                        if (i > 0) const Divider(indent: 72),
                        _EmployeeTile(
                          employee: e,
                          // Editar o desactivar personal es solo para administradores.
                          onTap: !Repo.instance.isAdmin
                              ? null
                              : () async {
                                  if (await editEmployee(context, e)) {
                                    _reload();
                                  }
                                },
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _EmployeeTile extends StatelessWidget {
  const _EmployeeTile({required this.employee, this.onTap});
  final Employee employee;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final e = employee;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: InitialsAvatar(
        name: e.fullName,
        color: e.active ? AppColors.primary : AppColors.textMuted,
        background: e.active ? AppColors.primaryLight : AppColors.background,
      ),
      title: Text(
        e.fullName,
        style: TextStyle(
          fontWeight: FontWeight.w600,
          color: e.active ? null : AppColors.textMuted,
        ),
      ),
      subtitle: Text('RUT ${e.rut}'),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: e.active ? AppColors.primaryLight : AppColors.background,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              e.position,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: e.active ? AppColors.primary : AppColors.textMuted,
              ),
            ),
          ),
          if (!e.active) ...[
            const SizedBox(height: 4),
            const Text(
              'Inactivo',
              style: TextStyle(fontSize: 11, color: AppColors.danger),
            ),
          ],
        ],
      ),
      onTap: onTap,
    );
  }
}

/// Formulario de trabajador. Devuelve true si se guardó.
Future<bool> editEmployee(BuildContext context, [Employee? e]) async {
  final name = TextEditingController(text: e?.fullName);
  final rut = TextEditingController(text: e?.rut);
  var position = e?.position ?? 'Técnico';
  var active = e?.active ?? true;
  final formKey = GlobalKey<FormState>();

  final saved = await openFormPage<bool>(
    context,
    (ctx) => FormPage(
      title: e == null ? 'Nuevo trabajador' : 'Editar trabajador',
      subtitle: e == null
          ? 'Quedará disponible para las nóminas de jornada'
          : e.fullName,
      icon: Icons.badge_outlined,
      formKey: formKey,
      saveLabel: e == null ? 'Agregar trabajador' : 'Guardar cambios',
      onSave: () async {
        try {
          await Repo.instance.saveEmployee(
            id: e?.id,
            fullName: name.text,
            rut: formatRut(rut.text),
            position: position,
            active: active,
          );
          if (ctx.mounted) Navigator.pop(ctx, true);
        } catch (err) {
          if (ctx.mounted) showError(ctx, err);
        }
      },
      children: [
        FormSection(
          title: 'Datos personales',
          icon: Icons.person_outline,
          children: [
            TextFormField(
              controller: name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Nombre completo',
                prefixIcon: Icon(Icons.person_outline),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Obligatorio' : null,
            ),
            TextFormField(
              controller: rut,
              decoration: const InputDecoration(
                labelText: 'RUT',
                hintText: '12.345.678-9',
                prefixIcon: Icon(Icons.badge_outlined),
              ),
              validator: (v) => isValidRut(v ?? '') ? null : 'RUT inválido',
            ),
          ],
        ),
        FormSection(
          title: 'Cargo',
          subtitle: 'Supervisores aparecen primero en la nómina',
          icon: Icons.work_outline,
          children: [
            StatefulBuilder(
              builder: (ctx, setState) => Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in cargos)
                    ChoiceChip(
                      label: Text(c),
                      selected: position == c,
                      showCheckmark: false,
                      labelStyle: TextStyle(
                        color: position == c
                            ? Colors.white
                            : AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                      onSelected: (_) => setState(() => position = c),
                    ),
                ],
              ),
            ),
          ],
        ),
        if (e != null)
          FormSection(
            title: 'Estado',
            icon: Icons.toggle_on_outlined,
            children: [
              StatefulBuilder(
                builder: (ctx, setState) => SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Trabajador activo'),
                  subtitle: const Text(
                    'Los inactivos no aparecen al armar la nómina',
                  ),
                  value: active,
                  onChanged: (v) => setState(() => active = v),
                ),
              ),
            ],
          ),
      ],
    ),
  );
  return saved ?? false;
}

/// Campos por los que se busca a un trabajador. El RUT va también sin
/// puntos ni guion, para encontrarlo escriba como lo escriba.
List<String> employeeSearchFields(Employee e) => [
  e.fullName,
  e.rut,
  _cleanRut(e.rut),
  e.position,
  if (!e.active) 'inactivo',
];

String _cleanRut(String rut) =>
    rut.replaceAll(RegExp(r'[^0-9kK]'), '').toUpperCase();

/// Valida el dígito verificador (módulo 11).
bool isValidRut(String rut) {
  final c = _cleanRut(rut);
  if (c.length < 2) return false;
  final body = c.substring(0, c.length - 1);
  final dv = c[c.length - 1];
  if (int.tryParse(body) == null) return false;
  var sum = 0, mul = 2;
  for (var i = body.length - 1; i >= 0; i--) {
    sum += int.parse(body[i]) * mul;
    mul = mul == 7 ? 2 : mul + 1;
  }
  final r = 11 - (sum % 11);
  final expected = r == 11
      ? '0'
      : r == 10
      ? 'K'
      : '$r';
  return dv == expected;
}

/// "164739708" -> "16.473.970-8"
String formatRut(String rut) {
  final c = _cleanRut(rut);
  final body = c.substring(0, c.length - 1);
  final dv = c[c.length - 1];
  final buf = StringBuffer();
  for (var i = 0; i < body.length; i++) {
    if (i > 0 && (body.length - i) % 3 == 0) buf.write('.');
    buf.write(body[i]);
  }
  return '$buf-$dv';
}
