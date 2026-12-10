import 'package:material_ui/material_ui.dart';

import '../core/formatters.dart';
import '../models/models.dart';
import '../services/student_repo.dart';
import '../widgets/common.dart';
import 'student_detail_screen.dart';

/// Manager only: every action in the system, newest first, with filters.
class AuditScreen extends StatefulWidget {
  const AuditScreen({super.key});

  @override
  State<AuditScreen> createState() => _AuditScreenState();
}

class _AuditScreenState extends State<AuditScreen> {
  final _stream = StudentRepo.instance.recentAudit();
  String? _actor;
  String? _action;
  DateTime? _from;
  DateTime? _to;

  @override
  Widget build(BuildContext context) => StreamBuilder<List<AuditEntry>>(
        stream: _stream,
        builder: (context, snap) {
          final all = snap.data ?? const <AuditEntry>[];
          final actors = {for (final e in all) e.actorId: e.actorName};
          final list = all.where((e) {
            if (_actor != null && e.actorId != _actor) return false;
            if (_action != null && e.action != _action) return false;
            final day = e.at == null ? null : dateOnly(e.at!);
            if (_from != null && (day == null || day.isBefore(_from!))) return false;
            if (_to != null && (day == null || day.isAfter(_to!))) return false;
            return true;
          }).toList();

          return ListView(padding: const EdgeInsets.all(20), children: [
            const Text('سجل التغييرات', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text('للقراءة فقط · آخر 500 عملية', style: TextStyle(color: Colors.grey.shade700)),
            const SizedBox(height: 12),
            Wrap(spacing: 12, runSpacing: 12, children: [
              SizedBox(
                width: 220,
                child: DropdownButtonFormField<String?>(
                  initialValue: _actor,
                  decoration: const InputDecoration(labelText: 'الموظف'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('الكل')),
                    for (final e in actors.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
                  ],
                  onChanged: (v) => setState(() => _actor = v),
                ),
              ),
              SizedBox(
                width: 240,
                child: DropdownButtonFormField<String?>(
                  initialValue: _action,
                  decoration: const InputDecoration(labelText: 'نوع العملية'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('الكل')),
                    for (final e in actionLabels.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
                  ],
                  onChanged: (v) => setState(() => _action = v),
                ),
              ),
              SizedBox(
                width: 190,
                child: _OptionalDate(label: 'من تاريخ', onChanged: (v) => setState(() => _from = v)),
              ),
              SizedBox(
                width: 190,
                child: _OptionalDate(label: 'إلى تاريخ', onChanged: (v) => setState(() => _to = v)),
              ),
            ]),
            const SizedBox(height: 16),
            if (!snap.hasData)
              const Center(child: CircularProgressIndicator())
            else if (list.isEmpty)
              const EmptyState('لا توجد عمليات مطابقة.')
            else
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(children: [
                    for (final e in list)
                      InkWell(
                        onTap: e.studentId == null
                            ? null
                            : () => Navigator.push(context,
                                MaterialPageRoute(builder: (_) => StudentDetailScreen(studentId: e.studentId!))),
                        child: AuditTile(e, showStudent: true),
                      ),
                  ]),
                ),
              ),
          ]);
        },
      );
}

/// Date filter: empty means no limit.
class _OptionalDate extends StatelessWidget {
  const _OptionalDate({required this.label, required this.onChanged});
  final String label;
  final ValueChanged<DateTime?> onChanged;

  @override
  Widget build(BuildContext context) => TextField(
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.right,
        decoration: InputDecoration(labelText: label, hintText: 'يوم/شهر/سنة'),
        onChanged: (v) => onChanged(v.trim().isEmpty ? null : parseDate(v)),
      );
}
