import 'dart:async';
import 'dart:collection';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'package:arsiv_app/services/save_errors.dart';

/// "Bunu önerme" denen içerikler (Hafta 8 · Akif): users/{uid} belgesindeki
/// [field] listesi.
///
/// Oturum açılınca (AuthGate [start] çağırır) belgeyi dinler, çıkışta
/// boşaltır; bir hesabın gizledikleri başka hesapta görünmez. Ekleme ve
/// çıkarma önce bellekte yapılır, sonra Firestore'a arrayUnion/arrayRemove
/// ile set(merge: true) kalıbıyla yazılır; belgedeki diğer alanlar (plan,
/// tür tercihleri) korunur. Firestore yazmayı reddederse "Kaydedilemedi.
/// Tekrar dene." çıkar. Oturum yokken yalnızca bellekte tutar.
///
/// Haftalık öneri, "Bu içerikten keşfet" ve "Bu akşam ne izlesem?"
/// sonuçlarından [ids] elenir. Gizleme tür tercihlerini değiştirmez.
class DismissedStore extends ChangeNotifier {
  DismissedStore._();

  static final DismissedStore instance = DismissedStore._();

  /// Firestore'daki alan adı.
  static const field = 'dismissedIds';

  /// Güvenlik kuralının izin verdiği en uzun liste; dolunca en eski düşer.
  static const maxIds = 500;

  DocumentReference<Map<String, dynamic>>? _doc;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _subscription;

  /// Eklenme sırasıyla (en eski başta) gizlenen kimlikler; Dart'ın küme
  /// değişmezi eklenme sırasını korur.
  Set<String> _ids = {};

  /// Gizlenen içerik kimlikleri, en eski başta. Değiştirilemez.
  Set<String> get ids => UnmodifiableSetView(_ids);

  bool contains(String id) => _ids.contains(id);

  /// [doc] belgesini (users/{uid}) dinlemeye başlar. Aynı belge için tekrar
  /// çağrılırsa bir şey yapmaz; başka hesabın belgesiyse önce eskisini
  /// temizler.
  void start(DocumentReference<Map<String, dynamic>> doc) {
    final current = _doc;
    if (current != null &&
        current.path == doc.path &&
        identical(current.firestore, doc.firestore)) {
      return;
    }
    stop();
    _doc = doc;
    _subscription = doc.snapshots().listen(
      (snapshot) {
        // Hesap değiştiyse eski belgenin geç gelen okuması karışmasın.
        if (!identical(_doc, doc)) return;
        _replace(snapshot.data()?[field]);
      },
      onError: (Object e) =>
          debugPrint('[Gizlenenler] ${doc.path} okunamadı · $e'),
    );
  }

  /// Dinlemeyi bırakır ve listeyi boşaltır (çıkış yapılınca).
  void stop() {
    _subscription?.cancel();
    _subscription = null;
    _doc = null;
    _replace(null);
  }

  /// [id]'yi gizler. Liste [maxIds]'i aşarsa en eski kimlik düşer.
  void add(String id) {
    if (id.isEmpty || _ids.contains(id)) return;
    final next = _newest({..._ids, id});
    final overflow = next.length < _ids.length + 1;
    _ids = next;
    notifyListeners();

    // Sınır aşıldıysa kısaltılmış listenin tamamı yazılır; arrayUnion
    // listeyi 500'ün üstüne çıkarır ve kural reddeder.
    _write({
      field: overflow ? _ids.toList() : FieldValue.arrayUnion([id]),
    }, id);
  }

  /// Gizlemeyi geri alır ("Geri al").
  void remove(String id) {
    if (!_ids.contains(id)) return;
    _ids = {..._ids}..remove(id);
    notifyListeners();
    _write({
      field: FieldValue.arrayRemove([id]),
    }, id);
  }

  void _write(Map<String, Object> data, String id) {
    _doc
        ?.set(data, SetOptions(merge: true))
        .catchError((Object e) => SaveErrors.report('Gizlenenler $id', e));
  }

  /// Firestore'dan gelen değeri temizler: yalnızca boş olmayan metinler,
  /// tekrarsız, en çok son [maxIds] tanesi.
  void _replace(Object? raw) {
    final next = _newest({
      if (raw is List) ...raw.whereType<String>().where((id) => id.isNotEmpty),
    });
    if (listEquals(next.toList(), _ids.toList())) return;
    _ids = next;
    notifyListeners();
  }

  /// En çok son [maxIds] kimliği tutar.
  static Set<String> _newest(Set<String> ids) =>
      ids.length <= maxIds ? ids : ids.skip(ids.length - maxIds).toSet();
}
