import 'package:flutter/foundation.dart';

import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/models/library_entry.dart';
import 'package:arsiv_app/services/library_store.dart';

/// "Bu içerikten keşfet" kaynak listesinin durumu. Ekran her birinde ayrı
/// bir şey gösterir.
enum SourcesStatus {
  /// Kütüphane henüz gelmedi: yükleniyor göstergesi.
  loading,

  /// En az bir tamamlanmış kaynak var: kartlar.
  ready,

  /// Kütüphane geldi ama tamamlanmış film/kitap/oyun yok:
  /// "Henüz tamamladığın bir içerik yok."
  empty,

  /// Kütüphane okunamadı: hata mesajı ve [DiscoverySources.retry].
  error,
}

/// Seçim neden düştü? Ekran kullanıcıya bunu söyleyebilir.
enum SelectionLoss {
  /// Kaynak kütüphaneden silindi.
  removed,

  /// Kaynak artık "Tamamlandı" değil.
  notCompleted,

  /// Çıkış yapıldı ya da başka hesaba geçildi.
  accountChanged,
}

/// "Bu içerikten keşfet" için seçilebilir kaynaklar (Hafta 7 · Akif).
///
/// Yeni bir Firestore koleksiyonu açmaz; [LibraryStore]'daki mevcut hesabın
/// kayıtlarından "Tamamlandı" olan film, kitap ve oyunları verir. Diziler ve
/// ileride eklenecek başka alanlar bu akışın dışında kalır.
///
/// Seçili kaynağı da burada tutar: kaynak silinirse, "Tamamlandı"dan
/// çıkarılırsa ya da hesap değişirse seçim kendiliğinden düşer ve
/// [selectionLoss] nedenini söyler. Yeni istek ancak [canStartRequest]
/// doğruyken başlatılmalı; geç gelen bir sonucu göstermeden önce
/// [isCurrentAccount] ile isteğin hâlâ bu hesaba ait olduğu kontrol edilir.
class DiscoverySources extends ChangeNotifier {
  DiscoverySources({LibraryStore? library})
    : _library = library ?? LibraryStore.instance {
    _library.addListener(_onLibraryChanged);
    _rebuild();
  }

  static final DiscoverySources instance = DiscoverySources();

  /// Bu akışta kaynak olabilen alanlar (Ahmet'in DiscoveryRequest'iyle aynı).
  static const supportedTypes = {
    ContentType.film,
    ContentType.book,
    ContentType.game,
  };

  final LibraryStore _library;

  String? _ownerUid;
  List<ContentItem> _sources = const [];
  ContentItem? _selected;
  SelectionLoss? _selectionLoss;

  SourcesStatus get status => switch (_library.loadState) {
    LibraryLoadState.idle || LibraryLoadState.loading => SourcesStatus.loading,
    LibraryLoadState.error => SourcesStatus.error,
    LibraryLoadState.ready =>
      _sources.isEmpty ? SourcesStatus.empty : SourcesStatus.ready,
  };

  /// Mevcut hesabın tamamlanmış film/kitap/oyunları; en son tamamlanan başta.
  /// Kartlar afiş, başlık, tür ve tür etiketlerini [ContentItem]'dan alır.
  /// Liste yalnızca [status] [SourcesStatus.ready] iken doludur.
  List<ContentItem> get completedSources =>
      status == SourcesStatus.ready ? _sources : const [];

  /// Listenin ait olduğu hesap; oturum yoksa null.
  String? get ownerUid => _ownerUid;

  /// Kullanıcının seçtiği kaynak; seçim yoksa ya da düştüyse null.
  ContentItem? get selected => _selected;

  /// Son seçim neden düştü? Yeni seçim yapılınca ya da
  /// [clearSelection] çağrılınca sıfırlanır.
  SelectionLoss? get selectionLoss => _selectionLoss;

  /// Seçili kaynak hâlâ bu hesabın tamamlanmış bir kaydıysa doğru.
  bool get canStartRequest {
    final selected = _selected;
    return selected != null && isValidSource(selected);
  }

  /// [item] mevcut hesabın kütüphanesinde "Tamamlandı" durumunda bir film,
  /// kitap ya da oyunsa doğru.
  /// Liste yüklenirken ya da okunamamışken doğrulanamaz, yanlış döner.
  bool isValidSource(ContentItem item) =>
      _ownerUid != null &&
      _library.loadState == LibraryLoadState.ready &&
      _sources.any((source) => source.id == item.id);

  /// Bir istek başlatılırken [ownerUid] saklanır; sonuç geldiğinde bununla
  /// karşılaştırılır. Hesap değiştiyse sonuç gösterilmez.
  bool isCurrentAccount(String? uid) => uid != null && uid == _ownerUid;

  /// [item]'ı kaynak olarak seçer. Geçerli bir kaynak değilse seçmez ve
  /// false döner.
  bool select(ContentItem item) {
    if (!isValidSource(item)) return false;
    _selected = _sources.firstWhere((source) => source.id == item.id);
    _selectionLoss = null;
    notifyListeners();
    return true;
  }

  void clearSelection() {
    if (_selected == null && _selectionLoss == null) return;
    _selected = null;
    _selectionLoss = null;
    notifyListeners();
  }

  /// Kütüphane okunamadıysa yeniden dener.
  Future<void> retry() => _library.retry();

  void _onLibraryChanged() {
    _rebuild();
    notifyListeners();
  }

  void _rebuild() {
    final uid = _library.uid;
    final accountChanged = uid != _ownerUid;
    _ownerUid = uid;

    final completed =
        _library.entries
            .where(
              (entry) =>
                  entry.status == LibraryStatus.done &&
                  supportedTypes.contains(entry.item.type),
            )
            .toList()
          ..sort(_newestCompletedFirst);
    _sources = List.unmodifiable(completed.map((entry) => entry.item));

    final selected = _selected;
    if (selected == null) return;
    if (accountChanged) {
      _dropSelection(SelectionLoss.accountChanged);
    } else if (_library.loadState != LibraryLoadState.ready) {
      // Liste yeniden yükleniyor ya da okunamadı: seçim kalır ama
      // doğrulanamadığı için canStartRequest yanlış olur.
      return;
    } else if (!isValidSource(selected)) {
      final entry = _library.entryById(selected.id);
      _dropSelection(
        entry == null ? SelectionLoss.removed : SelectionLoss.notCompleted,
      );
    } else {
      // Aynı kayıt güncellendiyse (ör. afiş) yeni hâlini tut.
      _selected = _sources.firstWhere((source) => source.id == selected.id);
    }
  }

  void _dropSelection(SelectionLoss reason) {
    _selected = null;
    _selectionLoss = reason;
  }

  static int _newestCompletedFirst(LibraryEntry a, LibraryEntry b) {
    final aTime = a.completedAt ?? a.addedAt;
    final bTime = b.completedAt ?? b.addedAt;
    final byTime = bTime.compareTo(aTime);
    if (byTime != 0) return byTime;
    return a.item.title.toLowerCase().compareTo(b.item.title.toLowerCase());
  }

  @override
  void dispose() {
    _library.removeListener(_onLibraryChanged);
    super.dispose();
  }
}
