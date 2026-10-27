import 'package:flutter/material.dart';

import '../main.dart';
import '../models.dart';
import '../repo.dart';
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
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          if (await editEmployee(context)) _reload();
        },
        child: const Icon(Icons.person_add),
      ),
      body: FutureBuilder<List<Employee>>(
        future: _future,
        builder: (context, snap) {
          if (!snap.hasData) {
            return snap.hasError
                ? Center(child: Text('Error: ${snap.error}'))
                : const Center(child: CircularProgressIndicator());
          }
          final items = snap.data!
              .where((e) => matchesQuery(_query, employeeSearchFields(e)))
              .toList();
          return ListView(
            padding: const EdgeInsets.only(bottom: 88),
            children: [
              if (items.isEmpty && _query.isNotEmpty) noResults(_query),
              for (final e in items)
                ListTile(
                  title: Text(
                    e.fullName,
                    style: e.active
                        ? null
                        : const TextStyle(color: Colors.grey),
                  ),
                  subtitle: Text(
                    '${e.rut} · ${e.position}'
                    '${e.active ? '' : ' · inactivo'}',
                  ),
                  // Editar o desactivar personal es solo para administradores.
                  onTap: !Repo.instance.isAdmin
                      ? null
                      : () async {
                          if (await editEmployee(context, e)) _reload();
                        },
                ),
            ],
          );
        },
      ),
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

  final saved = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text(e == null ? 'Nuevo trabajador' : 'Editar trabajador'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Nombre completo',
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Obligatorio' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: rut,
                  decoration: const InputDecoration(
                    labelText: 'RUT (12.345.678-9)',
                  ),
                  validator: (v) => isValidRut(v ?? '') ? null : 'RUT inválido',
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: cargos.contains(position)
                      ? position
                      : cargos.first,
                  decoration: const InputDecoration(labelText: 'Cargo'),
                  items: [
                    for (final c in cargos)
                      DropdownMenuItem(value: c, child: Text(c)),
                  ],
                  onChanged: (v) => position = v!,
                ),
                if (e != null)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Activo'),
                    value: active,
                    onChanged: (v) => setState(() => active = v),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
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
            child: const Text('Guardar'),
          ),
        ],
      ),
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
