import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'package:web/web.dart' as web;

import '../core/firebase_setup.dart';
import '../models/models.dart';
import 'audit.dart';

class AuthService {
  AuthService._();
  static final instance = AuthService._();

  final _auth = FirebaseAuth.instance;
  final _db = FirebaseFirestore.instance;

  Stream<User?> authChanges() => _auth.authStateChanges();

  /// The account document, as confirmed by the server: a copy that only
  /// exists locally (a write still in flight) would let screens query before
  /// the security rules can see the account.
  Stream<AppUser?> userDoc(String uid) => _db
      .collection('users')
      .doc(uid)
      .snapshots(includeMetadataChanges: true)
      .where((s) => !s.metadata.hasPendingWrites)
      .map((s) => s.exists ? AppUser.fromDoc(s) : null);

  /// Usernames: 3 to 30 Latin letters, digits, dot, dash or underscore.
  static final usernamePattern = RegExp(r'^[a-z0-9._-]{3,30}$');

  static String normalize(String username) => username.trim().toLowerCase();

  static String? validateUsername(String? v) {
    final u = normalize(v ?? '');
    if (u.isEmpty) return 'هذا الحقل مطلوب';
    if (!usernamePattern.hasMatch(u)) {
      return 'من 3 إلى 30 حرفاً: أحرف إنجليزية وأرقام و . _ -';
    }
    return null;
  }

  /// Firebase Auth signs in with an email, so each account gets a hidden
  /// internal address. Nobody sees or types it; usernames/{username} maps
  /// the username to it. The random part lets a password reset create a new
  /// account for the same username.
  String _internalEmail(String username) {
    final r = Random.secure();
    final tag = List.generate(8, (_) => r.nextInt(16).toRadixString(16)).join();
    return '$username.$tag@users.higher-edu.app';
  }

  DocumentReference<Map<String, dynamic>> _usernameDoc(String username) =>
      _db.collection('usernames').doc(username);

  Future<void> signIn(String username, String password) async {
    final snap = await _usernameDoc(normalize(username)).get();
    final email = snap.data()?['email'] as String?;
    if (email == null) throw FirebaseAuthException(code: 'invalid-credential');
    await _auth.signInWithEmailAndPassword(email: email, password: password);
  }

  Future<void> signOut() async {
    await _auth.signOut();
    // Emulator only: once a restored session signs out, the web plugin sends
    // the next sign-in to the real servers. A fresh page load avoids it.
    if (useEmulator) web.window.location.reload();
  }

  /// The signed-in user changes their own password.
  Future<void> changeOwnPassword(AppUser me, String current, String next) async {
    final user = _auth.currentUser!;
    await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: user.email!, password: current));
    await user.updatePassword(next);
    await _db.collection('auditLog').add(auditDoc(me, 'password_change', targetName: me.name));
  }

  /// True once the first manager account has been set up.
  Future<bool> isBootstrapped() async =>
      (await _db.collection('meta').doc('bootstrap').get()).exists;

  /// One-time setup: creates the first manager account and locks setup.
  Future<void> setupFirstManager({
    required String name,
    required String username,
    required String password,
  }) async {
    final uname = normalize(username);
    final email = _internalEmail(uname);
    final cred = await _auth.createUserWithEmailAndPassword(email: email, password: password);
    final uid = cred.user!.uid;
    final me = AppUser(
      uid: uid,
      name: name.trim(),
      username: uname,
      role: 'manager',
      canAdd: true,
      canEdit: true,
      canDelete: true,
      active: true,
    );
    final batch = _db.batch();
    batch.set(_db.collection('users').doc(uid), {
      'name': me.name,
      'username': uname,
      'role': 'manager',
      'canAdd': true,
      'canEdit': true,
      'canDelete': true,
      'active': true,
      'createdAt': FieldValue.serverTimestamp(),
      'createdBy': uid,
    });
    batch.set(_usernameDoc(uname), {'uid': uid, 'email': email});
    batch.set(_db.collection('meta').doc('bootstrap'), {
      'done': true,
      'managerUid': uid,
      'at': FieldValue.serverTimestamp(),
    });
    batch.set(_db.collection('auditLog').doc(),
        auditDoc(me, 'user_create', targetName: me.name, note: 'إعداد النظام لأول مرة'));
    await batch.commit();
  }

  /// Creates the sign-in account through the Firebase Auth REST API, so the
  /// manager's own session is not touched (a second Firebase app breaks
  /// sign-out on the web). Returns the new account's uid.
  Future<String> _createAccount(String email, String password) async {
    final base = useEmulator
        ? 'http://localhost:9099/identitytoolkit.googleapis.com'
        : 'https://identitytoolkit.googleapis.com';
    final res = await http.post(
      Uri.parse('$base/v1/accounts:signUp?key=${firebaseOptions().apiKey}'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'password': password, 'returnSecureToken': false}),
    );
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode == 200) return body['localId'] as String;
    final message = ((body['error'] as Map?)?['message'] as String?) ?? '';
    final code = switch (message.split(' ').first) {
      'WEAK_PASSWORD' => 'weak-password',
      'TOO_MANY_ATTEMPTS_TRY_LATER' => 'too-many-requests',
      _ => 'unknown',
    };
    throw FirebaseAuthException(code: code, message: message);
  }

  /// Creates a staff account without signing the manager out.
  Future<void> createStaff({
    required AppUser manager,
    required String name,
    required String username,
    required String password,
    required bool canAdd,
    required bool canEdit,
    required bool canDelete,
  }) async {
    final uname = normalize(username);
    if ((await _usernameDoc(uname).get()).exists) {
      throw FirebaseAuthException(code: 'username-taken');
    }
    final email = _internalEmail(uname);
    final uid = await _createAccount(email, password);

    final batch = _db.batch();
    batch.set(_db.collection('users').doc(uid), {
      'name': name.trim(),
      'username': uname,
      'role': 'staff',
      'canAdd': canAdd,
      'canEdit': canEdit,
      'canDelete': canDelete,
      'active': true,
      'createdAt': FieldValue.serverTimestamp(),
      'createdBy': manager.uid,
    });
    batch.set(_usernameDoc(uname), {'uid': uid, 'email': email});
    batch.set(
      _db.collection('auditLog').doc(),
      auditDoc(manager, 'user_create', targetName: name.trim(), changes: [
        change('اسم المستخدم', '—', uname),
        change('صلاحية الإضافة', '—', canAdd ? 'نعم' : 'لا'),
        change('صلاحية التعديل', '—', canEdit ? 'نعم' : 'لا'),
        change('صلاحية الحذف', '—', canDelete ? 'نعم' : 'لا'),
      ]),
    );
    await batch.commit();
  }

  /// The manager sets a new password for a staff member. The free plan cannot
  /// change another person's password, so the staff member moves to a new
  /// sign-in account with the same username, name and permissions; the old
  /// account is closed and remembered in formerUids, so their earlier
  /// registrations stay theirs.
  Future<void> resetStaffPassword(AppUser manager, AppUser staff, String password) async {
    final email = _internalEmail(staff.username);
    final newUid = await _createAccount(email, password);
    final batch = _db.batch();
    batch.set(_db.collection('users').doc(newUid), {
      'name': staff.name,
      'username': staff.username,
      'role': staff.role,
      'canAdd': staff.canAdd,
      'canEdit': staff.canEdit,
      'canDelete': staff.canDelete,
      'active': staff.active,
      'formerUids': [...staff.formerUids, staff.uid],
      'createdAt': FieldValue.serverTimestamp(),
      'createdBy': manager.uid,
    });
    batch.update(_db.collection('users').doc(staff.uid), {'active': false, 'replacedBy': newUid});
    batch.set(_usernameDoc(staff.username), {'uid': newUid, 'email': email});
    batch.set(_db.collection('auditLog').doc(),
        auditDoc(manager, 'password_reset', targetName: staff.name));
    await batch.commit();
  }

  /// Gives an account a new username. Its password and history stay.
  Future<void> changeUsername(AppUser manager, AppUser user, String username) async {
    final name = normalize(username);
    if (name == user.username) return;
    if ((await _usernameDoc(name).get()).exists) {
      throw FirebaseAuthException(code: 'username-taken');
    }
    final old = await _usernameDoc(user.username).get();
    final email = old.data()?['email'] as String?;
    if (email == null) throw FirebaseAuthException(code: 'user-not-found');
    final batch = _db.batch();
    batch.set(_usernameDoc(name), {'uid': old.data()!['uid'], 'email': email});
    batch.delete(_usernameDoc(user.username));
    batch.update(_db.collection('users').doc(user.uid), {'username': name});
    batch.set(
        _db.collection('auditLog').doc(),
        auditDoc(manager, 'username_change',
            targetName: user.name, changes: [change('اسم المستخدم', user.username, name)]));
    await batch.commit();
  }

  Future<void> updateStaff({
    required AppUser manager,
    required AppUser staff,
    required bool canAdd,
    required bool canEdit,
    required bool canDelete,
  }) async {
    final changes = <Map<String, dynamic>>[
      if (staff.canAdd != canAdd)
        change('صلاحية الإضافة', staff.canAdd ? 'نعم' : 'لا', canAdd ? 'نعم' : 'لا'),
      if (staff.canEdit != canEdit)
        change('صلاحية التعديل', staff.canEdit ? 'نعم' : 'لا', canEdit ? 'نعم' : 'لا'),
      if (staff.canDelete != canDelete)
        change('صلاحية الحذف', staff.canDelete ? 'نعم' : 'لا', canDelete ? 'نعم' : 'لا'),
    ];
    if (changes.isEmpty) return;
    final batch = _db.batch();
    batch.update(_db.collection('users').doc(staff.uid),
        {'canAdd': canAdd, 'canEdit': canEdit, 'canDelete': canDelete});
    batch.set(_db.collection('auditLog').doc(),
        auditDoc(manager, 'user_update', targetName: staff.name, changes: changes));
    await batch.commit();
  }

  Future<void> setActive(AppUser manager, AppUser staff, bool active) async {
    final batch = _db.batch();
    batch.update(_db.collection('users').doc(staff.uid), {'active': active});
    batch.set(_db.collection('auditLog').doc(),
        auditDoc(manager, active ? 'user_enable' : 'user_disable', targetName: staff.name));
    await batch.commit();
  }

  Stream<List<AppUser>> allUsers() => _db
      .collection('users')
      .orderBy('name')
      .snapshots()
      .map((s) => s.docs.map(AppUser.fromDoc).where((u) => u.replacedBy == null).toList());
}

/// Arabic message for a Firebase Auth error.
String authErrorMessage(Object e) {
  if (e is FirebaseAuthException) {
    switch (e.code) {
      case 'user-disabled':
        return 'هذا الحساب معطّل.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
      case 'invalid-email':
        return 'اسم المستخدم أو كلمة المرور غير صحيحة.';
      case 'username-taken':
        return 'اسم المستخدم هذا مستخدم لحساب آخر.';
      case 'weak-password':
        return 'كلمة المرور ضعيفة: 6 أحرف على الأقل.';
      case 'too-many-requests':
        return 'محاولات كثيرة. حاول لاحقاً.';
      case 'network-request-failed':
        return 'تعذّر الاتصال بالإنترنت.';
    }
    return 'حدث خطأ: ${e.message ?? e.code}';
  }
  if (e is FirebaseException && e.code == 'permission-denied') {
    return 'لا تملك صلاحية تنفيذ هذه العملية.';
  }
  return 'حدث خطأ غير متوقع: $e';
}
