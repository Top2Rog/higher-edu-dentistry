import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';

import '../core/formatters.dart';
import '../core/session.dart';
import '../models/models.dart';
import '../screens/student_detail_screen.dart';
import '../services/student_repo.dart';
import 'common.dart';

void openStudent(BuildContext context, String id) => Navigator.push(
    context, MaterialPageRoute(builder: (_) => StudentDetailScreen(studentId: id)));

/// Whether the signed-in user can request a change (edit, extension, return)
/// on this approved registration right now.
bool canRequestChange(AppUser me, Student s) =>
    me.mayEdit && !s.archived && s.status == RecordStatus.approved && !s.hasPendingChange;

/// Asks for the extension in whole years, then sends it for approval.
/// [existing] resubmits a rejected extension request.
Future<void> requestExtension(BuildContext context, Student s, {ChangeRequest? existing}) async {
  int years = (existing?.proposed['years'] as int?) ?? 1;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setState) => AlertDialog(
        title: Text('تمديد دراسة ${s.displayName}'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (existing?.reason != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text('سبب الرفض: ${existing!.reason}', style: const TextStyle(color: Colors.red)),
            ),
          Text('تاريخ الانتهاء الحالي: ${formatDate(s.endDate)}'),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: years,
            decoration: const InputDecoration(labelText: 'مدة التمديد'),
            items: [for (var i = 1; i <= 5; i++) DropdownMenuItem(value: i, child: Text(yearsLabel(i)))],
            onChanged: (v) => setState(() => years = v ?? 1),
          ),
          const SizedBox(height: 12),
          Text(
            'تاريخ الانتهاء الجديد: ${formatDate(addYears(s.startDate, s.durationYears + s.extensionYears + years))}',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          if (!Session.instance.user.isManager)
            Text('يُرسل التمديد لموافقة مدير الشعبة.', style: TextStyle(color: Colors.grey.shade600)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(Session.instance.user.isManager ? 'حفظ' : 'إرسال للمراجعة')),
        ],
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  await _send(context, s, ChangeType.extension, {'years': years}, existing,
      done: 'مُدّدت الدراسة.', sent: 'أُرسل طلب التمديد للمراجعة.');
}

/// Asks for the return-to-work date, then sends it for approval.
Future<void> requestReturn(BuildContext context, Student s, {ChangeRequest? existing}) async {
  final prev = existing?.proposed['returnDate'];
  DateTime? date = prev is Timestamp ? dateOnly(prev.toDate().toUtc()) : today();
  final key = GlobalKey<FormState>();
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text('مباشرة ${s.displayName}'),
      content: SizedBox(
        width: 380,
        child: Form(
          key: key,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (existing?.reason != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text('سبب الرفض: ${existing!.reason}', style: const TextStyle(color: Colors.red)),
              ),
            DateField(label: 'تاريخ المباشرة', value: date, onChanged: (v) => date = v),
            const SizedBox(height: 8),
            if (!Session.instance.user.isManager)
              Text('بعد موافقة المدير تصبح حالة الطالب "باشر".',
                  style: TextStyle(color: Colors.grey.shade600)),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
        FilledButton(
          onPressed: () {
            if (key.currentState!.validate()) Navigator.pop(c, true);
          },
          child: Text(Session.instance.user.isManager ? 'حفظ' : 'إرسال للمراجعة'),
        ),
      ],
    ),
  );
  if (ok != true || date == null || !context.mounted) return;
  await _send(context, s, ChangeType.returnToWork, {'returnDate': Timestamp.fromDate(date!)}, existing,
      done: 'سُجّلت المباشرة.', sent: 'أُرسل طلب المباشرة للمراجعة.');
}

/// The manager's change applies at once; anyone else's goes to review.
Future<void> _send(BuildContext context, Student s, ChangeType type, Map<String, dynamic> proposed,
    ChangeRequest? existing,
    {required String done, required String sent}) {
  final me = Session.instance.user;
  final repo = StudentRepo.instance;
  return runAction(
    context,
    () => me.isManager && existing == null
        ? repo.directChange(me, s, type: type, proposed: proposed)
        : repo.submitChange(me, s, type: type, proposed: proposed, existing: existing),
    success: me.isManager && existing == null ? done : sent,
  );
}
