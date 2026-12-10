import 'package:material_ui/material_ui.dart';

import '../models/models.dart';

/// The signed-in user plus the shared live data every screen uses. Filled by
/// the shell from Firestore once, so screens don't repeat the same reads.
/// It sits above the Navigator, so pushed pages see it too.
class Session extends ChangeNotifier {
  Session._();
  static final instance = Session._();

  AppUser? _user;
  List<Student> students = const []; // every registration not in the archive
  List<ChangeRequest> requests = const []; // pending or rejected change requests
  bool loaded = false;
  void Function(String page)? _goTo;

  AppUser get user => _user!;

  /// Called while building; listeners are told after the frame.
  void setUser(AppUser u) {
    if (identical(_user, u)) return;
    _user = u;
    WidgetsBinding.instance.addPostFrameCallback((_) => notifyListeners());
  }

  void setData({List<Student>? students, List<ChangeRequest>? requests}) {
    if (students != null) this.students = students;
    if (requests != null) this.requests = requests;
    notifyListeners();
  }

  void reset() {
    students = const [];
    requests = const [];
    loaded = false;
  }

  void bindNavigation(void Function(String page) goTo) => _goTo = goTo;

  /// Switches the main page; from a pushed page, closes it first.
  void goTo(BuildContext context, String page) {
    Navigator.of(context).popUntil((r) => r.isFirst);
    _goTo?.call(page);
  }

  static Session of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SessionScope>()!.notifier!;

  List<Student> get live => students.where((s) => s.isLive).toList();

  List<Student> get alerts => students
      .where((s) =>
          !s.archived &&
          s.status == RecordStatus.approved &&
          (s.studyState == StudyState.ended || s.studyState == StudyState.nearEnd))
      .toList()
    ..sort((a, b) => a.endDate.compareTo(b.endDate));

  List<Student> get pendingRecords =>
      students.where((s) => s.status == RecordStatus.pending).toList();

  List<ChangeRequest> get pendingRequests => requests.where((r) => r.isPending).toList();

  int get reviewCount => pendingRecords.length + pendingRequests.length;

  ChangeRequest? requestFor(Student s) {
    for (final r in requests) {
      if (r.studentId == s.id) return r;
    }
    return null;
  }
}

class SessionScope extends InheritedNotifier<Session> {
  SessionScope({super.key, required super.child}) : super(notifier: Session.instance);
}
