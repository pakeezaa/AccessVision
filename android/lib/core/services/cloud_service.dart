import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'history_service.dart';

class CloudService {
  CloudService._();
  static final CloudService instance = CloudService._();

  static const Duration _timeout = Duration(seconds: 10);

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  User? get _user => FirebaseAuth.instance.currentUser;

  DocumentReference<Map<String, dynamic>>? get _userDoc {
    final u = _user;
    return u == null ? null : _db.collection('users').doc(u.uid);
  }

  /// users/{uid}  ->  name, email, lastLogin
  Future<void> saveUserProfile() async {
    final doc = _userDoc;
    final u = _user;
    if (doc == null || u == null) return;
    try {
      await doc.set({
        'name': u.displayName ?? '',
        'email': u.email ?? '',
        'lastLogin': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)).timeout(_timeout);
    } catch (e) {
      debugPrint('Firestore profile save failed: $e');
    }
  }

  /// users/{uid}/history/{id}
  ///
  /// The document id is created on the phone and stored in [item.cloudId]
  /// immediately, so a retry overwrites the same document instead of
  /// creating a duplicate. The write itself is not awaited: Firestore
  /// queues it while offline and sends it when the connection returns.
  void addHistory(HistoryItem item) {
    final doc = _userDoc;
    if (doc == null) return; // not signed in; syncFromCloud will retry later

    final ref = doc.collection('history').doc(item.cloudId);
    item.cloudId = ref.id;

    ref.set({
      'type': item.type,
      'text': item.text,
      'time': Timestamp.fromDate(item.time),
    }).catchError((Object e) {
      debugPrint('Firestore history write failed: $e');
    });
  }

  /// Newest first. Returns null when signed out, offline or failed, so the
  /// caller can keep the local copy.
  Future<List<HistoryItem>?> fetchHistory() async {
    final doc = _userDoc;
    if (doc == null) return null;
    try {
      final snap = await doc
          .collection('history')
          .orderBy('time', descending: true)
          .limit(100)
          .get()
          .timeout(_timeout);
      return snap.docs.map((d) {
        final m = d.data();
        return HistoryItem(
          m['type'] as String? ?? 'scene',
          m['text'] as String? ?? '',
          (m['time'] as Timestamp?)?.toDate() ?? DateTime.now(),
          cloudId: d.id,
        );
      }).toList();
    } catch (e) {
      debugPrint('Firestore history fetch failed: $e');
      return null;
    }
  }

  void deleteHistory(String? id) {
    final doc = _userDoc;
    if (doc == null || id == null) return;
    doc.collection('history').doc(id).delete().catchError((Object e) {
      debugPrint('Firestore delete failed: $e');
    });
  }

  Future<void> clearHistory() async {
    final doc = _userDoc;
    if (doc == null) return;
    try {
      final snap = await doc.collection('history').get().timeout(_timeout);
      if (snap.docs.isEmpty) return;
      final batch = _db.batch();
      for (final d in snap.docs) {
        batch.delete(d.reference);
      }
      await batch.commit().timeout(_timeout);
    } catch (e) {
      debugPrint('Firestore clear failed: $e');
    }
  }
}