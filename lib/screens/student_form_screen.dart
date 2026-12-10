import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';

import '../core/countries.dart';
import '../core/formatters.dart';
import '../core/session.dart';
import '../models/models.dart';
import '../services/student_repo.dart';
import '../widgets/attachments.dart';
import '../widgets/common.dart';
import '../widgets/employment_type_field.dart';

/// Add a registration, edit a draft/rejected one, or propose a change to an
/// approved one (which goes to the manager while the approved data stays live).
class StudentFormScreen extends StatefulWidget {
  const StudentFormScreen({super.key, this.student, this.request});

  final Student? student;
  final ChangeRequest? request; // a rejected edit request being resubmitted

  @override
  State<StudentFormScreen> createState() => _StudentFormScreenState();
}

class _StudentFormScreenState extends State<StudentFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _fullName = TextEditingController();
  late final _surname = TextEditingController();
  late final _institution = TextEditingController();
  late final _country = TextEditingController();
  StudyType _type = StudyType.masters;
  bool _inIraq = true;
  String _employment = '';
  DateTime? _start;
  int _years = 2;
  final List<NewAttachment> _newFiles = [];
  final Set<String> _remove = {};
  bool _busy = false;

  Student? get s => widget.student;
  bool get _isChange => s != null && s!.status == RecordStatus.approved;

  @override
  void initState() {
    super.initState();
    if (s != null) {
      final f = {...s!.fieldsMap(), ...?widget.request?.proposed};
      _fullName.text = f['fullName'];
      _surname.text = f['surname'];
      _type = StudyType.parse(f['studyType']);
      _inIraq = f['inIraq'] as bool;
      _country.text = f['country'] ?? '';
      _institution.text = f['institution'];
      _employment = (f['employmentType'] ?? '') as String;
      _start = dateOnly((f['startDate'] as Timestamp).toDate().toUtc());
      _years = f['durationYears'] as int;
      _remove.addAll(widget.request?.removeAttachmentIds ?? const []);
    }
  }

  Map<String, dynamic> get _fields => {
    'fullName': _fullName.text.trim(),
    'surname': _surname.text.trim(),
    'studyType': _type.name,
    'inIraq': _inIraq,
    'country': _inIraq ? '' : _country.text.trim(),
    'institution': _institution.text.trim(),
    'employmentType': _employment,
    'startDate': Timestamp.fromDate(_start!),
    'durationYears': _years,
  };

  Future<void> _save({required bool submit}) async {
    if (!_form.currentState!.validate() || _start == null) return;
    final me = Session.instance.user;
    final mgr = me.isManager;
    final repo = StudentRepo.instance;
    final fields = _fields;
    setState(() => _busy = true);

    bool ok;
    if (s == null) {
      ok = await runAction(
        context,
        () => repo.create(me, fields, submit: submit, files: _newFiles),
        success: mgr
            ? 'أُضيف التسجيل.'
            : submit
            ? 'أُرسل التسجيل للمراجعة.'
            : 'حُفظت المسودة.',
      );
    } else if (!_isChange) {
      final attachments = await repo.attachments(s!.id).first;
      if (!mounted) return;
      ok = await runAction(
        context,
        () => repo.updateUnapproved(
          me,
          s!,
          fields,
          submit: submit,
          files: _newFiles,
          remove: attachments.where((a) => _remove.contains(a.id)).toList(),
        ),
        success: mgr
            ? 'حُفظ التسجيل واعتُمد.'
            : submit
            ? 'أُرسل التسجيل للمراجعة.'
            : 'حُفظت التعديلات.',
      );
    } else {
      final current = s!.fieldsMap();
      final proposed = {
        for (final e in fields.entries)
          if (describeValue(e.key, current[e.key]) != describeValue(e.key, e.value)) e.key: e.value,
      };
      if (proposed.isEmpty && _newFiles.isEmpty && _remove.isEmpty) {
        setState(() => _busy = false);
        showMessage(context, 'لم تغيّر أي شيء.', error: true);
        return;
      }
      if (mgr) {
        final attachments = await repo.attachments(s!.id).first;
        if (!mounted) return;
        ok = await runAction(
          context,
          () => repo.directChange(
            me,
            s!,
            type: ChangeType.edit,
            proposed: proposed,
            files: _newFiles,
            remove: attachments.where((a) => _remove.contains(a.id)).toList(),
          ),
          success: 'حُفظت التعديلات.',
        );
      } else {
        ok = await runAction(
          context,
          () => repo.submitChange(
            me,
            s!,
            type: ChangeType.edit,
            proposed: proposed,
            existing: widget.request,
            files: _newFiles,
            removeAttachmentIds: _remove.toList(),
          ),
          success: 'أُرسل التعديل لمراجعة المدير. تبقى البيانات المعتمدة سارية حتى الموافقة.',
        );
      }
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final mgr = Session.instance.user.isManager;
    final title = s == null
        ? 'تسجيل طالب جديد'
        : _isChange && !mgr
        ? 'طلب تعديل: ${s!.displayName}'
        : 'تعديل: ${s!.displayName}';
    final rejection =
        widget.request?.reason ?? (s?.status == RecordStatus.rejected ? s?.rejectionReason : null);

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (rejection != null)
                      Card(
                        color: Colors.red.shade50,
                        child: ListTile(
                          leading: const Icon(Icons.report, color: Colors.red),
                          title: const Text('سبب الرفض'),
                          subtitle: Text(rejection),
                        ),
                      ),
                    if (_isChange && !mgr)
                      Card(
                        color: Colors.blue.shade50,
                        child: const ListTile(
                          leading: Icon(Icons.info_outline, color: Colors.blue),
                          title: Text('هذا تسجيل معتمد'),
                          subtitle: Text(
                            'يُرسل تعديلك لمراجعة المدير، وتبقى البيانات الحالية سارية حتى الموافقة.',
                          ),
                        ),
                      ),
                    SectionCard(title: 'بيانات الطالب', child: _fieldsColumn()),
                    SectionCard(title: 'المرفقات', child: _attachments()),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      alignment: WrapAlignment.end,
                      children: [
                        if (!_isChange && !mgr)
                          OutlinedButton.icon(
                            onPressed: _busy ? null : () => _save(submit: false),
                            icon: const Icon(Icons.save_outlined),
                            label: const Text('حفظ كمسودة'),
                          ),
                        FilledButton.icon(
                          onPressed: _busy ? null : () => _save(submit: true),
                          icon: _busy
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : Icon(mgr ? Icons.check : Icons.send),
                          label: Text(
                            mgr
                                ? 'حفظ'
                                : _isChange
                                ? 'إرسال التعديل للمراجعة'
                                : 'إرسال للمراجعة',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String? _required(String? v) => (v == null || v.trim().isEmpty) ? 'هذا الحقل مطلوب' : null;

  Widget _row(List<Widget> children) => LayoutBuilder(
    builder: (context, c) => c.maxWidth < 560
        ? Column(
            children: [
              for (final w in children) Padding(padding: const EdgeInsets.only(bottom: 12), child: w),
            ],
          )
        : Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0) const SizedBox(width: 12),
                  Expanded(child: children[i]),
                ],
              ],
            ),
          ),
  );

  Widget _fieldsColumn() {
    final end = _start == null ? null : addYears(_start!, _years + (s?.extensionYears ?? 0));
    return Column(
      children: [
        _row([
          TextFormField(
            controller: _fullName,
            decoration: const InputDecoration(labelText: 'الاسم الرباعي'),
            validator: (v) {
              if (_required(v) != null) return 'هذا الحقل مطلوب';
              if (v!.trim().split(RegExp(r'\s+')).length < 4) return 'اكتب الاسم الرباعي كاملاً';
              return null;
            },
          ),
          TextFormField(
            controller: _surname,
            decoration: const InputDecoration(labelText: 'اللقب'),
            validator: _required,
          ),
        ]),
        _row([
          DropdownButtonFormField<StudyType>(
            initialValue: _type,
            decoration: const InputDecoration(labelText: 'نوع الدراسة'),
            items: [for (final t in StudyType.values) DropdownMenuItem(value: t, child: Text(t.label))],
            onChanged: (v) => setState(() => _type = v ?? _type),
          ),
          DropdownButtonFormField<bool>(
            initialValue: _inIraq,
            decoration: const InputDecoration(labelText: 'مكان الدراسة'),
            items: const [
              DropdownMenuItem(value: true, child: Text('داخل العراق')),
              DropdownMenuItem(value: false, child: Text('خارج العراق')),
            ],
            onChanged: (v) => setState(() => _inIraq = v ?? true),
          ),
        ]),
        _row([
          if (!_inIraq)
            Autocomplete<String>(
              initialValue: TextEditingValue(text: _country.text),
              optionsBuilder: (v) =>
                  v.text.isEmpty ? countries : countries.where((c) => c.contains(v.text.trim())),
              onSelected: (v) => _country.text = v,
              fieldViewBuilder: (context, ctrl, focus, onSubmit) => TextFormField(
                controller: ctrl,
                focusNode: focus,
                decoration: const InputDecoration(labelText: 'الدولة'),
                onChanged: (v) => _country.text = v,
                validator: _required,
              ),
            ),
          TextFormField(
            controller: _institution,
            decoration: InputDecoration(labelText: _type == StudyType.board ? 'اسم المجلس' : 'اسم الجامعة'),
            validator: _required,
          ),
          EmploymentTypeField(value: _employment, onChanged: (v) => setState(() => _employment = v)),
        ]),
        _row([
          DateField(label: 'تاريخ بدء الدراسة', value: _start, onChanged: (v) => setState(() => _start = v)),
          DropdownButtonFormField<int>(
            initialValue: _years,
            decoration: const InputDecoration(labelText: 'مدة الدراسة المتوقعة'),
            items: [for (var i = 1; i <= 10; i++) DropdownMenuItem(value: i, child: Text(yearsLabel(i)))],
            onChanged: (v) => setState(() => _years = v ?? _years),
          ),
        ]),
        InputDecorator(
          decoration: const InputDecoration(labelText: 'تاريخ الانتهاء المتوقع (يُحسب تلقائياً)'),
          child: Text(
            end == null
                ? '—'
                : (s?.extensionYears ?? 0) > 0
                ? '${formatDate(end)}  (يشمل ${yearsLabel(s!.extensionYears)} تمديد)'
                : formatDate(end),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }

  late final Stream<List<AttachmentMeta>> _existing = s == null
      ? const Stream<List<AttachmentMeta>>.empty()
      : StudentRepo.instance.attachments(s!.id);

  Widget _attachments() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StreamBuilder<List<AttachmentMeta>>(
          stream: _existing,
          builder: (context, snap) {
            final list = snap.data ?? const [];
            return Column(
              children: [
                for (final a in list)
                  Opacity(
                    opacity: _remove.contains(a.id) ? 0.4 : 1,
                    child: AttachmentTile(
                      a,
                      trailing: a.state == 'pending'
                          ? null
                          : IconButton(
                              tooltip: _remove.contains(a.id) ? 'التراجع عن الحذف' : 'حذف',
                              icon: Icon(_remove.contains(a.id) ? Icons.undo : Icons.delete_outline),
                              onPressed: () => setState(
                                () => _remove.contains(a.id) ? _remove.remove(a.id) : _remove.add(a.id),
                              ),
                            ),
                    ),
                  ),
              ],
            );
          },
        ),
        for (final f in _newFiles) NewAttachmentTile(f, onRemove: () => setState(() => _newFiles.remove(f))),
        const SizedBox(height: 8),
        AddAttachmentButtons(onAdded: (f) => setState(() => _newFiles.add(f))),
        const SizedBox(height: 6),
        Text(
          'الصور تُضغط تلقائياً. حد ملف PDF الواحد 900 كيلوبايت.',
          style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
        ),
      ],
    );
  }
}
