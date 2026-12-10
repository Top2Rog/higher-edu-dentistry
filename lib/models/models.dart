import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/formatters.dart';

DateTime? _ts(dynamic v) => v is Timestamp ? v.toDate() : null;
DateTime? _date(dynamic v) => v is Timestamp ? dateOnly(v.toDate().toUtc()) : null;

// ───────────────────────── Users ─────────────────────────

class AppUser {
  AppUser({
    required this.uid,
    required this.name,
    required this.username,
    required this.role,
    required this.canAdd,
    required this.canEdit,
    required this.canDelete,
    required this.active,
    this.formerUids = const [],
    this.replacedBy,
  });

  final String uid;
  final String name;
  final String username;
  final String role; // manager | staff
  final bool canAdd;
  final bool canEdit;
  final bool canDelete;
  final bool active;

  /// Sign-in accounts this person used before a password reset by the
  /// manager (each reset moves them to a new account).
  final List<String> formerUids;

  /// Set on an account that a password reset replaced.
  final String? replacedBy;

  bool get isManager => role == 'manager';
  bool get mayAdd => isManager || canAdd;
  bool get mayEdit => isManager || canEdit;
  bool get mayDelete => isManager || canDelete;
  String get roleLabel => isManager ? 'المدير' : 'موظف';

  /// True when [id] is this person's account, current or former.
  bool owns(String id) => id == uid || formerUids.contains(id);

  factory AppUser.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return AppUser(
      uid: doc.id,
      name: d['name'] ?? '',
      username: d['username'] ?? '',
      role: d['role'] ?? 'staff',
      canAdd: d['canAdd'] == true,
      canEdit: d['canEdit'] == true,
      canDelete: d['canDelete'] == true,
      active: d['active'] == true,
      formerUids: List<String>.from(d['formerUids'] ?? const []),
      replacedBy: d['replacedBy'] as String?,
    );
  }
}

// ───────────────────────── Students ─────────────────────────

enum StudyType {
  masters('ماجستير'),
  phd('دكتوراه'),
  board('بورد');

  const StudyType(this.label);
  final String label;

  static StudyType parse(String? v) =>
      StudyType.values.firstWhere((e) => e.name == v, orElse: () => StudyType.masters);
}

/// Workflow status stored on the record.
enum RecordStatus {
  draft('مسودة'),
  pending('بانتظار المراجعة'),
  approved('معتمد'),
  rejected('مرفوض'),
  returned('باشر');

  const RecordStatus(this.label);
  final String label;

  static RecordStatus parse(String? v) =>
      RecordStatus.values.firstWhere((e) => e.name == v, orElse: () => RecordStatus.draft);
}

/// Study state computed from dates, for approved records.
enum StudyState {
  studying('مستمر'),
  nearEnd('تقترب مدته من الانتهاء'),
  ended('انتهت مدته'),
  returned('باشر');

  const StudyState(this.label);
  final String label;
}

const int warningDays = 30;

class Student {
  Student({
    required this.id,
    required this.fullName,
    required this.surname,
    required this.studyType,
    required this.inIraq,
    required this.country,
    required this.institution,
    this.employmentType = '',
    required this.startDate,
    required this.durationYears,
    required this.extensionYears,
    required this.status,
    this.returnDate,
    this.rejectionReason,
    this.hasPendingChange = false,
    this.pendingChangeId,
    this.archived = false,
    this.archiveReason,
    this.createdBy = '',
    this.createdByName = '',
    this.createdAt,
    this.updatedAt,
    this.updatedByName = '',
  });

  final String id;
  final String fullName;
  final String surname;
  final StudyType studyType;
  final bool inIraq;
  final String country;
  final String institution;
  final String employmentType;
  final DateTime startDate;
  final int durationYears;
  final int extensionYears;
  final RecordStatus status;
  final DateTime? returnDate;
  final String? rejectionReason;
  final bool hasPendingChange;
  final String? pendingChangeId;
  final bool archived;
  final String? archiveReason;
  final String createdBy;
  final String createdByName;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String updatedByName;

  String get displayName => '$fullName $surname'.trim();
  DateTime get endDate => addYears(startDate, durationYears + extensionYears);
  String get institutionLabel =>
      studyType == StudyType.board ? 'اسم المجلس' : 'اسم الجامعة';
  String get placeLabel => inIraq ? 'داخل العراق' : 'خارج العراق - $country';

  int get daysLeft => endDate.difference(today()).inDays;

  StudyState get studyState {
    if (status == RecordStatus.returned) return StudyState.returned;
    final left = daysLeft;
    if (left <= 0) return StudyState.ended;
    if (left <= warningDays) return StudyState.nearEnd;
    return StudyState.studying;
  }

  bool get isLive =>
      !archived && (status == RecordStatus.approved || status == RecordStatus.returned);

  /// Editable fields, as stored in Firestore.
  Map<String, dynamic> fieldsMap() => {
        'fullName': fullName,
        'surname': surname,
        'studyType': studyType.name,
        'inIraq': inIraq,
        'country': inIraq ? '' : country,
        'institution': institution,
        'employmentType': employmentType,
        'startDate': Timestamp.fromDate(startDate),
        'durationYears': durationYears,
      };

  factory Student.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return Student(
      id: doc.id,
      fullName: d['fullName'] ?? '',
      surname: d['surname'] ?? '',
      studyType: StudyType.parse(d['studyType']),
      inIraq: d['inIraq'] != false,
      country: d['country'] ?? '',
      institution: d['institution'] ?? '',
      employmentType: d['employmentType'] ?? '',
      startDate: _date(d['startDate']) ?? today(),
      durationYears: (d['durationYears'] ?? 1) as int,
      extensionYears: (d['extensionYears'] ?? 0) as int,
      status: RecordStatus.parse(d['status']),
      returnDate: _date(d['returnDate']),
      rejectionReason: d['rejectionReason'],
      hasPendingChange: d['hasPendingChange'] == true,
      pendingChangeId: d['pendingChangeId'],
      archived: d['archived'] == true,
      archiveReason: d['archiveReason'],
      createdBy: d['createdBy'] ?? '',
      createdByName: d['createdByName'] ?? '',
      createdAt: _ts(d['createdAt']),
      updatedAt: _ts(d['updatedAt']),
      updatedByName: d['updatedByName'] ?? '',
    );
  }
}

/// Labels for every stored field, used by forms, diffs and the audit log.
const Map<String, String> fieldLabels = {
  'fullName': 'الاسم الرباعي',
  'surname': 'اللقب',
  'studyType': 'نوع الدراسة',
  'inIraq': 'مكان الدراسة',
  'country': 'الدولة',
  'institution': 'اسم الجامعة أو المجلس',
  'employmentType': 'نوع التعيين',
  'startDate': 'تاريخ بدء الدراسة',
  'durationYears': 'مدة الدراسة المتوقعة',
  'extensionYears': 'سنوات التمديد',
  'endDate': 'تاريخ الانتهاء المتوقع',
  'status': 'الحالة',
  'returnDate': 'تاريخ المباشرة',
  'attachments': 'المرفقات',
};

/// Human-readable value of a stored field.
String describeValue(String field, dynamic v) {
  if (v == null || v == '') return '—';
  if (v is Timestamp) return formatDate(dateOnly(v.toDate().toUtc()));
  switch (field) {
    case 'studyType':
      return StudyType.parse(v as String).label;
    case 'inIraq':
      return v == true ? 'داخل العراق' : 'خارج العراق';
    case 'durationYears':
    case 'extensionYears':
      return yearsLabel(v as int);
    case 'status':
      return RecordStatus.parse(v as String).label;
  }
  return v.toString();
}

// ───────────────────────── Change requests ─────────────────────────

enum ChangeType {
  edit('تعديل بيانات'),
  extension('تمديد الدراسة'),
  returnToWork('المباشرة');

  const ChangeType(this.label);
  final String label;

  static ChangeType parse(String? v) =>
      ChangeType.values.firstWhere((e) => e.name == v, orElse: () => ChangeType.edit);
}

class ChangeRequest {
  ChangeRequest({
    required this.id,
    required this.studentId,
    required this.studentName,
    required this.type,
    required this.proposed,
    required this.current,
    required this.status,
    required this.requestedBy,
    required this.requestedByName,
    this.requestedAt,
    this.reason,
    this.newAttachmentIds = const [],
    this.removeAttachmentIds = const [],
  });

  final String id;
  final String studentId;
  final String studentName;
  final ChangeType type;
  final Map<String, dynamic> proposed;
  final Map<String, dynamic> current;
  final String status; // pending | rejected | approved | cancelled
  final String requestedBy;
  final String requestedByName;
  final DateTime? requestedAt;
  final String? reason;
  final List<String> newAttachmentIds;
  final List<String> removeAttachmentIds;

  bool get isPending => status == 'pending';
  bool get isRejected => status == 'rejected';

  factory ChangeRequest.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return ChangeRequest(
      id: doc.id,
      studentId: d['studentId'] ?? '',
      studentName: d['studentName'] ?? '',
      type: ChangeType.parse(d['type']),
      proposed: Map<String, dynamic>.from(d['proposed'] ?? {}),
      current: Map<String, dynamic>.from(d['current'] ?? {}),
      status: d['status'] ?? 'pending',
      requestedBy: d['requestedBy'] ?? '',
      requestedByName: d['requestedByName'] ?? '',
      requestedAt: _ts(d['requestedAt']),
      reason: d['reason'],
      newAttachmentIds: List<String>.from(d['newAttachmentIds'] ?? const []),
      removeAttachmentIds: List<String>.from(d['removeAttachmentIds'] ?? const []),
    );
  }
}

// ───────────────────────── Attachments ─────────────────────────

class AttachmentMeta {
  AttachmentMeta({
    required this.id,
    required this.fileName,
    required this.mimeType,
    required this.sizeBytes,
    required this.state,
    required this.uploadedByName,
    this.uploadedAt,
  });

  final String id;
  final String fileName;
  final String mimeType;
  final int sizeBytes;
  final String state; // active | pending
  final String uploadedByName;
  final DateTime? uploadedAt;

  bool get isPdf => mimeType == 'application/pdf';

  factory AttachmentMeta.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return AttachmentMeta(
      id: doc.id,
      fileName: d['fileName'] ?? '',
      mimeType: d['mimeType'] ?? '',
      sizeBytes: (d['sizeBytes'] ?? 0) as int,
      state: d['state'] ?? 'active',
      uploadedByName: d['uploadedByName'] ?? '',
      uploadedAt: _ts(d['uploadedAt']),
    );
  }
}

class Extension {
  Extension({required this.years, required this.approvedAt, required this.requestedByName});
  final int years;
  final DateTime? approvedAt;
  final String requestedByName;

  factory Extension.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return Extension(
      years: (d['years'] ?? 0) as int,
      approvedAt: _ts(d['approvedAt']),
      requestedByName: d['requestedByName'] ?? '',
    );
  }
}

// ───────────────────────── Audit log ─────────────────────────

const Map<String, String> actionLabels = {
  'create': 'إضافة تسجيل',
  'update': 'تعديل مسودة',
  'submit': 'إرسال للمراجعة',
  'approve': 'موافقة على تسجيل',
  'reject': 'رفض تسجيل',
  'request_change': 'طلب تعديل',
  'resubmit_change': 'إعادة إرسال طلب',
  'cancel_change': 'إلغاء طلب',
  'approve_change': 'موافقة على طلب',
  'reject_change': 'رفض طلب',
  'attachment_add': 'إضافة مرفق',
  'attachment_remove': 'حذف مرفق',
  'archive': 'نقل إلى الأرشيف',
  'restore': 'استرجاع من الأرشيف',
  'user_create': 'إنشاء حساب',
  'user_update': 'تعديل صلاحيات حساب',
  'user_disable': 'تعطيل حساب',
  'user_enable': 'تفعيل حساب',
  'password_reset': 'تعيين كلمة مرور جديدة',
  'password_change': 'تغيير كلمة المرور',
  'username_change': 'تغيير اسم المستخدم',
  'direct_change': 'تعديل مباشر من المدير',
  'category_add': 'إضافة تصنيف تعيين',
  'category_rename': 'تعديل تصنيف تعيين',
  'category_delete': 'حذف تصنيف تعيين',
};

/// A saved "employment type" choice for registrations.
class EmploymentType {
  EmploymentType(this.id, this.name);
  final String id;
  final String name;
}

class AuditEntry {
  AuditEntry({
    required this.id,
    required this.action,
    required this.actorName,
    required this.actorRole,
    required this.actorId,
    this.at,
    this.studentId,
    this.studentName,
    this.targetName,
    this.reason,
    this.changes = const [],
    this.note,
  });

  final String id;
  final String action;
  final String actorName;
  final String actorRole;
  final String actorId;
  final DateTime? at;
  final String? studentId;
  final String? studentName;
  final String? targetName;
  final String? reason;
  final String? note;
  final List<Map<String, dynamic>> changes;

  String get actionLabel => actionLabels[action] ?? action;

  factory AuditEntry.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return AuditEntry(
      id: doc.id,
      action: d['action'] ?? '',
      actorName: d['actorName'] ?? '',
      actorRole: ((d['actorRole'] ?? '') as String).replaceAll('مدير الشعبة', 'المدير'),
      actorId: d['actorId'] ?? '',
      at: _ts(d['at']),
      studentId: d['studentId'],
      studentName: d['studentName'],
      targetName: d['targetName'],
      reason: d['reason'],
      note: d['note'],
      changes: (d['changes'] as List? ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList(),
    );
  }
}
