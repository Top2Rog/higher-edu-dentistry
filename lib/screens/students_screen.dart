import 'package:material_ui/material_ui.dart';

import '../core/formatters.dart';
import '../core/session.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import '../widgets/student_actions.dart';
import 'student_form_screen.dart';

/// Approved registrations, with search and filters.
class StudentsScreen extends StatefulWidget {
  const StudentsScreen({super.key});

  @override
  State<StudentsScreen> createState() => _StudentsScreenState();
}

class _StudentsScreenState extends State<StudentsScreen> {
  String _query = '';
  StudyType? _type;
  bool? _inIraq;
  StudyState? _state;

  @override
  Widget build(BuildContext context) {
    final session = Session.of(context);
    final q = _query.trim();
    final list = session.live.where((s) {
      if (q.isNotEmpty && !s.displayName.contains(q) && !s.institution.contains(q)) return false;
      if (_type != null && s.studyType != _type) return false;
      if (_inIraq != null && s.inIraq != _inIraq) return false;
      if (_state != null && s.studyState != _state) return false;
      return true;
    }).toList()
      ..sort((a, b) => a.endDate.compareTo(b.endDate));

    return Scaffold(
      floatingActionButton: session.user.mayAdd
          ? FloatingActionButton.extended(
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const StudentFormScreen())),
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('تسجيل طالب'),
            )
          : null,
      body: ListView(padding: const EdgeInsets.all(20), children: [
        const Text('الطلاب', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        TextField(
          decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search), hintText: 'بحث بالاسم أو الجامعة أو المجلس'),
          onChanged: (v) => setState(() => _query = v),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 12, runSpacing: 8, children: [
          _Filter<StudyType>(
            label: 'نوع الدراسة',
            value: _type,
            options: {for (final t in StudyType.values) t: t.label},
            onChanged: (v) => setState(() => _type = v),
          ),
          _Filter<bool>(
            label: 'مكان الدراسة',
            value: _inIraq,
            options: const {true: 'داخل العراق', false: 'خارج العراق'},
            onChanged: (v) => setState(() => _inIraq = v),
          ),
          _Filter<StudyState>(
            label: 'الحالة',
            value: _state,
            options: {for (final s in StudyState.values) s: s.label},
            onChanged: (v) => setState(() => _state = v),
          ),
        ]),
        const SizedBox(height: 8),
        Text('${list.length} طالب', style: TextStyle(color: Colors.grey.shade700)),
        const SizedBox(height: 8),
        if (list.isEmpty)
          const EmptyState('لا توجد نتائج.')
        else
          for (final s in list) StudentCard(s),
        const SizedBox(height: 80),
      ]),
    );
  }
}

class _Filter<T> extends StatelessWidget {
  const _Filter({required this.label, required this.value, required this.options, required this.onChanged});
  final String label;
  final T? value;
  final Map<T, String> options;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 230,
        child: DropdownButtonFormField<T?>(
          initialValue: value,
          decoration: InputDecoration(labelText: label),
          items: [
            const DropdownMenuItem(value: null, child: Text('الكل')),
            for (final e in options.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: onChanged,
        ),
      );
}

/// One registration in a list.
class StudentCard extends StatelessWidget {
  const StudentCard(this.s, {super.key, this.extra});
  final Student s;
  final Widget? extra;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(
          onTap: () => openStudent(context, s.id),
          title: Text(s.displayName, style: const TextStyle(fontWeight: FontWeight.bold)),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text([
              s.studyType.label,
              s.institution,
              s.placeLabel,
              s.status == RecordStatus.returned
                  ? 'باشر في ${formatDate(s.returnDate)}'
                  : 'ينتهي في ${formatDate(s.endDate)}',
            ].join(' · ')),
          ),
          trailing: Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            if (s.hasPendingChange) const Pill('طلب بانتظار المراجعة', color: Colors.blue),
            studentStatusPill(s),
            ?extra,
          ]),
        ),
      );
}
