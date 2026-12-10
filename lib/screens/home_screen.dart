import 'package:material_ui/material_ui.dart';

import '../core/formatters.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import '../widgets/student_actions.dart';
import 'student_form_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = Session.of(context);
    final me = session.user;
    final live = session.live;
    int count(bool Function(Student) t) => live.where(t).length;

    final stats = <(String, int, Color, IconData)>[
      ('مستمر', count((s) => s.studyState == StudyState.studying), AppColors.green, Icons.school),
      (
        'تقترب مدته من الانتهاء',
        count((s) => s.studyState == StudyState.nearEnd),
        AppColors.amber,
        Icons.hourglass_bottom,
      ),
      ('انتهت مدته', count((s) => s.studyState == StudyState.ended), AppColors.red, Icons.alarm),
      ('باشر', count((s) => s.studyState == StudyState.returned), AppColors.grey, Icons.work_outline),
    ];
    final types = [
      for (final t in StudyType.values)
        (t.label, count((s) => s.studyType == t && s.status == RecordStatus.approved)),
    ];

    return Scaffold(
      floatingActionButton: me.mayAdd
          ? FloatingActionButton.extended(
              onPressed: () =>
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const StudentFormScreen())),
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('تسجيل طالب'),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 90),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(gradient: AppColors.gradient, borderRadius: BorderRadius.circular(20)),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'مرحباً ${me.name}',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${live.length} طالب في الدراسات العليا · ${formatDate(DateTime.now())}',
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.school_rounded, color: Colors.white24, size: 56),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final (label, n, color, icon) in stats) _StatCard(label, n, color, icon),
              if (me.isManager && session.reviewCount > 0)
                InkWell(
                  onTap: () => session.goTo(context, 'review'),
                  child: _StatCard('بانتظار مراجعتك', session.reviewCount, Colors.blue, Icons.fact_check),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final (label, n) in types)
                Chip(label: Text('$label: $n'), avatar: const Icon(Icons.menu_book, size: 16)),
            ],
          ),
          const SizedBox(height: 20),
          SectionCard(
            title: 'التنبيهات (${session.alerts.length})',
            child: session.alerts.isEmpty
                ? const EmptyState('لا توجد تنبيهات حالياً.', icon: Icons.notifications_none)
                : Column(children: [for (final s in session.alerts) _AlertTile(s)]),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard(this.label, this.value, this.color, this.icon);
  final String label;
  final int value;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 210,
    child: Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$value', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                  Text(label, style: TextStyle(color: Colors.grey.shade700, fontSize: 13)),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _AlertTile extends StatelessWidget {
  const _AlertTile(this.s);
  final Student s;

  @override
  Widget build(BuildContext context) {
    final me = Session.of(context).user;
    final ended = s.studyState == StudyState.ended;
    final color = ended ? AppColors.red : AppColors.amber;
    final text = ended
        ? 'انتهت مدة دراسته في ${formatDate(s.endDate)}'
        : 'تنتهي مدة دراسته في ${formatDate(s.endDate)} (بعد ${s.daysLeft} يوماً)';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        border: BorderDirectional(start: BorderSide(color: color, width: 4)),
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(8),
      ),
      child: ListTile(
        onTap: () => openStudent(context, s.id),
        leading: Icon(ended ? Icons.alarm : Icons.hourglass_bottom, color: color),
        title: Text(
          '${s.displayName} · ${s.studyType.label}',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(text),
        trailing: s.hasPendingChange
            ? const Pill('يوجد طلب بانتظار المراجعة', color: Colors.blue)
            : ended && canRequestChange(me, s)
            ? Wrap(
                spacing: 8,
                children: [
                  OutlinedButton(onPressed: () => requestExtension(context, s), child: const Text('تمديد')),
                  FilledButton(onPressed: () => requestReturn(context, s), child: const Text('مباشرة')),
                ],
              )
            : null,
      ),
    );
  }
}
