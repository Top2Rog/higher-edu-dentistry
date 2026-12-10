import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/formatters.dart';
import '../models/models.dart';
import 'audit.dart';

/// New attachment chosen in a form, not yet saved.
class NewAttachment {
  NewAttachment({required this.fileName, required this.mimeType, required this.bytes});
  final String fileName;
  final String mimeType;
  final Uint8List bytes;
}

/// All reads and writes of registrations. Every write is a batch that also
/// adds its audit-log entry, so a change and its log line land together.
class StudentRepo {
  StudentRepo._();
  static final instance = StudentRepo._();

  final _db = FirebaseFirestore.instance;
  CollectionReference<Map<String, dynamic>> get _students => _db.collection('students');
  CollectionReference<Map<String, dynamic>> get _requests => _db.collection('changeRequests');
  CollectionReference<Map<String, dynamic>> get _files => _db.collection('attachmentFiles');
  CollectionReference<Map<String, dynamic>> get _audit => _db.collection('auditLog');
  CollectionReference<Map<String, dynamic>> _attachments(String id) =>
      _students.doc(id).collection('attachments');

  // ───────────── Streams ─────────────

  Stream<List<Student>> activeStudents() => _students
      .where('archived', isEqualTo: false)
      .snapshots()
      .map((s) => s.docs.map(Student.fromDoc).toList());

  Stream<List<Student>> archivedStudents() => _students
      .where('archived', isEqualTo: true)
      .snapshots()
      .map((s) => s.docs.map(Student.fromDoc).toList());

  Stream<Student?> student(String id) =>
      _students.doc(id).snapshots().map((s) => s.exists ? Student.fromDoc(s) : null);

  /// Requests waiting for review, or returned to staff after rejection.
  Stream<List<ChangeRequest>> openRequests() => _requests
      .where('status', whereIn: ['pending', 'rejected'])
      .snapshots()
      .map((s) => s.docs.map(ChangeRequest.fromDoc).toList());

  Stream<ChangeRequest?> request(String id) =>
      _requests.doc(id).snapshots().map((s) => s.exists ? ChangeRequest.fromDoc(s) : null);

  Stream<List<AttachmentMeta>> attachments(String studentId) => _attachments(studentId)
      .snapshots()
      .map((s) => s.docs.map(AttachmentMeta.fromDoc).toList()
        ..sort((a, b) => (a.uploadedAt ?? DateTime(0)).compareTo(b.uploadedAt ?? DateTime(0))));

  Stream<List<Extension>> extensions(String studentId) => _students
      .doc(studentId)
      .collection('extensions')
      .snapshots()
      .map((s) => s.docs.map(Extension.fromDoc).toList()
        ..sort((a, b) => (a.approvedAt ?? DateTime(0)).compareTo(b.approvedAt ?? DateTime(0))));

  Stream<List<AuditEntry>> studentHistory(String studentId) => _audit
      .where('studentId', isEqualTo: studentId)
      .snapshots()
      .map((s) => s.docs.map(AuditEntry.fromDoc).toList()
        ..sort((a, b) => (b.at ?? DateTime.now()).compareTo(a.at ?? DateTime.now())));

  Stream<List<AuditEntry>> recentAudit({int limit = 500}) => _audit
      .orderBy('at', descending: true)
      .limit(limit)
      .snapshots()
      .map((s) => s.docs.map(AuditEntry.fromDoc).toList());

  Future<Uint8List> attachmentBytes(String attachmentId) async {
    final doc = await _files.doc(attachmentId).get();
    final blob = doc.data()?['data'] as Blob?;
    return blob?.bytes ?? Uint8List(0);
  }

  // ───────────── New registrations (draft → pending → approved / rejected) ─────────────

  Map<String, dynamic> _withEnd(Map<String, dynamic> fields, int extensionYears) {
    final start = (fields['startDate'] as Timestamp).toDate().toUtc();
    final end = addYears(dateOnly(start), (fields['durationYears'] as int) + extensionYears);
    return {...fields, 'endDate': Timestamp.fromDate(end)};
  }

  void _addAttachments(WriteBatch batch, AppUser me, String studentId, String studentName,
      List<NewAttachment> files, String state, List<String> idsOut) {
    for (final f in files) {
      final ref = _attachments(studentId).doc();
      idsOut.add(ref.id);
      batch.set(ref, {
        'fileName': f.fileName,
        'mimeType': f.mimeType,
        'sizeBytes': f.bytes.length,
        'state': state,
        'uploadedBy': me.uid,
        'uploadedByName': me.name,
        'uploadedAt': FieldValue.serverTimestamp(),
      });
      batch.set(_files.doc(ref.id), {
        'studentId': studentId,
        'uploadedBy': me.uid,
        'data': Blob(f.bytes),
      });
      if (state == 'active') {
        batch.set(
            _audit.doc(),
            auditDoc(me, 'attachment_add',
                studentId: studentId, studentName: studentName, note: f.fileName));
      }
    }
  }

  Future<String> create(AppUser me, Map<String, dynamic> fields,
      {required bool submit, List<NewAttachment> files = const []}) async {
    final ref = _students.doc();
    final name = '${fields['fullName']} ${fields['surname']}';
    final batch = _db.batch();
    batch.set(ref, {
      ..._withEnd(fields, 0),
      'extensionYears': 0,
      'status': submit ? 'pending' : 'draft',
      'hasPendingChange': false,
      'archived': false,
      'createdBy': me.uid,
      'createdByName': me.name,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.set(_audit.doc(),
        auditDoc(me, 'create', studentId: ref.id, studentName: name, changes: diffFields({}, fields)));
    if (submit) batch.set(_audit.doc(), auditDoc(me, 'submit', studentId: ref.id, studentName: name));
    _addAttachments(batch, me, ref.id, name, files, 'active', []);
    await batch.commit();
    return ref.id;
  }

  /// Edits a draft or rejected registration in place.
  Future<void> updateUnapproved(AppUser me, Student s, Map<String, dynamic> fields,
      {required bool submit,
      List<NewAttachment> files = const [],
      List<AttachmentMeta> remove = const []}) async {
    final name = '${fields['fullName']} ${fields['surname']}';
    final batch = _db.batch();
    batch.update(_students.doc(s.id), {
      ..._withEnd(fields, 0),
      'status': submit ? 'pending' : s.status.name,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    final changes = diffFields(s.fieldsMap(), fields);
    if (changes.isNotEmpty) {
      batch.set(_audit.doc(),
          auditDoc(me, 'update', studentId: s.id, studentName: name, changes: changes));
    }
    if (submit) batch.set(_audit.doc(), auditDoc(me, 'submit', studentId: s.id, studentName: name));
    _addAttachments(batch, me, s.id, name, files, 'active', []);
    for (final a in remove) {
      batch.delete(_attachments(s.id).doc(a.id));
      batch.delete(_files.doc(a.id));
      batch.set(_audit.doc(),
          auditDoc(me, 'attachment_remove', studentId: s.id, studentName: name, note: a.fileName));
    }
    await batch.commit();
  }

  Future<void> approveRecord(AppUser me, Student s) async {
    final batch = _db.batch();
    batch.update(_students.doc(s.id), {
      'status': 'approved',
      'rejectionReason': FieldValue.delete(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.set(_audit.doc(), auditDoc(me, 'approve', studentId: s.id, studentName: s.displayName));
    await batch.commit();
  }

  Future<void> rejectRecord(AppUser me, Student s, String reason) async {
    final batch = _db.batch();
    batch.update(_students.doc(s.id), {
      'status': 'rejected',
      'rejectionReason': reason,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.set(_audit.doc(),
        auditDoc(me, 'reject', studentId: s.id, studentName: s.displayName, reason: reason));
    await batch.commit();
  }

  // ───────────── Changes to approved registrations ─────────────

  /// Creates (or, when [existing] is given, resubmits) a change request.
  /// The approved record stays live until the manager decides.
  Future<void> submitChange(
    AppUser me,
    Student s, {
    required ChangeType type,
    required Map<String, dynamic> proposed,
    ChangeRequest? existing,
    List<NewAttachment> files = const [],
    List<String> removeAttachmentIds = const [],
  }) async {
    final batch = _db.batch();
    final ref = existing == null ? _requests.doc() : _requests.doc(existing.id);
    final current = <String, dynamic>{
      for (final k in proposed.keys) k: s.fieldsMap()[k],
    };
    final newIds = <String>[...?existing?.newAttachmentIds];
    _addAttachments(batch, me, s.id, s.displayName, files, 'pending', newIds);

    final data = {
      'studentId': s.id,
      'studentName': s.displayName,
      'type': type.name,
      'proposed': proposed,
      'current': current,
      'status': 'pending',
      'reason': FieldValue.delete(),
      'newAttachmentIds': newIds,
      'removeAttachmentIds': removeAttachmentIds,
      'requestedBy': me.uid,
      'requestedByName': me.name,
      'requestedAt': FieldValue.serverTimestamp(),
    };
    if (existing == null) {
      data.remove('reason');
      batch.set(ref, data);
      batch.update(_students.doc(s.id), {
        'hasPendingChange': true,
        'pendingChangeId': ref.id,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } else {
      batch.update(ref, data);
    }

    final changes = [
      ...describeProposal(type, s, proposed),
      if (files.isNotEmpty) change('المرفقات', '—', 'إضافة: ${files.map((f) => f.fileName).join('، ')}'),
      if (removeAttachmentIds.isNotEmpty)
        change('المرفقات', '—', 'حذف ${removeAttachmentIds.length} مرفق'),
    ];
    batch.set(
        _audit.doc(),
        auditDoc(me, existing == null ? 'request_change' : 'resubmit_change',
            studentId: s.id, studentName: s.displayName, note: type.label, changes: changes));
    await batch.commit();
  }

  List<Map<String, dynamic>> describeProposal(
      ChangeType type, Student s, Map<String, dynamic> proposed) {
    switch (type) {
      case ChangeType.edit:
        return diffFields(s.fieldsMap(), proposed);
      case ChangeType.extension:
        final years = proposed['years'] as int;
        return [
          change('مدة التمديد', '—', yearsLabel(years)),
          change('تاريخ الانتهاء المتوقع', formatDate(s.endDate),
              formatDate(addYears(s.startDate, s.durationYears + s.extensionYears + years))),
        ];
      case ChangeType.returnToWork:
        return [
          change('تاريخ المباشرة', '—',
              describeValue('returnDate', proposed['returnDate'])),
        ];
    }
  }

  Future<void> cancelChange(AppUser me, ChangeRequest r) async {
    final batch = _db.batch();
    batch.update(_requests.doc(r.id), {'status': 'cancelled'});
    batch.update(_students.doc(r.studentId), {
      'hasPendingChange': false,
      'pendingChangeId': FieldValue.delete(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    for (final id in r.newAttachmentIds) {
      batch.delete(_attachments(r.studentId).doc(id));
      batch.delete(_files.doc(id));
    }
    batch.set(_audit.doc(),
        auditDoc(me, 'cancel_change', studentId: r.studentId, studentName: r.studentName, note: r.type.label));
    await batch.commit();
  }

  Future<void> approveChange(AppUser me, ChangeRequest r, Student s) async {
    final batch = _db.batch();
    final studentRef = _students.doc(s.id);
    final update = <String, dynamic>{
      'hasPendingChange': false,
      'pendingChangeId': FieldValue.delete(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
    final changes = describeProposal(r.type, s, r.proposed);

    switch (r.type) {
      case ChangeType.edit:
        final merged = {...s.fieldsMap(), ...r.proposed};
        update.addAll(_withEnd(merged, s.extensionYears));
      case ChangeType.extension:
        final years = r.proposed['years'] as int;
        final total = s.extensionYears + years;
        update['extensionYears'] = total;
        update['endDate'] =
            Timestamp.fromDate(addYears(s.startDate, s.durationYears + total));
        batch.set(studentRef.collection('extensions').doc(), {
          'years': years,
          'requestedBy': r.requestedBy,
          'requestedByName': r.requestedByName,
          'approvedBy': me.uid,
          'approvedAt': FieldValue.serverTimestamp(),
        });
      case ChangeType.returnToWork:
        update['status'] = 'returned';
        update['returnDate'] = r.proposed['returnDate'];
    }
    batch.update(studentRef, update);

    for (final id in r.newAttachmentIds) {
      batch.update(_attachments(s.id).doc(id), {'state': 'active'});
    }
    for (final id in r.removeAttachmentIds) {
      batch.delete(_attachments(s.id).doc(id));
      batch.delete(_files.doc(id));
    }
    batch.update(_requests.doc(r.id), {
      'status': 'approved',
      'reviewedBy': me.uid,
      'reviewedAt': FieldValue.serverTimestamp(),
    });
    batch.set(
        _audit.doc(),
        auditDoc(me, 'approve_change',
            studentId: s.id, studentName: s.displayName, note: r.type.label, changes: changes));
    await batch.commit();
  }

  Future<void> rejectChange(AppUser me, ChangeRequest r, String reason) async {
    final batch = _db.batch();
    batch.update(_requests.doc(r.id), {
      'status': 'rejected',
      'reason': reason,
      'reviewedBy': me.uid,
      'reviewedAt': FieldValue.serverTimestamp(),
    });
    batch.set(
        _audit.doc(),
        auditDoc(me, 'reject_change',
            studentId: r.studentId, studentName: r.studentName, note: r.type.label, reason: reason));
    await batch.commit();
  }

  // ───────────── Archive ─────────────

  Future<void> archive(AppUser me, Student s, String reason) async {
    final batch = _db.batch();
    batch.update(_students.doc(s.id), {
      'archived': true,
      'archiveReason': reason,
      'archivedBy': me.uid,
      'archivedByName': me.name,
      'archivedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.set(_audit.doc(),
        auditDoc(me, 'archive', studentId: s.id, studentName: s.displayName, reason: reason));
    await batch.commit();
  }

  Future<void> restore(AppUser me, Student s) async {
    final batch = _db.batch();
    batch.update(_students.doc(s.id), {
      'archived': false,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.set(_audit.doc(), auditDoc(me, 'restore', studentId: s.id, studentName: s.displayName));
    await batch.commit();
  }
}
