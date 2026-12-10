import 'package:material_ui/material_ui.dart';

import '../core/formatters.dart';
import '../core/session.dart';
import '../models/models.dart';
import '../services/student_repo.dart';
import '../widgets/attachments.dart';
import '../widgets/common.dart';
import '../widgets/student_actions.dart';
import 'student_form_screen.dart';

class StudentDetailScreen extends StatefulWidget {
  const StudentDetailScreen({super.key, required this.studentId});
  final String studentId;

  @override
  State<StudentDetailScreen> createState() => _StudentDetailScreenState();
}

class _StudentDetailScreenState extends State<StudentDetailScreen> {
  final _repo = StudentRepo.instance;
  late final _student = _repo.student(widget.studentId);
  late final _attachments = _repo.attachments(widget.studentId);
  late final _extensions = _repo.extensions(widget.studentId);
  late final _history = _repo.studentHistory(widget.studentId);

  @override
  Widget build(BuildContext context) => StreamBuilder<Student?>(
        stream: _student,
        builder: (context, snap) {
          final s = snap.data;
          return Scaffold(
            appBar: AppBar(title: Text(s?.displayName ?? 'بيانات الطالب')),
            body: !snap.hasData
                ? const Center(child: CircularProgressIndicator())
                : s == null
                    ? const EmptyState('التسجيل غير موجود.')
                    : _body(context, s),
          );
        },
      );

  Widget _body(BuildContext context, Student s) {
    final session = Session.of(context);
    final req = session.requestFor(s);
    return ListView(padding: const EdgeInsets.all(20), children: [
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _header(s),
            const SizedBox(height: 12),
            if (s.archived) _banner(Colors.grey, Icons.inventory_2, 'هذا التسجيل في الأرشيف', s.archiveReason),
            if (s.status == RecordStatus.rejected)
              _banner(Colors.red, Icons.report, 'رُفض التسجيل', s.rejectionReason),
            if (req != null) _RequestCard(request: req, student: s),
            _actions(context, s),
            const SizedBox(height: 12),
            SectionCard(
              title: 'بيانات الدراسة',
              child: Column(children: [
                InfoRow('الاسم الرباعي', s.fullName),
                InfoRow('اللقب', s.surname),
                InfoRow('نوع الدراسة', s.studyType.label),
                InfoRow('مكان الدراسة', s.placeLabel),
                InfoRow(s.institutionLabel, s.institution),
                InfoRow('نوع التعيين', s.employmentType.isEmpty ? '—' : s.employmentType),
                InfoRow('تاريخ بدء الدراسة', formatDate(s.startDate)),
                InfoRow('مدة الدراسة المتوقعة', yearsLabel(s.durationYears)),
                if (s.extensionYears > 0) InfoRow('مجموع التمديد', yearsLabel(s.extensionYears)),
                InfoRow('تاريخ الانتهاء المتوقع', formatDate(s.endDate)),
                if (s.returnDate != null) InfoRow('تاريخ المباشرة', formatDate(s.returnDate)),
                InfoRow('تاريخ التسجيل', formatDateTime(s.createdAt)),
                InfoRow('أضافه', s.createdByName),
                if (s.updatedByName.isNotEmpty)
                  InfoRow('آخر تعديل', '${s.updatedByName} · ${formatDateTime(s.updatedAt)}'),
              ]),
            ),
            StreamBuilder<List<Extension>>(
              stream: _extensions,
              builder: (context, snap) {
                final list = snap.data ?? const [];
                if (list.isEmpty) return const SizedBox.shrink();
                return SectionCard(
                  title: 'التمديدات (${list.length})',
                  child: Column(children: [
                    for (final (i, e) in list.indexed)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(child: Text('${i + 1}')),
                        title: Text(yearsLabel(e.years)),
                        subtitle: Text('اعتُمد في ${formatDate(e.approvedAt)} · طلبه ${e.requestedByName}'),
                      ),
                  ]),
                );
              },
            ),
            StreamBuilder<List<AttachmentMeta>>(
              stream: _attachments,
              builder: (context, snap) {
                final list = snap.data ?? const [];
                return SectionCard(
                  title: 'المرفقات (${list.length})',
                  child: list.isEmpty
                      ? const EmptyState('لا توجد مرفقات.', icon: Icons.attach_file)
                      : Column(children: [for (final a in list) AttachmentTile(a)]),
                );
              },
            ),
            StreamBuilder<List<AuditEntry>>(
              stream: _history,
              builder: (context, snap) => SectionCard(
                title: 'السجل الزمني',
                child: Column(children: [for (final e in snap.data ?? const <AuditEntry>[]) AuditTile(e)]),
              ),
            ),
          ]),
        ),
      ),
    ]);
  }

  Widget _header(Student s) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            CircleAvatar(radius: 26, child: Text(s.fullName.isEmpty ? '?' : s.fullName.characters.first)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.displayName, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                Text('${s.studyType.label} · ${s.institution}', style: TextStyle(color: Colors.grey.shade700)),
              ]),
            ),
            studentStatusPill(s),
          ]),
        ),
      );

  Widget _banner(Color color, IconData icon, String title, String? text) => Card(
        color: color.withValues(alpha: 0.08),
        child: ListTile(
          leading: Icon(icon, color: color),
          title: Text(title, style: TextStyle(color: color, fontWeight: FontWeight.bold)),
          subtitle: text == null ? null : Text('السبب: $text'),
        ),
      );

  Widget _actions(BuildContext context, Student s) {
    final me = Session.of(context).user;
    final repo = StudentRepo.instance;
    final unapproved = s.status == RecordStatus.draft || s.status == RecordStatus.rejected;
    final canEditUnapproved =
        !s.archived && unapproved && (me.mayEdit || (me.owns(s.createdBy) && me.mayAdd));
    final buttons = <Widget>[
      if (canEditUnapproved)
        FilledButton.icon(
          onPressed: () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => StudentFormScreen(student: s))),
          icon: const Icon(Icons.edit),
          label: Text(s.status == RecordStatus.rejected ? 'تعديل وإعادة إرسال' : 'تعديل'),
        ),
      if (canEditUnapproved && s.status == RecordStatus.draft)
        OutlinedButton.icon(
          onPressed: () => runAction(
              context, () => repo.updateUnapproved(me, s, s.fieldsMap(), submit: true),
              success: 'أُرسل التسجيل للمراجعة.'),
          icon: const Icon(Icons.send),
          label: const Text('إرسال للمراجعة'),
        ),
      if (me.isManager && !s.archived && s.status == RecordStatus.pending) ...[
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
      ],
      if (canRequestChange(me, s)) ...[
        FilledButton.icon(
          onPressed: () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => StudentFormScreen(student: s))),
          icon: const Icon(Icons.edit),
          label: Text(me.isManager ? 'تعديل' : 'طلب تعديل'),
        ),
        OutlinedButton.icon(
          onPressed: () => requestExtension(context, s),
          icon: const Icon(Icons.update),
          label: const Text('تمديد'),
        ),
        OutlinedButton.icon(
          onPressed: () => requestReturn(context, s),
          icon: const Icon(Icons.work_outline),
          label: const Text('مباشرة'),
        ),
      ],
      if (me.mayDelete && !s.archived && !s.hasPendingChange)
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
          onPressed: () async {
            final reason =
                await reasonDialog(context, 'نقل إلى الأرشيف', label: 'سبب الحذف', ok: 'نقل إلى الأرشيف');
            if (reason != null && context.mounted) {
              final ok = await runAction(context, () => repo.archive(me, s, reason),
                  success: 'نُقل التسجيل إلى الأرشيف.');
              if (ok && context.mounted) Navigator.pop(context);
            }
          },
          icon: const Icon(Icons.delete_outline),
          label: const Text('حذف (نقل إلى الأرشيف)'),
        ),
      if (me.isManager && s.archived)
        FilledButton.icon(
          onPressed: () => runAction(context, () => repo.restore(me, s), success: 'استُرجع التسجيل.'),
          icon: const Icon(Icons.restore),
          label: const Text('استرجاع من الأرشيف'),
        ),
    ];
    if (buttons.isEmpty) return const SizedBox.shrink();
    return Wrap(spacing: 8, runSpacing: 8, children: buttons);
  }
}

/// A change request on an approved registration: what changes, and the
/// buttons for whoever acts next.
class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.request, required this.student});
  final ChangeRequest request;
  final Student student;

  @override
  Widget build(BuildContext context) {
    final me = Session.of(context).user;
    final repo = StudentRepo.instance;
    final r = request;
    final rejected = r.isRejected;
    final color = rejected ? Colors.red : Colors.blue;
    return Card(
      color: color.withValues(alpha: 0.06),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(rejected ? Icons.report : Icons.pending_actions, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                rejected ? 'رُفض طلب ${r.type.label}' : 'طلب ${r.type.label} بانتظار المراجعة',
                style: TextStyle(color: color, fontWeight: FontWeight.bold),
              ),
            ),
            Text('${r.requestedByName} · ${formatDateTime(r.requestedAt)}',
                style: TextStyle(color: Colors.grey.shade700, fontSize: 12)),
          ]),
          if (rejected && r.reason != null)
            Padding(padding: const EdgeInsets.only(top: 8), child: Text('سبب الرفض: ${r.reason}')),
          const SizedBox(height: 8),
          const Text('البيانات المعتمدة تبقى سارية حتى الموافقة.', style: TextStyle(fontSize: 12)),
          const SizedBox(height: 8),
          ChangesTable([
            ...repo.describeProposal(r.type, student, r.proposed),
            if (r.newAttachmentIds.isNotEmpty)
              {'field': 'المرفقات', 'before': '—', 'after': 'إضافة ${r.newAttachmentIds.length} مرفق'},
            if (r.removeAttachmentIds.isNotEmpty)
              {'field': 'المرفقات', 'before': '—', 'after': 'حذف ${r.removeAttachmentIds.length} مرفق'},
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (me.isManager && r.isPending) ...[
              FilledButton.icon(
                onPressed: () => runAction(context, () => repo.approveChange(me, r, student),
                    success: 'اعتُمد الطلب.'),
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
            ],
            if (rejected && me.mayEdit) ...[
              FilledButton.icon(
                onPressed: () => resubmitRequest(context, r, student),
                icon: const Icon(Icons.edit),
                label: const Text('تعديل وإعادة إرسال'),
              ),
              OutlinedButton(
                onPressed: () async {
                  if (await confirmDialog(context, 'إلغاء الطلب',
                          'يُلغى الطلب وتبقى البيانات المعتمدة كما هي.') &&
                      context.mounted) {
                    await runAction(context, () => repo.cancelChange(me, r), success: 'أُلغي الطلب.');
                  }
                },
                child: const Text('إلغاء الطلب'),
              ),
            ],
          ]),
        ]),
      ),
    );
  }
}

/// Opens the right editor for a rejected request so it can be fixed and resent.
void resubmitRequest(BuildContext context, ChangeRequest r, Student s) {
  switch (r.type) {
    case ChangeType.edit:
      Navigator.push(context,
          MaterialPageRoute(builder: (_) => StudentFormScreen(student: s, request: r)));
    case ChangeType.extension:
      requestExtension(context, s, existing: r);
    case ChangeType.returnToWork:
      requestReturn(context, s, existing: r);
  }
}

/// One audit-log line, with its field changes.
class AuditTile extends StatelessWidget {
  const AuditTile(this.e, {super.key, this.showStudent = false});
  final AuditEntry e;
  final bool showStudent;

  @override
  Widget build(BuildContext context) {
    final subject = [
      if (showStudent && e.studentName != null) e.studentName!,
      if (e.targetName != null) e.targetName!,
      if (e.note != null) e.note!,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Padding(
          padding: EdgeInsets.only(top: 4),
          child: Icon(Icons.circle, size: 10, color: Colors.green),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text.rich(TextSpan(children: [
              TextSpan(text: e.actionLabel, style: const TextStyle(fontWeight: FontWeight.bold)),
              if (subject.isNotEmpty) TextSpan(text: ' — $subject'),
            ])),
            Text('${e.actorName} (${e.actorRole}) · ${formatDateTime(e.at)}',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
            if (e.reason != null) Text('السبب: ${e.reason}', style: const TextStyle(fontSize: 13)),
            if (e.changes.isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 6), child: ChangesTable(e.changes)),
          ]),
        ),
      ]),
    );
  }
}
