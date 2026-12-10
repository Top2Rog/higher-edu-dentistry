import 'package:material_ui/material_ui.dart';

import '../core/session.dart';
import '../models/models.dart';
import '../services/student_repo.dart';
import 'common.dart';

const _addNew = '\u0000add';

/// Employment-type picker. New types are added from the list itself and
/// saved for later; the edit button renames or deletes saved types.
class EmploymentTypeField extends StatefulWidget {
  const EmploymentTypeField({super.key, required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  @override
  State<EmploymentTypeField> createState() => _EmploymentTypeFieldState();
}

class _EmploymentTypeFieldState extends State<EmploymentTypeField> {
  final _stream = StudentRepo.instance.employmentTypes();
  int _rebuild = 0;

  Future<void> _add() async {
    final name = await _nameDialog(context, 'إضافة نوع تعيين');
    if (name == null || !mounted) return;
    final ok = await runAction(
        context, () => StudentRepo.instance.addEmploymentType(Session.instance.user, name),
        success: 'أُضيف التصنيف.');
    if (ok) widget.onChanged(name.trim());
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<EmploymentType>>(
        stream: _stream,
        builder: (context, snap) {
          final types = snap.data ?? const <EmploymentType>[];
          final names = [for (final t in types) t.name];
          final value = widget.value;
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                key: ValueKey('$value|${names.join(',')}|$_rebuild'),
                initialValue: value.isEmpty ? null : value,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'نوع التعيين'),
                items: [
                  for (final n in names) DropdownMenuItem(value: n, child: Text(n)),
                  if (value.isNotEmpty && !names.contains(value))
                    DropdownMenuItem(value: value, child: Text(value)),
                  const DropdownMenuItem(
                    value: _addNew,
                    child: Row(children: [
                      Icon(Icons.add, size: 18),
                      SizedBox(width: 6),
                      Text('إضافة تصنيف جديد'),
                    ]),
                  ),
                ],
                validator: (v) => (v == null || v.isEmpty || v == _addNew) ? 'هذا الحقل مطلوب' : null,
                onChanged: (v) {
                  if (v == _addNew) {
                    setState(() => _rebuild++);
                    _add();
                  } else if (v != null) {
                    widget.onChanged(v);
                  }
                },
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              tooltip: 'تعديل التصنيفات',
              icon: const Icon(Icons.tune),
              onPressed: () => showDialog(
                context: context,
                builder: (_) => _ManageDialog(
                  selected: value,
                  onRenamed: (from, to) {
                    if (from == value) widget.onChanged(to);
                  },
                ),
              ),
            ),
          ]);
        },
      );
}

Future<String?> _nameDialog(BuildContext context, String title, {String initial = ''}) {
  final ctrl = TextEditingController(text: initial);
  final key = GlobalKey<FormState>();
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 360,
        child: Form(
          key: key,
          child: TextFormField(
            controller: ctrl,
            autofocus: true,
            maxLength: 60,
            decoration: const InputDecoration(labelText: 'اسم التصنيف'),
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
          child: const Text('حفظ'),
        ),
      ],
    ),
  );
}

class _ManageDialog extends StatelessWidget {
  const _ManageDialog({required this.selected, required this.onRenamed});
  final String selected;
  final void Function(String from, String to) onRenamed;

  @override
  Widget build(BuildContext context) {
    final repo = StudentRepo.instance;
    final me = Session.instance.user;
    return AlertDialog(
      title: const Text('تصنيفات نوع التعيين'),
      content: SizedBox(
        width: 400,
        child: StreamBuilder<List<EmploymentType>>(
          stream: repo.employmentTypes(),
          builder: (context, snap) {
            final types = snap.data ?? const <EmploymentType>[];
            if (types.isEmpty) {
              return const EmptyState('لا توجد تصنيفات بعد.', icon: Icons.label_outline);
            }
            return ListView(shrinkWrap: true, children: [
              for (final t in types)
                ListTile(
                  title: Text(t.name),
                  trailing: Wrap(children: [
                    IconButton(
                      tooltip: 'تعديل',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () async {
                        final name = await _nameDialog(context, 'تعديل التصنيف', initial: t.name);
                        if (name == null || name == t.name || !context.mounted) return;
                        final ok = await runAction(context, () => repo.renameEmploymentType(me, t, name),
                            success: 'عُدّل التصنيف.');
                        if (ok) onRenamed(t.name, name);
                      },
                    ),
                    IconButton(
                      tooltip: 'حذف',
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      onPressed: () async {
                        final ok = await confirmDialog(context, 'حذف التصنيف',
                            'يُحذف «${t.name}» من القائمة. التسجيلات السابقة تبقى كما هي.');
                        if (ok && context.mounted) {
                          await runAction(context, () => repo.deleteEmploymentType(me, t),
                              success: 'حُذف التصنيف.');
                        }
                      },
                    ),
                  ]),
                ),
            ]);
          },
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('إغلاق'))],
    );
  }
}
