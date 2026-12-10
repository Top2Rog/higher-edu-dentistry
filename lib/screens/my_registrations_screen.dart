import 'package:material_ui/material_ui.dart';

import '../core/formatters.dart';
import '../core/session.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import '../widgets/student_actions.dart';
import 'student_form_screen.dart';
import 'students_screen.dart';

/// The signed-in user's drafts, submitted and rejected registrations, and the
/// change requests they sent that are still open.
class MyRegistrationsScreen extends StatelessWidget {
  const MyRegistrationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = Session.of(context);
    final me = session.user;
    final mine = session.students.where((s) => s.createdBy == me.uid).toList();
    List<Student> by(RecordStatus st) => mine.where((s) => s.status == st).toList();
    final myRequests = session.requests.where((r) => r.requestedBy == me.uid).toList();
    final rejectedRequests = myRequests.where((r) => r.isRejected).toList();
    final pendingRequests = myRequests.where((r) => r.isPending).toList();
    final byId = {for (final s in session.students) s.id: s};

    Widget section(String title, List<Student> list, String empty) => SectionCard(
          title: '$title (${list.length})',
          child: list.isEmpty
              ? EmptyState(empty)
              : Column(children: [for (final s in list) StudentCard(s)]),
        );

    Widget requests(String title, List<ChangeRequest> list) => SectionCard(
          title: '$title (${list.length})',
          child: list.isEmpty
              ? const EmptyState('لا توجد طلبات.')
              : Column(children: [
                  for (final r in list)
                    Card(
                      color: r.isRejected ? Colors.red.shade50 : null,
                      child: ListTile(
                        onTap: () => openStudent(context, r.studentId),
                        title: Text('${r.type.label} · ${r.studentName}'),
                        subtitle: Text(r.isRejected
                            ? 'سبب الرفض: ${r.reason ?? '—'}'
                            : 'أُرسل في ${formatDateTime(r.requestedAt)}'),
                        trailing: r.isRejected && byId[r.studentId] != null
                            ? const Icon(Icons.chevron_left)
                            : const Pill('بانتظار المراجعة', color: Colors.orange),
                      ),
                    ),
                ]),
        );

    return Scaffold(
      floatingActionButton: me.mayAdd
          ? FloatingActionButton.extended(
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const StudentFormScreen())),
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('تسجيل طالب'),
            )
          : null,
      body: ListView(padding: const EdgeInsets.all(20), children: [
        const Text('تسجيلاتي', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 16),
        section('مرفوضة وتحتاج تعديلاً', by(RecordStatus.rejected), 'لا توجد تسجيلات مرفوضة.'),
        requests('طلبات مرفوضة', rejectedRequests),
        section('مسودات', by(RecordStatus.draft), 'لا توجد مسودات.'),
        section('بانتظار المراجعة', by(RecordStatus.pending), 'لا يوجد ما ينتظر المراجعة.'),
        requests('طلبات بانتظار المراجعة', pendingRequests),
        const SizedBox(height: 80),
      ]),
    );
  }
}
