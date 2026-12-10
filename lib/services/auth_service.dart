import 'dart:convert';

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

  Future<void> signIn(String email, String password) =>
      _auth.signInWithEmailAndPassword(email: email.trim(), password: password);

  Future<void> signOut() async {
    await _auth.signOut();
    // Emulator only: once a restored session signs out, the web plugin sends
    // the next sign-in to the real servers. A fresh page load avoids it.
    if (useEmulator) web.window.location.reload();
  }

  Future<void> sendPasswordReset(String email) =>
      _auth.sendPasswordResetEmail(email: email.trim());

  /// True once the first manager account has been set up.
  Future<bool> isBootstrapped() async =>
      (await _db.collection('meta').doc('bootstrap').get()).exists;

  /// One-time setup: creates the first manager account and locks setup.
  Future<void> setupFirstManager({
    required String name,
    required String email,
    required String password,
  }) async {
    final cred = await _auth.createUserWithEmailAndPassword(
        email: email.trim(), password: password);
    final uid = cred.user!.uid;
    final me = AppUser(
      uid: uid,
      name: name.trim(),
      email: email.trim(),
      role: 'manager',
      canAdd: true,
      canEdit: true,
      canDelete: true,
      active: true,
    );
    final batch = _db.batch();
    batch.set(_db.collection('users').doc(uid), {
      'name': me.name,
      'email': me.email,
      'role': 'manager',
      'canAdd': true,
      'canEdit': true,
      'canDelete': true,
      'active': true,
      'createdAt': FieldValue.serverTimestamp(),
      'createdBy': uid,
    });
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
      'EMAIL_EXISTS' => 'email-already-in-use',
      'INVALID_EMAIL' => 'invalid-email',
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
    required String email,
    required String password,
    required bool canAdd,
    required bool canEdit,
    required bool canDelete,
  }) async {
    final uid = await _createAccount(email.trim(), password);

    final batch = _db.batch();
    batch.set(_db.collection('users').doc(uid), {
      'name': name.trim(),
      'email': email.trim(),
      'role': 'staff',
      'canAdd': canAdd,
      'canEdit': canEdit,
      'canDelete': canDelete,
      'active': true,
      'createdAt': FieldValue.serverTimestamp(),
      'createdBy': manager.uid,
    });
    batch.set(
      _db.collection('auditLog').doc(),
      auditDoc(manager, 'user_create', targetName: name.trim(), changes: [
        change('صلاحية الإضافة', '—', canAdd ? 'نعم' : 'لا'),
        change('صلاحية التعديل', '—', canEdit ? 'نعم' : 'لا'),
        change('صلاحية الحذف', '—', canDelete ? 'نعم' : 'لا'),
      ]),
    );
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

  Future<void> resetStaffPassword(AppUser manager, AppUser staff) async {
    await sendPasswordReset(staff.email);
    await _db.collection('auditLog').add(
        auditDoc(manager, 'password_reset', targetName: staff.name));
  }

  Stream<List<AppUser>> allUsers() => _db
      .collection('users')
      .orderBy('name')
      .snapshots()
      .map((s) => s.docs.map(AppUser.fromDoc).toList());
}

/// Arabic message for a Firebase Auth error.
String authErrorMessage(Object e) {
  if (e is FirebaseAuthException) {
    switch (e.code) {
      case 'invalid-email':
        return 'البريد الإلكتروني غير صحيح.';
      case 'user-disabled':
        return 'هذا الحساب معطّل.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'البريد الإلكتروني أو كلمة المرور غير صحيحة.';
      case 'email-already-in-use':
        return 'هذا البريد الإلكتروني مستخدم لحساب آخر.';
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
