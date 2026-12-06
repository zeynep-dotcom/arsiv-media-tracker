import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/models/library_entry.dart';
import 'package:arsiv_app/models/reading_goal.dart';
import 'package:arsiv_app/services/library_store.dart';
import 'package:arsiv_app/services/save_errors.dart';

/// Yıllık hedefler (Ana sayfa › "2026 hedefim").
///
/// CollectionStore ile aynı kalıp: oturum açılınca (AuthGate [start] çağırır)
/// users/{uid}/goals dinlenir; her değişiklik önce bellekte yapılır, sonra
/// Firestore'a yazılır. Oturum yokken yalnızca bellekte tutar. Firestore bir
/// yazmayı reddederse "Kaydedilemedi. Tekrar dene." çıkar.
///
/// İlerleme kaydedilmez, kütüphaneden hesaplanır: o yıl "Tamamlandı"
/// yapılan, hedefin türündeki içerik sayısı. Kütüphane değişince bu sınıf da
/// dinleyicilerini haberdar eder; ekranların yalnızca GoalStore'u dinlemesi
/// yeterli.
class GoalStore extends ChangeNotifier {
  GoalStore._(this._library) {
    _library.addListener(notifyListeners);
  }

  static final GoalStore instance = GoalStore._(LibraryStore.instance);

  final LibraryStore _library;
  final Map<int, ReadingGoal> _goals = {};

  String? _uid;
  CollectionReference<Map<String, dynamic>>? _collection;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _subscription;

  /// [uid] kullanıcısının hedeflerini [collection]'dan yükler ve dinler.
  /// İlk liste geldiğinde tamamlanır. Aynı kullanıcı için tekrar çağrılırsa
  /// bir şey yapmaz.
  Future<void> start(
    String uid,
    CollectionReference<Map<String, dynamic>> collection,
  ) {
    if (_uid == uid) return Future.value();
    stop();
    _uid = uid;
    _collection = collection;

    final firstLoad = Completer<void>();
    _subscription = collection.snapshots().listen(
      (snapshot) {
        _goals
          ..clear()
          ..addEntries(snapshot.docs.map(_fromDoc).nonNulls);
        notifyListeners();
        if (!firstLoad.isCompleted) firstLoad.complete();
      },
      onError: (Object e) {
        debugPrint('[Hedef] users/$uid/goals okunamadı · $e');
        if (!firstLoad.isCompleted) firstLoad.complete();
      },
    );
    return firstLoad.future;
  }

  /// Dinlemeyi bırakır ve bellekteki hedefleri boşaltır (çıkışta).
  void stop() {
    _subscription?.cancel();
    _subscription = null;
    _collection = null;
    _uid = null;
    _goals.clear();
    notifyListeners();
  }

  /// Belge adı yıl değilse ya da belge bozuksa atlanır.
  static MapEntry<int, ReadingGoal>? _fromDoc(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final year = int.tryParse(doc.id);
    if (year == null) return null;
    try {
      return MapEntry(year, ReadingGoal.fromMap(year, doc.data()));
    } catch (e) {
      debugPrint('[Hedef] ${doc.id} okunamadı · $e');
      return null;
    }
  }

  /// [year] yılının hedefi; yoksa null.
  ReadingGoal? get(int year) => _goals[year];

  /// [year] yılı için hedef koyar ya da var olanı değiştirir.
  /// Sayı 1–500 aralığına sessizce sıkıştırılır.
  void set(int year, ContentType type, int target) {
    final goal = ReadingGoal(year: year, type: type, target: target);
    _goals[year] = goal;
    final ref = _collection;
    if (ref != null) {
      ref.doc('$year').set(goal.toMap()).catchError(
          (Object e) => SaveErrors.report('Hedef $year', e));
    }
    notifyListeners();
  }

  /// [year] yılında hedefin türünden kaç içerik "Tamamlandı" yapıldı.
  /// O yıl için hedef yoksa 0.
  int progress(int year) {
    final goal = _goals[year];
    if (goal == null) return 0;
    return _library.entries
        .where((e) =>
            e.item.type == goal.type &&
            e.status == LibraryStatus.done &&
            e.completedAt?.year == year)
        .length;
  }

  /// Testler için bütün hedefleri bellekten siler.
  @visibleForTesting
  void clear() {
    _goals.clear();
    notifyListeners();
  }
}
