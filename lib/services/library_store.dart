import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/models/library_entry.dart';
import 'package:arsiv_app/services/collection_store.dart';
import 'package:arsiv_app/services/save_errors.dart';

/// Kütüphanem'deki sıralama seçenekleri.
enum LibrarySort {
  recent('Son eklenen'),
  rating('Puana göre'),
  name('İsme göre');

  const LibrarySort(this.label);
  final String label;
}

/// Kütüphanenin Firestore'dan yüklenme durumu.
enum LibraryLoadState {
  /// Oturum yok; dinlenen bir kütüphane yok.
  idle,

  /// Oturum açıldı, ilk liste henüz gelmedi.
  loading,

  /// Liste geldi (boş da olabilir).
  ready,

  /// Liste okunamadı; [LibraryStore.retry] ile yeniden denenir.
  error,
}

/// Kullanıcının kütüphanesi. Oturum açılınca (AuthGate [start] çağırır)
/// users/{uid}/library koleksiyonunu dinler; her değişiklik önce bellekte
/// yapılır, sonra Firestore'a yazılır. Oturum yokken yalnızca bellekte tutar.
/// Firestore bir yazmayı reddederse "Kaydedilemedi. Tekrar dene." çıkar.
class LibraryStore extends ChangeNotifier {
  LibraryStore._();

  static final LibraryStore instance = LibraryStore._();

  /// Önbellekten boş liste gelirse sunucu cevabı en çok bu kadar beklenir;
  /// internet yoksa kullanıcı sonsuza dek "yükleniyor" görmesin.
  static const serverWait = Duration(seconds: 5);

  final Map<String, LibraryEntry> _entries = {};

  String? _uid;
  CollectionReference<Map<String, dynamic>>? _collection;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _subscription;
  LibraryLoadState _loadState = LibraryLoadState.idle;
  Timer? _serverWaitTimer;

  /// Listenin ait olduğu hesap; oturum yoksa null.
  String? get uid => _uid;

  LibraryLoadState get loadState => _loadState;

  /// [uid] kullanıcısının kütüphanesini [collection]'dan yükler ve dinler.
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
    return _listen(uid, collection);
  }

  /// Okuma hata verdiyse aynı hesabın kütüphanesini yeniden dinler.
  Future<void> retry() {
    final uid = _uid;
    final collection = _collection;
    if (uid == null ||
        collection == null ||
        _loadState != LibraryLoadState.error) {
      return Future.value();
    }
    return _listen(uid, collection);
  }

  Future<void> _listen(
    String uid,
    CollectionReference<Map<String, dynamic>> collection,
  ) {
    _subscription?.cancel();
    _serverWaitTimer?.cancel();
    _serverWaitTimer = null;
    _loadState = LibraryLoadState.loading;
    notifyListeners();

    final firstLoad = Completer<void>();
    void markReady() {
      _serverWaitTimer?.cancel();
      _serverWaitTimer = null;
      _loadState = LibraryLoadState.ready;
      if (!firstLoad.isCompleted) firstLoad.complete();
    }

    // Metadata değişiklikleri de dinlenir: boş kütüphanede önbellekten
    // sunucuya geçiş ancak böyle haber verilir.
    _subscription = collection.snapshots(includeMetadataChanges: true).listen(
      (snapshot) {
        // Hesap değiştiyse eski hesabın geç gelen okuması yeni hesaba
        // karışmasın.
        if (_uid != uid) return;
        _entries
          ..clear()
          ..addEntries(snapshot.docs.map(_fromDoc).nonNulls);
        // Önbellekten gelen ilk boş liste "kütüphanen boş" demek değildir;
        // sunucunun cevabını bekle.
        final cachedEmpty =
            _loadState == LibraryLoadState.loading &&
            snapshot.metadata.isFromCache &&
            snapshot.docs.isEmpty;
        if (cachedEmpty) {
          _serverWaitTimer ??= Timer(serverWait, () {
            if (_uid != uid || _loadState != LibraryLoadState.loading) return;
            markReady();
            notifyListeners();
          });
        } else {
          markReady();
        }
        notifyListeners();
      },
      onError: (Object e) {
        if (_uid != uid) return;
        debugPrint('[Kütüphane] users/$uid/library okunamadı · $e');
        _serverWaitTimer?.cancel();
        _serverWaitTimer = null;
        _loadState = LibraryLoadState.error;
        notifyListeners();
        if (!firstLoad.isCompleted) firstLoad.complete();
      },
    );
    return firstLoad.future;
  }

  /// Dinlemeyi bırakır ve bellekteki listeyi boşaltır (çıkış yapılınca).
  void stop() {
    _subscription?.cancel();
    _subscription = null;
    _serverWaitTimer?.cancel();
    _serverWaitTimer = null;
    _collection = null;
    _uid = null;
    _loadState = LibraryLoadState.idle;
    _entries.clear();
    notifyListeners();
  }

  /// Bozuk bir belge tüm listeyi düşürmesin diye atlanır.
  static MapEntry<String, LibraryEntry>? _fromDoc(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    try {
      return MapEntry(doc.id, LibraryEntry.fromMap(doc.data()));
    } catch (e) {
      debugPrint('[Kütüphane] ${doc.id} okunamadı · $e');
      return null;
    }
  }

  void _save(LibraryEntry entry) {
    _collection
        ?.doc(entry.item.id)
        .set(entry.toMap())
        .catchError((Object e) => SaveErrors.report(
            'Kütüphane ${entry.item.id}', e));
  }

  void _delete(String itemId) {
    _collection?.doc(itemId).delete().catchError(
        (Object e) => SaveErrors.report('Kütüphane $itemId', e));
  }

  List<LibraryEntry> get entries => _entries.values.toList();

  LibraryEntry? entryFor(ContentItem item) => _entries[item.id];

  /// Koleksiyonlar yalnızca içerik kimliği tuttuğu için kimlikle arama.
  LibraryEntry? entryById(String itemId) => _entries[itemId];

  bool contains(ContentItem item) => _entries.containsKey(item.id);

  LibraryEntry _ensure(ContentItem item) =>
      _entries.putIfAbsent(item.id, () => LibraryEntry(item: item));

  void add(ContentItem item) {
    _save(_ensure(item));
    notifyListeners();
  }

  /// Kütüphaneden siler; içerik bütün koleksiyonlardan da çıkar.
  void remove(ContentItem item) {
    _entries.remove(item.id);
    _delete(item.id);
    CollectionStore.instance.removeEverywhere(item.id);
    notifyListeners();
  }

  void toggleFavorite(ContentItem item) {
    final entry = _ensure(item);
    entry.favorite = !entry.favorite;
    _save(entry);
    notifyListeners();
  }

  void rate(ContentItem item, int rating) {
    final entry = _ensure(item)..userRating = rating;
    _save(entry);
    notifyListeners();
  }

  /// Durumu değiştirir; "Bitti" seçilince ilerleme %100 olur ve tamamlanma
  /// tarihi kaydedilir.
  void setStatus(ContentItem item, LibraryStatus status) {
    final entry = _ensure(item);
    entry.status = status;
    switch (status) {
      case LibraryStatus.planned:
        entry.progress = 0;
        entry.completedAt = null;
      case LibraryStatus.inProgress:
        if (entry.progress == 0 || entry.progress == 1) entry.progress = 0.3;
        entry.completedAt = null;
      case LibraryStatus.done:
        entry.progress = 1;
        entry.completedAt = DateTime.now();
      case LibraryStatus.dropped:
        entry.completedAt = null;
    }
    _save(entry);
    notifyListeners();
  }

  /// Detay ekranındaki ilerleme çubuğu (0-1). Durum ilerlemeyle uyumlu
  /// tutulur: %100 olunca "Bitti" ve tamamlanma tarihi; %100'den geri
  /// çekilince ya da planlanmış bir içerik ilerleyince "Devam ediyor".
  void setProgress(ContentItem item, double progress) {
    final entry = _ensure(item);
    entry.progress = progress.clamp(0.0, 1.0).toDouble();
    if (entry.progress == 1) {
      entry.status = LibraryStatus.done;
      entry.completedAt ??= DateTime.now();
    } else {
      if (entry.status == LibraryStatus.done ||
          (entry.status == LibraryStatus.planned && entry.progress > 0)) {
        entry.status = LibraryStatus.inProgress;
      }
      entry.completedAt = null;
    }
    _save(entry);
    notifyListeners();
  }

  /// Testler için kütüphaneyi boşaltır.
  @visibleForTesting
  void clear() {
    _entries.clear();
    notifyListeners();
  }

  /// Kütüphanem sekmeleri: İzlenecek, Okunan, Oynanan, Favoriler.
  List<LibraryEntry> watchList() =>
      entries.where((e) => e.item.type == ContentType.film).toList();

  List<LibraryEntry> readList() =>
      entries.where((e) => e.item.type == ContentType.book).toList();

  List<LibraryEntry> playList() =>
      entries.where((e) => e.item.type == ContentType.game).toList();

  List<LibraryEntry> favorites() => entries.where((e) => e.favorite).toList();

  /// Kütüphanem çipleri: [status] verilirse yalnızca o durumdakiler
  /// (null = Tümü), ardından [sort]'a göre sıralanır.
  /// - Son eklenen: en yeni eklenen başta.
  /// - Puana göre: kullanıcının puanı yüksek olan başta; puanlanmamışlar
  ///   sonda (aralarında API puanına göre).
  /// - İsme göre: A'dan Z'ye.
  static List<LibraryEntry> filterAndSort(
    List<LibraryEntry> entries, {
    LibraryStatus? status,
    LibrarySort sort = LibrarySort.recent,
  }) {
    final result = [
      for (final e in entries)
        if (status == null || e.status == status) e,
    ];
    int byName(LibraryEntry a, LibraryEntry b) =>
        a.item.title.toLowerCase().compareTo(b.item.title.toLowerCase());

    switch (sort) {
      case LibrarySort.recent:
        result.sort((a, b) => b.addedAt.compareTo(a.addedAt));
      case LibrarySort.rating:
        result.sort((a, b) {
          final byUser = (b.userRating ?? 0).compareTo(a.userRating ?? 0);
          if (byUser != 0) return byUser;
          final byApi = b.item.rating.compareTo(a.item.rating);
          return byApi != 0 ? byApi : byName(a, b);
        });
      case LibrarySort.name:
        result.sort(byName);
    }
    return result;
  }
}
