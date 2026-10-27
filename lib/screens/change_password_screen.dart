import 'package:flutter/material.dart';

import '../main.dart';
import '../repo.dart';

/// Cambio de contraseña. En el primer ingreso es obligatorio (no hay vuelta
/// atrás, solo cerrar sesión); desde el menú es opcional.
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key, this.firstLogin = false, this.onDone});
  final bool firstLogin;
  final VoidCallback? onDone;

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _saving = false;
  bool _show = false;

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await Repo.instance.changePassword(_password.text);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Contraseña actualizada')));
      if (widget.firstLogin) {
        widget.onDone?.call();
      } else {
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = Repo.instance.me;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cambiar contraseña'),
        automaticallyImplyLeading: !widget.firstLogin,
        actions: [
          if (widget.firstLogin)
            TextButton(
              onPressed: Repo.instance.signOut,
              child: const Text('Salir'),
            ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.firstLogin) ...[
                    Text(
                      'Hola${me == null ? '' : ', ${me.displayName}'}',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Antes de seguir, reemplaza la contraseña '
                      'temporal que te dieron por una tuya.',
                    ),
                    const SizedBox(height: 24),
                  ],
                  TextFormField(
                    controller: _password,
                    obscureText: !_show,
                    autofillHints: const [AutofillHints.newPassword],
                    decoration: InputDecoration(
                      labelText: 'Nueva contraseña',
                      helperText: 'Mínimo 8 caracteres',
                      suffixIcon: IconButton(
                        icon: Icon(
                          _show ? Icons.visibility_off : Icons.visibility,
                        ),
                        onPressed: () => setState(() => _show = !_show),
                      ),
                    ),
                    validator: (v) => (v == null || v.length < 8)
                        ? 'Mínimo 8 caracteres'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _confirm,
                    obscureText: !_show,
                    decoration: const InputDecoration(
                      labelText: 'Repite la contraseña',
                    ),
                    validator: (v) =>
                        v != _password.text ? 'No coinciden' : null,
                    onFieldSubmitted: (_) => _submit(),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _saving ? null : _submit,
                    child: _saving
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Guardar'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
