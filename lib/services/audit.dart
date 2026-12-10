import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/models.dart';

/// Builds an audit-log document. Security rules require actorId to be the
/// signed-in user and `at` to be the server time, so entries cannot be forged.
Map<String, dynamic> auditDoc(
  AppUser actor,
  String action, {
  String? studentId,
  String? studentName,
  String? targetName,
  String? reason,
  String? note,
  List<Map<String, dynamic>> changes = const [],
}) =>
    {
      'action': action,
      'actorId': actor.uid,
      'actorName': actor.name,
      'actorRole': actor.roleLabel,
      'at': FieldValue.serverTimestamp(),
      'studentId': ?studentId,
      'studentName': ?studentName,
      'targetName': ?targetName,
      'reason': ?reason,
      'note': ?note,
      'changes': changes,
    };

Map<String, dynamic> change(String field, String before, String after) =>
    {'field': field, 'before': before, 'after': after};

/// Field-by-field differences between two stored field maps.
List<Map<String, dynamic>> diffFields(
    Map<String, dynamic> before, Map<String, dynamic> after) {
  final out = <Map<String, dynamic>>[];
  for (final key in after.keys) {
    final a = describeValue(key, before[key]);
    final b = describeValue(key, after[key]);
    if (a != b) out.add(change(fieldLabels[key] ?? key, a, b));
  }
  return out;
}
