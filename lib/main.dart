import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'models.dart';
import 'repo.dart';
import 'secure_session.dart';
import 'screens/change_password_screen.dart';
import 'screens/home_screen.dart';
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
      title: 'Reportes de Terreno',
      debugShowCheckedModeBanner: false,
      locale: const Locale('es', 'CL'),
      supportedLocales: const [Locale('es', 'CL'), Locale('es')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF215E99),
        useMaterial3: true,
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(),
        ),
      ),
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
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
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
            onDone: () => setState(() {}),
          );
        }
        return const HomeScreen();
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
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline, size: 48),
              const SizedBox(height: 16),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 24),
              FilledButton(onPressed: onRetry, child: const Text('Reintentar')),
              TextButton(
                onPressed: Repo.instance.signOut,
                child: const Text('Cerrar sesión'),
              ),
            ],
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
    SnackBar(content: Text(msg), backgroundColor: Colors.red.shade700),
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
