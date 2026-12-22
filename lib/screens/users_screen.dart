import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../main.dart';
import '../models.dart';
import '../repo.dart';
import '../theme.dart';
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
    final result = await openFormPage<_NewUser>(
      context,
      (_) => const _NewUserDialog(),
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
        icon: const Icon(Icons.check_circle, color: AppColors.success),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Envíale estos datos a la persona. La contraseña no '
              'se vuelve a mostrar.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: SelectableText(
                'Correo: $email\nContraseña: $password',
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontFamily: 'monospace',
                  height: 1.5,
                ),
              ),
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
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Row(
                children: [
                  InitialsAvatar(name: u.displayName, size: 48),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          u.displayName,
                          style: Theme.of(ctx).textTheme.titleMedium,
                        ),
                        Text(
                          '${u.email} · ${u.roleLabel}',
                          style: Theme.of(ctx).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(),
            const SizedBox(height: 8),
            SheetOption(
              icon: Icons.edit_outlined,
              title: 'Cambiar nombre',
              onTap: () => Navigator.pop(ctx, 'name'),
            ),
            if (!isMe)
              SheetOption(
                icon: Icons.admin_panel_settings_outlined,
                title: u.isAdmin
                    ? 'Cambiar a Supervisor'
                    : 'Cambiar a Administrador',
                subtitle: 'Rol actual: ${u.roleLabel}',
                onTap: () => Navigator.pop(ctx, 'role'),
              ),
            SheetOption(
              icon: Icons.mail_outline,
              title: 'Firma de correo',
              subtitle:
                  'Ahora: "Quedo ${u.signoff}" → cambiar a '
                  '"Quedo ${u.signoff == 'atenta' ? 'atento' : 'atenta'}"',
              onTap: () => Navigator.pop(ctx, 'signoff'),
            ),
            SheetOption(
              icon: Icons.key_outlined,
              title: 'Restablecer contraseña',
              subtitle: 'Genera una contraseña temporal nueva',
              onTap: () => Navigator.pop(ctx, 'password'),
            ),
            if (!isMe)
              SheetOption(
                icon: u.active ? Icons.block : Icons.check_circle_outline,
                color: u.active ? AppColors.danger : AppColors.success,
                background: u.active
                    ? AppColors.primaryLight
                    : AppColors.primaryLight,
                title: u.active ? 'Desactivar cuenta' : 'Activar cuenta',
                subtitle: u.active
                    ? 'No podrá entrar; sus reportes se conservan'
                    : 'Podrá volver a entrar a la app',
                onTap: () => Navigator.pop(ctx, 'active'),
              ),
            const SizedBox(height: 8),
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
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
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
        icon: const Icon(Icons.person_add_alt_1_outlined),
        label: const Text('Nuevo usuario'),
      ),
      body: FutureBuilder<List<UserProfile>>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) {
            return ErrorState(error: snap.error, onRetry: _reload);
          }
          if (!snap.hasData) return const LoadingView();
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
          final groups = [
            ('Administradores', users.where((u) => u.isAdmin).toList()),
            ('Supervisores', users.where((u) => !u.isAdmin).toList()),
          ];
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
                for (final (title, list) in groups)
                  if (list.isNotEmpty) ...[
                    SectionLabel(
                      '$title · ${list.length}',
                      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
                    ),
                    Card(
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          for (final (i, u) in list.indexed) ...[
                            if (i > 0) const Divider(indent: 72),
                            _UserTile(
                              user: u,
                              isMe: u.id == _repo.myId,
                              onTap: () => _actions(u),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _UserTile extends StatelessWidget {
  const _UserTile({
    required this.user,
    required this.isMe,
    required this.onTap,
  });
  final UserProfile user;
  final bool isMe;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final u = user;
    final (String? note, Color noteColor) = !u.active
        ? ('Cuenta desactivada', AppColors.danger)
        : u.mustChangePassword
        ? ('Aún no cambia su clave temporal', AppColors.warning)
        : (null, AppColors.textSecondary);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: InitialsAvatar(
        name: u.displayName,
        color: u.active
            ? (u.isAdmin ? Colors.white : AppColors.primary)
            : AppColors.textMuted,
        background: u.active
            ? (u.isAdmin ? AppColors.primary : AppColors.primaryLight)
            : AppColors.background,
      ),
      title: Row(
        children: [
          Flexible(
            child: Text(
              u.displayName,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: u.active ? null : AppColors.textMuted,
              ),
            ),
          ),
          if (isMe) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Text(
                'Tú',
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(u.email, overflow: TextOverflow.ellipsis),
          if (note != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(
                children: [
                  Icon(Icons.info_outline, size: 13, color: noteColor),
                  const SizedBox(width: 4),
                  Text(note, style: TextStyle(fontSize: 12, color: noteColor)),
                ],
              ),
            ),
        ],
      ),
      trailing: const Icon(Icons.more_vert, color: AppColors.textMuted),
      onTap: onTap,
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
    return FormPage(
      title: 'Nuevo usuario',
      subtitle: 'Crea una cuenta para entrar a la app',
      icon: Icons.manage_accounts_outlined,
      formKey: _formKey,
      saveLabel: 'Crear usuario',
      onSave: () async => Navigator.pop(
        context,
        _NewUser(
          '${_user.text.trim().toLowerCase()}$dominioEmpresa',
          _name.text.trim(),
          _role,
          _password.text,
          _signoff,
        ),
      ),
      children: [
        FormSection(
          title: 'Datos de la persona',
          icon: Icons.person_outline,
          children: [
            TextFormField(
              controller: _name,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Nombre completo',
                prefixIcon: Icon(Icons.person_outline),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Obligatorio' : null,
            ),
            TextFormField(
              controller: _user,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Usuario',
                suffixText: dominioEmpresa,
                prefixIcon: Icon(Icons.mail_outline),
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
          ],
        ),
        FormSection(
          title: 'Rol',
          subtitle: 'Los administradores aprueban y gestionan usuarios',
          icon: Icons.admin_panel_settings_outlined,
          children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'supervisor',
                  label: Text('Supervisor'),
                  icon: Icon(Icons.engineering_outlined),
                ),
                ButtonSegment(
                  value: 'admin',
                  label: Text('Administrador'),
                  icon: Icon(Icons.shield_outlined),
                ),
              ],
              selected: {_role},
              showSelectedIcon: false,
              onSelectionChanged: (v) => setState(() => _role = v.first),
            ),
          ],
        ),
        FormSection(
          title: 'Firma del correo al cliente',
          icon: Icons.draw_outlined,
          children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'atento', label: Text('Quedo atento')),
                ButtonSegment(value: 'atenta', label: Text('Quedo atenta')),
              ],
              selected: {_signoff},
              showSelectedIcon: false,
              onSelectionChanged: (v) => setState(() => _signoff = v.first),
            ),
          ],
        ),
        FormSection(
          title: 'Acceso',
          icon: Icons.key_outlined,
          children: [
            TextFormField(
              controller: _password,
              decoration: InputDecoration(
                labelText: 'Contraseña temporal',
                helperText: 'Se le pedirá cambiarla al entrar',
                prefixIcon: const Icon(Icons.key_outlined),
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
