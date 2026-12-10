import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import 'package:intl/date_symbol_data_local.dart';

import 'core/firebase_setup.dart';
import 'core/localization.dart';
import 'core/session.dart';
import 'core/theme.dart';
import 'models/models.dart';
import 'screens/login_screen.dart';
import 'screens/shell.dart';
import 'services/auth_service.dart';
import 'widgets/common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('ar');
  String? setupError;
  try {
    final app = await Firebase.initializeApp(options: firebaseOptions());
    await connectEmulators(app);
  } catch (e) {
    setupError = '$e';
  }
  runApp(HigherEduApp(setupError: setupError));
}

class HigherEduApp extends StatelessWidget {
  const HigherEduApp({super.key, this.setupError});
  final String? setupError;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'نظام إدارة طلاب الدراسات العليا - كلية طب الأسنان',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        // The first delegate of a type wins, so ours replaces the stock Material one.
        localizationsDelegates: const [
          IraqiMaterialLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        builder: (context, child) => SessionScope(child: child!),
        home: setupError != null ? _NotConfigured(setupError!) : const AuthGate(),
      );
}

/// Shows the login screen, or the app for an active account.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
        stream: AuthService.instance.authChanges(),
        builder: (context, auth) {
          if (auth.connectionState == ConnectionState.waiting) return const _Loading();
          final user = auth.data;
          if (user == null) return const LoginScreen();
          return StreamBuilder<AppUser?>(
            stream: AuthService.instance.userDoc(user.uid),
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) return const _Loading();
              final me = snap.data;
              if (me == null || !me.active) {
                return _Blocked(
                  me == null
                      ? 'هذا الحساب غير مسجّل في النظام.'
                      : 'هذا الحساب معطّل. راجع المدير.',
                );
              }
              Session.instance.setUser(me);
              return Shell(key: ValueKey(me.uid), me: me);
            },
          );
        },
      );
}

class _Loading extends StatelessWidget {
  const _Loading();
  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}

class _Blocked extends StatelessWidget {
  const _Blocked(this.message);
  final String message;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const CollegeLogo(size: 90),
            const SizedBox(height: 16),
            Text(message, style: const TextStyle(fontSize: 16)),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: AuthService.instance.signOut,
              child: const Text('تسجيل الخروج'),
            ),
          ]),
        ),
      );
}

class _NotConfigured extends StatelessWidget {
  const _NotConfigured(this.error);
  final String error;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const CollegeLogo(size: 90),
              const SizedBox(height: 16),
              const Text('لم يُربط التطبيق بمشروع Firebase بعد.',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              const Text('شغّل الأمر flutterfire configure كما في ملف README.md ثم أعد التشغيل.'),
              const SizedBox(height: 8),
              Text(error, style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
            ]),
          ),
        ),
      );
}
