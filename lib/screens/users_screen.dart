import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../main.dart';
import '../models.dart';
import '../repo.dart';
import 'widgets.dart';

const dominioEmpresa = '@actionsoluciones.cl';

/// Gestión de cuentas (solo administradores). Las operaciones pasan por la
/// función admin-users de Supabase, que vuelve a validar que seas admin.
class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  final _repo = Repo.instance;
  late Future<List<UserProfile>> _future = _repo.profiles();

  String _query = '';

  void _reload() => setState(() => _future = _repo.profiles());

  Future<void> _run(Future<void> Function() action, String done) async {
    try {
      await action();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
      _reload();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _create() async {
    final result = await showDialog<_NewUser>(
      context: context,
      builder: (_) => const _NewUserDialog(),
    );
    if (result == null || !mounted) return;
    try {
      await _repo.createUser(
        email: result.email,
        fullName: result.fullName,
        role: result.role,
        password: result.password,
        signoff: result.signoff,
      );
      _reload();
      if (mounted) {
        await _showCredentials(
          result.email,
          result.password,
          title: 'Usuario creado',
        );
      }
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _showCredentials(
    String email,
    String password, {
    required String title,
  }) {
    final text =
        'Reportes de Terreno\nCorreo: $email\n'
        'Contraseña temporal: $password\n'
        'Al entrar te pedirá cambiarla.';
    return showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Envíale estos datos a la persona. La contraseña no '
              'se vuelve a mostrar.',
            ),
            const SizedBox(height: 12),
            SelectableText(
              'Correo: $email\nContraseña: $password',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.copy),
            label: const Text('Copiar'),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: text));
              if (ctx.mounted) {
                ScaffoldMessenger.of(
                  ctx,
                ).showSnackBar(const SnackBar(content: Text('Copiado')));
              }
            },
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Listo'),
          ),
        ],
      ),
    );
  }

  Future<void> _actions(UserProfile u) async {
    final isMe = u.id == _repo.myId;
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              title: Text(u.displayName),
              subtitle: Text('${u.email} · ${u.roleLabel}'),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.edit),
              title: const Text('Cambiar nombre'),
              onTap: () => Navigator.pop(ctx, 'name'),
            ),
            if (!isMe)
              ListTile(
                leading: const Icon(Icons.admin_panel_settings),
                title: Text(
                  u.isAdmin
                      ? 'Cambiar a Supervisor'
                      : 'Cambiar a Administrador',
                ),
                onTap: () => Navigator.pop(ctx, 'role'),
              ),
            ListTile(
              leading: const Icon(Icons.mail_outline),
              title: Text(
                'Firma de correo: "Quedo ${u.signoff}" → '
                'cambiar a "${u.signoff == 'atenta' ? 'atento' : 'atenta'}"',
              ),
              onTap: () => Navigator.pop(ctx, 'signoff'),
            ),
            ListTile(
              leading: const Icon(Icons.key),
              title: const Text('Restablecer contraseña'),
              onTap: () => Navigator.pop(ctx, 'password'),
            ),
            if (!isMe)
              ListTile(
                leading: Icon(
                  u.active ? Icons.block : Icons.check_circle,
                  color: u.active ? Colors.red : Colors.green,
                ),
                title: Text(u.active ? 'Desactivar cuenta' : 'Activar cuenta'),
                onTap: () => Navigator.pop(ctx, 'active'),
              ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;

    switch (choice) {
      case 'name':
        final name = await _askText('Nombre completo', u.fullName);
        if (name != null && name.trim().isNotEmpty) {
          await _run(
            () => _repo.updateUser(u.id, fullName: name),
            'Nombre actualizado',
          );
        }
      case 'signoff':
        await _run(
          () => _repo.updateUser(
            u.id,
            signoff: u.signoff == 'atenta' ? 'atento' : 'atenta',
          ),
          'Firma actualizada',
        );
      case 'role':
        final role = u.isAdmin ? 'supervisor' : 'admin';
        await _run(() => _repo.updateUser(u.id, role: role), 'Rol actualizado');
      case 'password':
        final password = generatePassword();
        try {
          await _repo.resetPassword(u.id, password);
          _reload();
          if (mounted) {
            await _showCredentials(
              u.email,
              password,
              title: 'Contraseña restablecida',
            );
          }
        } catch (e) {
          if (mounted) showError(context, e);
        }
      case 'active':
        if (u.active &&
            !await _confirm(
              '¿Desactivar a ${u.displayName}?',
              'No podrá entrar a la app. Sus reportes se conservan.',
            )) {
          return;
        }
        await _run(
          () => _repo.updateUser(u.id, active: !u.active),
          u.active ? 'Cuenta desactivada' : 'Cuenta activada',
        );
    }
  }

  Future<String?> _askText(String label, String initial) {
    final ctrl = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(labelText: label),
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
  }

  Future<bool> _confirm(String title, String body) async {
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
            child: const Text('Desactivar'),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Usuarios'),
        bottom: searchBarBottom(
          hint: 'Buscar nombre, correo o rol…',
          onChanged: (v) => setState(() => _query = v),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _create,
        icon: const Icon(Icons.person_add),
        label: const Text('Nuevo usuario'),
      ),
      body: FutureBuilder<List<UserProfile>>(
        future: _future,
        builder: (context, snap) {
          if (!snap.hasData) {
            return snap.hasError
                ? Center(child: Text('Error: ${snap.error}'))
                : const Center(child: CircularProgressIndicator());
          }
          final users = snap.data!
              .where(
                (u) => matchesQuery(_query, [
                  u.fullName,
                  u.email,
                  u.roleLabel,
                  if (!u.active) 'desactivado',
                ]),
              )
              .toList();
          if (users.isEmpty && _query.isNotEmpty) return noResults(_query);
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView.separated(
              padding: const EdgeInsets.only(bottom: 88),
              itemCount: users.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final u = users[i];
                final grey = u.active ? null : Colors.grey;
                return ListTile(
                  leading: CircleAvatar(
                    backgroundColor: u.isAdmin
                        ? Theme.of(context).colorScheme.primaryContainer
                        : null,
                    child: Icon(
                      u.isAdmin ? Icons.admin_panel_settings : Icons.person,
                      color: grey,
                    ),
                  ),
                  title: Text(u.displayName, style: TextStyle(color: grey)),
                  subtitle: Text(
                    [
                      u.email,
                      u.roleLabel,
                      if (!u.active) 'desactivado',
                      if (u.active && u.mustChangePassword)
                        'aún no cambia su clave temporal',
                    ].join(' · '),
                  ),
                  onTap: () => _actions(u),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _NewUser {
  _NewUser(this.email, this.fullName, this.role, this.password, this.signoff);
  final String email, fullName, role, password, signoff;
}

class _NewUserDialog extends StatefulWidget {
  const _NewUserDialog();

  @override
  State<_NewUserDialog> createState() => _NewUserDialogState();
}

class _NewUserDialogState extends State<_NewUserDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _user = TextEditingController();
  final _password = TextEditingController(text: generatePassword());
  String _role = 'supervisor';
  String _signoff = 'atento';

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nuevo usuario'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Nombre completo'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Obligatorio' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _user,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Correo',
                  suffixText: dominioEmpresa,
                ),
                validator: (v) {
                  final t = (v ?? '').trim();
                  if (t.isEmpty) return 'Obligatorio';
                  if (t.contains('@')) {
                    return 'Escribe solo la parte antes de @';
                  }
                  if (!RegExp(r'^[a-zA-Z0-9._%+-]+$').hasMatch(t)) {
                    return 'Correo inválido';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _role,
                decoration: const InputDecoration(labelText: 'Rol'),
                items: const [
                  DropdownMenuItem(
                    value: 'supervisor',
                    child: Text('Supervisor'),
                  ),
                  DropdownMenuItem(
                    value: 'admin',
                    child: Text('Administrador'),
                  ),
                ],
                onChanged: (v) => setState(() => _role = v!),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _signoff,
                decoration: const InputDecoration(
                  labelText: 'Firma del correo al cliente',
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'atento',
                    child: Text('"Quedo atento a sus comentarios"'),
                  ),
                  DropdownMenuItem(
                    value: 'atenta',
                    child: Text('"Quedo atenta a sus comentarios"'),
                  ),
                ],
                onChanged: (v) => setState(() => _signoff = v!),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _password,
                decoration: InputDecoration(
                  labelText: 'Contraseña temporal',
                  helperText: 'Se le pedirá cambiarla al entrar',
                  suffixIcon: IconButton(
                    tooltip: 'Generar otra',
                    icon: const Icon(Icons.refresh),
                    onPressed: () => _password.text = generatePassword(),
                  ),
                ),
                validator: (v) =>
                    (v == null || v.length < 8) ? 'Mínimo 8 caracteres' : null,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(
              context,
              _NewUser(
                '${_user.text.trim().toLowerCase()}$dominioEmpresa',
                _name.text.trim(),
                _role,
                _password.text,
                _signoff,
              ),
            );
          },
          child: const Text('Crear'),
        ),
      ],
    );
  }
}

/// Contraseña temporal fácil de dictar: sin caracteres que se confunden (0/O, 1/l).
String generatePassword() {
  const chars = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKMNPQRSTUVWXYZ23456789';
  final rnd = Random.secure();
  return List.generate(10, (_) => chars[rnd.nextInt(chars.length)]).join();
}
