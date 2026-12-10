import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../core/formatters.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../services/auth_service.dart';

class CollegeLogo extends StatelessWidget {
  const CollegeLogo({super.key, this.size = 40});
  final double size;

  @override
  Widget build(BuildContext context) =>
      Image.asset('assets/images/college_logo.png', height: size, fit: BoxFit.contain);
}

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, required this.color, this.icon});
  final String text;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.5)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 14, color: color), const SizedBox(width: 4)],
          Text(text, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
        ]),
      );
}

Color stateColor(StudyState s) => switch (s) {
      StudyState.studying => AppColors.green,
      StudyState.nearEnd => AppColors.amber,
      StudyState.ended => AppColors.red,
      StudyState.returned => AppColors.grey,
    };

Color statusColor(RecordStatus s) => switch (s) {
      RecordStatus.draft => AppColors.grey,
      RecordStatus.pending => AppColors.amber,
      RecordStatus.approved => AppColors.green,
      RecordStatus.rejected => AppColors.red,
      RecordStatus.returned => AppColors.grey,
    };

/// Status shown for a registration: workflow status until approved, then the
/// study state computed from its dates.
Widget studentStatusPill(Student s) {
  if (s.status == RecordStatus.approved || s.status == RecordStatus.returned) {
    return Pill(s.studyState.label, color: stateColor(s.studyState));
  }
  return Pill(s.status.label, color: statusColor(s.status));
}

void showMessage(BuildContext context, String text, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(text),
    backgroundColor: error ? AppColors.red : null,
  ));
}

/// Runs [action], shows [success] or an Arabic error. Returns true on success.
Future<bool> runAction(BuildContext context, Future<void> Function() action,
    {String? success}) async {
  try {
    await action();
    if (context.mounted && success != null) showMessage(context, success);
    return true;
  } catch (e) {
    if (context.mounted) showMessage(context, authErrorMessage(e), error: true);
    return false;
  }
}

Future<bool> confirmDialog(BuildContext context, String title, String body,
    {String ok = 'تأكيد'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(ok)),
      ],
    ),
  );
  return r == true;
}

/// Asks for a required reason (rejection, archiving). Null when cancelled.
Future<String?> reasonDialog(BuildContext context, String title,
    {String label = 'السبب', String ok = 'تأكيد'}) {
  final ctrl = TextEditingController();
  final key = GlobalKey<FormState>();
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 420,
        child: Form(
          key: key,
          child: TextFormField(
            controller: ctrl,
            autofocus: true,
            maxLines: 3,
            decoration: InputDecoration(labelText: label),
            validator: (v) => (v == null || v.trim().isEmpty) ? 'هذا الحقل مطلوب' : null,
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
        FilledButton(
          onPressed: () {
            if (key.currentState!.validate()) Navigator.pop(c, ctrl.text.trim());
          },
          child: Text(ok),
        ),
      ],
    ),
  );
}

/// A date field typed as dd/MM/yyyy, with a calendar button.
class DateField extends StatefulWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.firstDate,
    this.lastDate,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final DateTime? firstDate;
  final DateTime? lastDate;

  @override
  State<DateField> createState() => _DateFieldState();
}

class _DateFieldState extends State<DateField> {
  late final _ctrl = TextEditingController(text: widget.value == null ? '' : formatDate(widget.value));

  Future<void> _pick() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: widget.value ?? now,
      firstDate: widget.firstDate ?? DateTime(1990),
      lastDate: widget.lastDate ?? DateTime(now.year + 30),
      initialEntryMode: DatePickerEntryMode.calendarOnly,
    );
    if (picked != null) {
      final d = dateOnly(picked);
      _ctrl.text = formatDate(d);
      widget.onChanged(d);
    }
  }

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: _ctrl,
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.right,
        decoration: InputDecoration(
          labelText: widget.label,
          hintText: 'يوم/شهر/سنة',
          suffixIcon: IconButton(
            icon: const Icon(Icons.calendar_month),
            tooltip: 'اختيار من التقويم',
            onPressed: _pick,
          ),
        ),
        onChanged: (v) => widget.onChanged(parseDate(v)),
        validator: (v) {
          if (v == null || v.trim().isEmpty) return 'هذا الحقل مطلوب';
          if (parseDate(v) == null) return 'اكتب التاريخ بصيغة 10/12/2026';
          return null;
        },
      );
}

class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.title, required this.child, this.trailing});
  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(
                child: Text(title,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              ),
              ?trailing,
            ]),
            const SizedBox(height: 12),
            child,
          ]),
        ),
      );
}

class InfoRow extends StatelessWidget {
  const InfoRow(this.label, this.value, {super.key});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 170,
            child: Text(label, style: TextStyle(color: Colors.grey.shade700)),
          ),
          Expanded(child: Text(value, style: const TextStyle(fontWeight: FontWeight.w600))),
        ]),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.text, {super.key, this.icon = Icons.inbox_outlined});
  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 48, color: Colors.grey.shade400),
          const SizedBox(height: 8),
          Text(text, style: TextStyle(color: Colors.grey.shade600), textAlign: TextAlign.center),
        ]),
      );
}

/// Before → after table, used for change requests and the audit log.
class ChangesTable extends StatelessWidget {
  const ChangesTable(this.changes, {super.key});
  final List<Map<String, dynamic>> changes;

  @override
  Widget build(BuildContext context) {
    if (changes.isEmpty) return const SizedBox.shrink();
    return Table(
      columnWidths: const {0: IntrinsicColumnWidth(), 1: FlexColumnWidth(), 2: FlexColumnWidth()},
      border: TableBorder.all(color: Colors.grey.shade300),
      children: [
        TableRow(
          decoration: BoxDecoration(color: Colors.grey.shade100),
          children: const [
            _Cell('الحقل', bold: true),
            _Cell('قبل', bold: true),
            _Cell('بعد', bold: true),
          ],
        ),
        for (final c in changes)
          TableRow(children: [
            _Cell('${c['field']}'),
            _Cell('${c['before']}'),
            _Cell('${c['after']}', bold: true),
          ]),
      ],
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell(this.text, {this.bold = false});
  final String text;
  final bool bold;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Text(text, style: TextStyle(fontWeight: bold ? FontWeight.bold : null, fontSize: 13)),
      );
}

String? _passwordRule(String? v) => (v == null || v.length < 6) ? '6 أحرف على الأقل' : null;

/// Asks the manager for a new password for someone else. Null when cancelled.
Future<String?> newPasswordDialog(BuildContext context, String title) {
  final ctrl = TextEditingController();
  final key = GlobalKey<FormState>();
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 420,
        child: Form(
          key: key,
          child: TextFormField(
            controller: ctrl,
            autofocus: true,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة'),
            validator: _passwordRule,
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
        FilledButton(
          onPressed: () {
            if (key.currentState!.validate()) Navigator.pop(c, ctrl.text);
          },
          child: const Text('تعيين'),
        ),
      ],
    ),
  );
}

/// The signed-in user changes their own password.
Future<void> changePasswordDialog(BuildContext context, AppUser me) => showDialog(
      context: context,
      builder: (_) => _ChangePasswordDialog(me),
    );

class _ChangePasswordDialog extends StatefulWidget {
  const _ChangePasswordDialog(this.me);
  final AppUser me;

  @override
  State<_ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<_ChangePasswordDialog> {
  final _key = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await AuthService.instance.changeOwnPassword(widget.me, _current.text, _next.text);
      if (!mounted) return;
      Navigator.pop(context);
      showMessage(context, 'غُيّرت كلمة المرور.');
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      final wrong = e.code == 'wrong-password' || e.code == 'invalid-credential';
      showMessage(context, wrong ? 'كلمة المرور الحالية غير صحيحة.' : authErrorMessage(e), error: true);
    } catch (e) {
      if (mounted) showMessage(context, authErrorMessage(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('تغيير كلمة المرور'),
        content: SizedBox(
          width: 420,
          child: Form(
            key: _key,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(
                controller: _current,
                obscureText: true,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'كلمة المرور الحالية'),
                validator: (v) => (v == null || v.isEmpty) ? 'هذا الحقل مطلوب' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _next,
                obscureText: true,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة'),
                validator: _passwordRule,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _confirm,
                obscureText: true,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'تأكيد كلمة المرور الجديدة'),
                validator: (v) => v != _next.text ? 'كلمتا المرور غير متطابقتين' : null,
              ),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(onPressed: _busy ? null : _save, child: const Text('حفظ')),
        ],
      );
}
