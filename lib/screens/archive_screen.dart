import 'package:material_ui/material_ui.dart';

import '../core/session.dart';
import '../models/models.dart';
import '../services/student_repo.dart';
import '../widgets/common.dart';
import 'students_screen.dart';

class ArchiveScreen extends StatefulWidget {
  const ArchiveScreen({super.key});

  @override
  State<ArchiveScreen> createState() => _ArchiveScreenState();
}

class _ArchiveScreenState extends State<ArchiveScreen> {
  final _stream = StudentRepo.instance.archivedStudents();
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final me = Session.of(context).user;
    return StreamBuilder<List<Student>>(
      stream: _stream,
      builder: (context, snap) {
        final q = _query.trim();
        final list = (snap.data ?? const <Student>[])
            .where((s) => q.isEmpty || s.displayName.contains(q) || s.institution.contains(q))
            .toList()
          ..sort((a, b) => (b.updatedAt ?? DateTime(0)).compareTo(a.updatedAt ?? DateTime(0)));
        return ListView(padding: const EdgeInsets.all(20), children: [
          const Text('الأرشيف', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(
            me.isManager
                ? 'التسجيلات المحذوفة. افتح التسجيل لاسترجاعه.'
                : 'التسجيلات المحذوفة. الاسترجاع لمدير الشعبة فقط.',
            style: TextStyle(color: Colors.grey.shade700),
          ),
          const SizedBox(height: 12),
          TextField(
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'بحث بالاسم'),
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: 12),
          if (!snap.hasData)
            const Center(child: CircularProgressIndicator())
          else if (list.isEmpty)
            const EmptyState('الأرشيف فارغ.', icon: Icons.inventory_2_outlined)
          else
            for (final s in list)
              StudentCard(s,
                  extra: s.archiveReason == null
                      ? null
                      : Tooltip(message: 'سبب الحذف: ${s.archiveReason}', child: const Icon(Icons.info_outline))),
        ]);
      },
    );
  }
}
