import 'package:material_ui/material_ui.dart';

import '../core/session.dart';
import '../models/models.dart';
import '../services/auth_service.dart';
import '../widgets/common.dart';

/// Manager only: create accounts, set add/edit/delete permissions, disable.
class StaffScreen extends StatefulWidget {
  const StaffScreen({super.key});

  @override
  State<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<StaffScreen> {
  final _stream = AuthService.instance.allUsers();

  @override
  Widget build(BuildContext context) {
    final me = Session.of(context).user;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showDialog(
          context: context,
          builder: (_) => _StaffDialog(manager: me),
        ),
        icon: const Icon(Icons.person_add),
        label: const Text('إضافة موظف'),
      ),
      body: StreamBuilder<List<AppUser>>(
        stream: _stream,
        builder: (context, snap) {
          final users = snap.data ?? const <AppUser>[];
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Text('الموظفون', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              if (!snap.hasData) const Center(child: CircularProgressIndicator()),
              for (final u in users) _UserCard(u, manager: me),
              const SizedBox(height: 80),
            ],
          );
        },
      ),
    );
  }
}

class _UserCard extends StatelessWidget {
  const _UserCard(this.u, {required this.manager});
  final AppUser u;
  final AppUser manager;

  @override
  Widget build(BuildContext context) {
    final perms = u.isManager
        ? 'كل الصلاحيات'
        : [if (u.canAdd) 'إضافة', if (u.canEdit) 'تعديل', if (u.canDelete) 'حذف'].join(' · ');
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(child: Icon(u.isManager ? Icons.admin_panel_settings : Icons.person)),
        title: Row(
          children: [
            Flexible(
              child: Text(u.name, style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
            const SizedBox(width: 8),
            if (!u.active) const Pill('معطّل', color: Colors.red),
          ],
        ),
        subtitle: Text('${u.username}\n${u.roleLabel} · ${perms.isEmpty ? 'بلا صلاحيات' : perms}'),
        isThreeLine: true,
        trailing: PopupMenuButton<String>(
          itemBuilder: (_) => [
            if (!u.isManager) const PopupMenuItem(value: 'perms', child: Text('تعديل الصلاحيات')),
            const PopupMenuItem(value: 'username', child: Text('تغيير اسم المستخدم')),
            if (u.uid == manager.uid)
              const PopupMenuItem(value: 'own', child: Text('تغيير كلمة المرور'))
            else
              const PopupMenuItem(value: 'reset', child: Text('تعيين كلمة مرور جديدة')),
            if (!u.isManager)
              PopupMenuItem(value: 'toggle', child: Text(u.active ? 'تعطيل الحساب' : 'تفعيل الحساب')),
          ],
          onSelected: (v) async {
            final auth = AuthService.instance;
            switch (v) {
              case 'perms':
                await showDialog(
                  context: context,
                  builder: (_) => _StaffDialog(manager: manager, existing: u),
                );
              case 'username':
                final name = await _usernameDialog(context, u);
                if (name != null && context.mounted) {
                  await runAction(
                    context,
                    () => auth.changeUsername(manager, u, name),
                    success: 'تغيّر اسم المستخدم إلى ${AuthService.normalize(name)}.',
                  );
                }
              case 'own':
                await changePasswordDialog(context, manager);
              case 'reset':
                final password = await newPasswordDialog(context, 'كلمة مرور جديدة لـ ${u.name}');
                if (password != null && context.mounted) {
                  await runAction(
                    context,
                    () => auth.resetStaffPassword(manager, u, password),
                    success: 'عُيّنت كلمة المرور الجديدة. أبلغ ${u.name} بها.',
                  );
                }
              case 'toggle':
                final ok = await confirmDialog(
                  context,
                  u.active ? 'تعطيل الحساب' : 'تفعيل الحساب',
                  u.active
                      ? 'لن يستطيع ${u.name} الدخول. تبقى عملياته السابقة في السجل.'
                      : 'سيستطيع ${u.name} الدخول من جديد.',
                );
                if (ok && context.mounted) {
                  await runAction(
                    context,
                    () => auth.setActive(manager, u, !u.active),
                    success: u.active ? 'عُطّل الحساب.' : 'فُعّل الحساب.',
                  );
                }
            }
          },
        ),
      ),
    );
  }
}

Future<String?> _usernameDialog(BuildContext context, AppUser u) {
  final ctrl = TextEditingController(text: u.username);
  final key = GlobalKey<FormState>();
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text('اسم مستخدم جديد لـ ${u.name}'),
      content: SizedBox(
        width: 380,
        child: Form(
          key: key,
          child: TextFormField(
            controller: ctrl,
            autofocus: true,
            autocorrect: false,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(labelText: 'اسم المستخدم'),
            validator: AuthService.validateUsername,
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
        FilledButton(
          onPressed: () {
            if (key.currentState!.validate()) Navigator.pop(c, ctrl.text);
          },
          child: const Text('حفظ'),
        ),
      ],
    ),
  );
}

/// Create an account, or change an existing account's permissions.
class _StaffDialog extends StatefulWidget {
  const _StaffDialog({required this.manager, this.existing});
  final AppUser manager;
  final AppUser? existing;

  @override
  State<_StaffDialog> createState() => _StaffDialogState();
}

class _StaffDialogState extends State<_StaffDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  late bool _add = widget.existing?.canAdd ?? true;
  late bool _edit = widget.existing?.canEdit ?? false;
  late bool _delete = widget.existing?.canDelete ?? false;
  bool _busy = false;

  bool get _isNew => widget.existing == null;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final auth = AuthService.instance;
    final ok = await runAction(
      context,
      () => _isNew
          ? auth.createStaff(
              manager: widget.manager,
              name: _name.text,
              username: _username.text,
              password: _password.text,
              canAdd: _add,
              canEdit: _edit,
              canDelete: _delete,
            )
          : auth.updateStaff(
              manager: widget.manager,
              staff: widget.existing!,
              canAdd: _add,
              canEdit: _edit,
              canDelete: _delete,
            ),
      success: _isNew ? 'أُنشئ الحساب.' : 'حُفظت الصلاحيات.',
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(_isNew ? 'إضافة موظف' : 'صلاحيات ${widget.existing!.name}'),
    content: SizedBox(
      width: 420,
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_isNew) ...[
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'الاسم'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'هذا الحقل مطلوب' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _username,
                autocorrect: false,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'اسم المستخدم'),
                validator: AuthService.validateUsername,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'كلمة المرور الأولية'),
                validator: (v) => (v == null || v.length < 6) ? '6 أحرف على الأقل' : null,
              ),
              const SizedBox(height: 12),
            ],
            CheckboxListTile(
              value: _add,
              onChanged: (v) => setState(() => _add = v ?? false),
              title: const Text('إضافة'),
              subtitle: const Text('تسجيل طلاب جدد'),
            ),
            CheckboxListTile(
              value: _edit,
              onChanged: (v) => setState(() => _edit = v ?? false),
              title: const Text('تعديل'),
              subtitle: const Text('تعديل التسجيلات وطلب التمديد والمباشرة'),
            ),
            CheckboxListTile(
              value: _delete,
              onChanged: (v) => setState(() => _delete = v ?? false),
              title: const Text('حذف'),
              subtitle: const Text('نقل التسجيلات إلى الأرشيف'),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
      FilledButton(onPressed: _busy ? null : _save, child: Text(_isNew ? 'إنشاء الحساب' : 'حفظ')),
    ],
  );
}
