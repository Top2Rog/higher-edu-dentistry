import 'package:material_ui/material_ui.dart';

import '../services/auth_service.dart';
import '../widgets/common.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  late final Future<bool> _bootstrapped = AuthService.instance.isBootstrapped();

  Future<void> _signIn() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await AuthService.instance.signIn(_email.text, _password.text);
    } catch (e) {
      if (mounted) showMessage(context, authErrorMessage(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgot() async {
    if (_email.text.trim().isEmpty) {
      showMessage(context, 'اكتب بريدك الإلكتروني أولاً.', error: true);
      return;
    }
    await runAction(context, () => AuthService.instance.sendPasswordReset(_email.text),
        success: 'أُرسل رابط إعادة تعيين كلمة المرور إلى بريدك.');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Form(
                    key: _form,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      const CollegeLogo(size: 130),
                      const SizedBox(height: 16),
                      const Text('نظام الدراسات العليا',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                      const Text('كلية طب الأسنان - جامعة كربلاء',
                          textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
                      const SizedBox(height: 24),
                      TextFormField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                            labelText: 'البريد الإلكتروني', prefixIcon: Icon(Icons.email_outlined)),
                        validator: (v) => (v == null || v.trim().isEmpty) ? 'هذا الحقل مطلوب' : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _password,
                        obscureText: true,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                            labelText: 'كلمة المرور', prefixIcon: Icon(Icons.lock_outline)),
                        validator: (v) => (v == null || v.isEmpty) ? 'هذا الحقل مطلوب' : null,
                        onFieldSubmitted: (_) => _signIn(),
                      ),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: _busy ? null : _signIn,
                        style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
                        child: _busy
                            ? const SizedBox(
                                height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Text('تسجيل الدخول'),
                      ),
                      TextButton(onPressed: _forgot, child: const Text('نسيت كلمة المرور؟')),
                      FutureBuilder<bool>(
                        future: _bootstrapped,
                        builder: (context, snap) => snap.data == false
                            ? TextButton.icon(
                                onPressed: () => Navigator.push(context,
                                    MaterialPageRoute(builder: (_) => const SetupScreen())),
                                icon: const Icon(Icons.settings_outlined),
                                label: const Text('إعداد النظام لأول مرة'),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

/// Creates the first manager account. Available only until it is used once.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final ok = await runAction(
      context,
      () => AuthService.instance.setupFirstManager(
          name: _name.text, email: _email.text, password: _password.text),
      success: 'أُنشئ حساب مدير الشعبة.',
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('إعداد النظام لأول مرة')),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Form(
                    key: _form,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      const Text(
                        'أنشئ حساب مدير الشعبة. هذه الخطوة تُنفَّذ مرة واحدة فقط، '
                        'ثم يُنشئ المدير حسابات الموظفين من داخل التطبيق.',
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _name,
                        decoration: const InputDecoration(labelText: 'اسم المدير'),
                        validator: (v) => (v == null || v.trim().isEmpty) ? 'هذا الحقل مطلوب' : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _email,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(labelText: 'البريد الإلكتروني'),
                        validator: (v) => (v == null || !v.contains('@')) ? 'بريد غير صحيح' : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _password,
                        obscureText: true,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(labelText: 'كلمة المرور'),
                        validator: (v) =>
                            (v == null || v.length < 6) ? '6 أحرف على الأقل' : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _confirm,
                        obscureText: true,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(labelText: 'تأكيد كلمة المرور'),
                        validator: (v) => v != _password.text ? 'كلمتا المرور غير متطابقتين' : null,
                      ),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: const Text('إنشاء حساب المدير'),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
