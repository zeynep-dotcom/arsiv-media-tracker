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

/// Kullanıcının kütüphanesi. Oturum açılınca (AuthGate [start] çağırır)
/// users/{uid}/library koleksiyonunu dinler; her değişiklik önce bellekte
/// yapılır, sonra Firestore'a yazılır. Oturum yokken yalnızca bellekte tutar.
/// Firestore bir yazmayı reddederse "Kaydedilemedi. Tekrar dene." çıkar.
class LibraryStore extends ChangeNotifier {
  LibraryStore._();

  static final LibraryStore instance = LibraryStore._();

  final Map<String, LibraryEntry> _entries = {};

  String? _uid;
  CollectionReference<Map<String, dynamic>>? _collection;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _subscription;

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

    final firstLoad = Completer<void>();
    _subscription = collection.snapshots().listen(
      (snapshot) {
        _entries
          ..clear()
          ..addEntries(snapshot.docs.map(_fromDoc).nonNulls);
        notifyListeners();
        if (!firstLoad.isCompleted) firstLoad.complete();
      },
      onError: (Object e) {
        debugPrint('[Kütüphane] users/$uid/library okunamadı · $e');
        if (!firstLoad.isCompleted) firstLoad.complete();
      },
    );
    return firstLoad.future;
  }

  /// Dinlemeyi bırakır ve bellekteki listeyi boşaltır (çıkış yapılınca).
  void stop() {
    _subscription?.cancel();
    _subscription = null;
    _collection = null;
    _uid = null;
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

  /// Silinen bir kaydı durumu, puanı, ilerlemesi ve eklenme tarihiyle geri
  /// koyar (Kütüphanem'deki "Geri al").
  void restore(LibraryEntry entry) {
    final copy = entry.copy();
    _entries[copy.item.id] = copy;
    _save(copy);
    notifyListeners();
  }

  /// Detay ekranı servisten zengin bilgiyi (ör. sayfa sayısı, süre) alınca
  /// kütüphanedeki kaydın içerik bilgisini günceller; böylece Kütüphanem
  /// satırında da ilerleme birimle görünür. İçerik kütüphanede değilse ya da
  /// uzunluk değişmediyse bir şey yapmaz.
  void updateItem(ContentItem item) {
    final entry = _entries[item.id];
    if (entry == null || item.length == null) return;
    if (entry.item.length == item.length) return;
    final updated = entry.copy(item: item);
    _entries[item.id] = updated;
    _save(updated);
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

  /// Kütüphanem sekmeleri: Filmler, Kitaplar, Oyunlar, Favoriler.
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
  ///
  /// [query] boş değilse yalnızca adı ya da yazarı / yönetmeni / geliştiricisi
  /// ([ContentItem.creator]) aramayla eşleşenler kalır; eşleşme büyük/küçük
  /// harften ve Türkçe karakterden bağımsızdır (bkz. [searchKey]). Süzme
  /// bellekte yapılır, Firestore'a ek okuma gitmez.
  static List<LibraryEntry> filterAndSort(
    List<LibraryEntry> entries, {
    LibraryStatus? status,
    LibrarySort sort = LibrarySort.recent,
    String query = '',
  }) {
    final key = searchKey(query);
    final result = [
      for (final e in entries)
        if ((status == null || e.status == status) && _matches(e, key)) e,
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

  /// Kütüphanem araması: [key] boşsa her kayıt eşleşir; değilse adın ya da
  /// yaratıcının (yazar / yönetmen / geliştirici) içinde geçmesi yeterli.
  static bool _matches(LibraryEntry entry, String key) {
    if (key.isEmpty) return true;
    final creator = entry.item.creator;
    return searchKey(entry.item.title).contains(key) ||
        (creator != null && searchKey(creator).contains(key));
  }

  /// Aramada karşılaştırma için metni sadeleştirir: küçük harf, Türkçe
  /// karakterler (ı/İ, ş, ğ, ü, ö, ç) sade karşılıklarına, fazla boşluklar
  /// teke. Örn. "  KÜRK   Mantolu " → "kurk mantolu", "sefıller" → "sefiller".
  ///
  /// Not: Ahmet'in `text_normalizer.dart` dosyası main'e girince bu fonksiyon
  /// onun `normalize` fonksiyonuna yönlendirilebilir.
  static String searchKey(String text) {
    final buffer = StringBuffer();
    for (final rune in text.runes) {
      final char = String.fromCharCode(rune);
      buffer.write(switch (char) {
        'I' || 'İ' || 'ı' || 'i' => 'i',
        'Ş' || 'ş' => 's',
        'Ğ' || 'ğ' => 'g',
        'Ü' || 'ü' => 'u',
        'Ö' || 'ö' => 'o',
        'Ç' || 'ç' => 'c',
        _ => char.toLowerCase(),
      });
    }
    return buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  }
}
