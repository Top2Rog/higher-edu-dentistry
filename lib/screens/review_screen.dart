import 'package:material_ui/material_ui.dart';

import '../core/formatters.dart';
import '../core/session.dart';
import '../models/models.dart';
import '../services/student_repo.dart';
import '../widgets/common.dart';
import '../widgets/student_actions.dart';

/// Manager's queue: new registrations and changes waiting for a decision.
class ReviewScreen extends StatelessWidget {
  const ReviewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = Session.of(context);
    final records = session.pendingRecords;
    final requests = session.pendingRequests;
    final byId = {for (final s in session.students) s.id: s};

    return ListView(padding: const EdgeInsets.all(20), children: [
      const Text('المراجعة', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
      const SizedBox(height: 16),
      SectionCard(
        title: 'تسجيلات جديدة (${records.length})',
        child: records.isEmpty
            ? const EmptyState('لا توجد تسجيلات بانتظار المراجعة.')
            : Column(children: [for (final s in records) _RecordReview(s)]),
      ),
      SectionCard(
        title: 'تعديلات وتمديدات ومباشرات (${requests.length})',
        child: requests.isEmpty
            ? const EmptyState('لا توجد طلبات بانتظار المراجعة.')
            : Column(children: [
                for (final r in requests)
                  if (byId[r.studentId] != null) _RequestReview(r, byId[r.studentId]!),
              ]),
      ),
    ]);
  }
}

class _RecordReview extends StatelessWidget {
  const _RecordReview(this.s);
  final Student s;

  @override
  Widget build(BuildContext context) {
    final me = Session.of(context).user;
    final repo = StudentRepo.instance;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(s.displayName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 4),
          Text([
            s.studyType.label,
            s.placeLabel,
            '${s.institutionLabel}: ${s.institution}',
            'البدء ${formatDate(s.startDate)}',
            yearsLabel(s.durationYears),
            'الانتهاء ${formatDate(s.endDate)}',
          ].join(' · ')),
          Text('أدخله ${s.createdByName}', style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            FilledButton.icon(
              onPressed: () => runAction(context, () => repo.approveRecord(me, s), success: 'اعتُمد التسجيل.'),
              icon: const Icon(Icons.check),
              label: const Text('موافقة'),
            ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
              onPressed: () async {
                final reason = await reasonDialog(context, 'رفض التسجيل', label: 'سبب الرفض', ok: 'رفض');
                if (reason != null && context.mounted) {
                  await runAction(context, () => repo.rejectRecord(me, s, reason),
                      success: 'رُفض التسجيل وأُعيد للموظف.');
                }
              },
              icon: const Icon(Icons.close),
              label: const Text('رفض'),
            ),
            TextButton(onPressed: () => openStudent(context, s.id), child: const Text('التفاصيل والمرفقات')),
          ]),
        ]),
      ),
    );
  }
}

class _RequestReview extends StatelessWidget {
  const _RequestReview(this.r, this.s);
  final ChangeRequest r;
  final Student s;

  @override
  Widget build(BuildContext context) {
    final me = Session.of(context).user;
    final repo = StudentRepo.instance;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${r.type.label} · ${s.displayName}',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          Text('طلبه ${r.requestedByName} في ${formatDateTime(r.requestedAt)}',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
          const SizedBox(height: 8),
          ChangesTable([
            ...repo.describeProposal(r.type, s, r.proposed),
            if (r.newAttachmentIds.isNotEmpty)
              {'field': 'المرفقات', 'before': '—', 'after': 'إضافة ${r.newAttachmentIds.length} مرفق'},
            if (r.removeAttachmentIds.isNotEmpty)
              {'field': 'المرفقات', 'before': '—', 'after': 'حذف ${r.removeAttachmentIds.length} مرفق'},
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            FilledButton.icon(
              onPressed: () => runAction(context, () => repo.approveChange(me, r, s), success: 'اعتُمد الطلب.'),
              icon: const Icon(Icons.check),
              label: const Text('موافقة'),
            ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
              onPressed: () async {
                final reason = await reasonDialog(context, 'رفض الطلب', label: 'سبب الرفض', ok: 'رفض');
                if (reason != null && context.mounted) {
                  await runAction(context, () => repo.rejectChange(me, r, reason),
                      success: 'رُفض الطلب وأُعيد للموظف.');
                }
              },
              icon: const Icon(Icons.close),
              label: const Text('رفض'),
            ),
            TextButton(onPressed: () => openStudent(context, s.id), child: const Text('التفاصيل والمرفقات')),
          ]),
        ]),
      ),
    );
  }
}
