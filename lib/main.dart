import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'models.dart';
import 'repo.dart';
import 'secure_session.dart';
import 'theme.dart';
import 'screens/change_password_screen.dart';
import 'screens/shell_screen.dart';
import 'screens/login_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('es_CL');
  await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: supabasePublishableKey,
    // La sesión se guarda cifrada en el teléfono.
    authOptions: const FlutterAuthClientOptions(
      localStorage: SecureSessionStorage(),
    ),
  );
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AsReport',
      debugShowCheckedModeBanner: false,
      locale: const Locale('es', 'CL'),
      supportedLocales: const [Locale('es', 'CL'), Locale('es')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: buildAppTheme(),
      home: const AuthGate(),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = Supabase.instance.client.auth;
    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, _) {
        final session = auth.currentSession;
        if (session == null) return const LoginScreen();
        // La key fuerza recargar el perfil cuando cambia el usuario.
        return _ProfileGate(key: ValueKey(session.user.id));
      },
    );
  }
}

/// Carga el perfil y decide: sin acceso, cambiar contraseña o entrar.
class _ProfileGate extends StatefulWidget {
  const _ProfileGate({super.key});

  @override
  State<_ProfileGate> createState() => _ProfileGateState();
}

class _ProfileGateState extends State<_ProfileGate> {
  late Future<UserProfile?> _future = Repo.instance.loadMe();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<UserProfile?>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset('assets/logo_transparente.png', height: 52),
                  const SizedBox(height: 28),
                  const SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(strokeWidth: 3),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Cargando tu cuenta…',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
          );
        }
        final me = snap.data;
        if (snap.hasError || me == null || !me.active) {
          return _NoAccess(
            message: snap.hasError
                ? 'No se pudo cargar tu cuenta. Revisa tu conexión.'
                : 'Tu cuenta no tiene acceso. Pide a un administrador '
                      'que la active.',
            onRetry: () => setState(() => _future = Repo.instance.loadMe()),
          );
        }
        if (me.mustChangePassword) {
          return ChangePasswordScreen(
            firstLogin: true,
            // changePassword ya recargó el perfil: se usa ese, que ya no
            // pide cambio, y se entra directo al inicio.
            onDone: () =>
                setState(() => _future = Future.value(Repo.instance.me)),
          );
        }
        return const AppShell();
      },
    );
  }
}

class _NoAccess extends StatelessWidget {
  const _NoAccess({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(18),
                        decoration: const BoxDecoration(
                          color: AppColors.primaryLight,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.lock_outline,
                          size: 36,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'Acceso no disponible',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Reintentar'),
                    ),
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: Repo.instance.signOut,
                      icon: const Icon(Icons.logout),
                      label: const Text('Cerrar sesión'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

void showError(BuildContext context, Object e) {
  final msg = switch (e) {
    AuthException(:final message) => _authMessage(message),
    PostgrestException(:final message, :final code) => switch (code) {
      '23505' => 'Ya existe un registro con esos datos.',
      '42501' => 'No tienes permiso para hacer esto.',
      '23514' =>
        'Un texto es demasiado largo o un dato no es válido. Revísalo e intenta de nuevo.',
      _ => message,
    },
    StorageException(:final message, :final statusCode) =>
      statusCode == '403' ? 'No tienes permiso para hacer esto.' : message,
    FunctionException(:final details) =>
      (details is Map && details['error'] != null)
          ? details['error'].toString()
          : 'Error del servidor.',
    _ => e.toString(),
  };
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Row(
        children: [
          const Icon(Icons.error_outline, color: Colors.white),
          const SizedBox(width: 10),
          Expanded(child: Text(msg)),
        ],
      ),
      backgroundColor: AppColors.danger,
    ),
  );
}

String _authMessage(String m) {
  final l = m.toLowerCase();
  if (l.contains('invalid login')) return 'Correo o contraseña incorrectos.';
  if (l.contains('banned')) return 'Tu cuenta está desactivada.';
  if (l.contains('same') && l.contains('password')) {
    return 'La nueva contraseña debe ser distinta a la anterior.';
  }
  if (l.contains('weak') || l.contains('at least')) {
    return 'La contraseña es muy débil (mínimo 8 caracteres).';
  }
  return m;
}
