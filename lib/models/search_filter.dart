import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';

/// Ara ekranında sonuçların sıralanma biçimi.
enum SearchSort {
  /// API'nin döndürdüğü sıra (popülerlik / arama uygunluğu). Birden çok
  /// kaynak varsa her kaynağın 1. sonucu, sonra 2. sonucu… sırayla gelir;
  /// böylece bir API'nin bütün sonuçları ötekilerin önüne geçmez.
  popularity('Popülerlik'),

  /// Puanı yüksek olan önce; puanı olmayanlar en sonda.
  rating('Puan'),

  /// Yeni olan önce; yılı bilinmeyenler en sonda.
  year('Yıl');

  const SearchSort(this.label);
  final String label;
}

/// Ara ekranının gelişmiş filtreleri (Enes, Hafta 5).
///
/// Saf Dart: ekrandan bağımsız test edilebilir. Filtreler TMDB, Google Books
/// ve RAWG sonuçlarına aynı şekilde uygulanır, çünkü üçü de [ContentItem]
/// modelindeki `type`, `year` ve `rating` (0–10) alanlarını doldurur.
///
/// ```dart
/// const filter = SearchFilter(minYear: 2010, minRating: 7, sort: SearchSort.rating);
/// final shown = filter.apply(results);
/// ```
class SearchFilter {
  const SearchFilter({
    this.type,
    this.minYear,
    this.maxYear,
    this.minRating = 0,
    this.sort = SearchSort.popularity,
  });

  /// Yalnızca bu tür (Filmler, Diziler, Kitaplar, Oyunlar). null = Tümü.
  final ContentType? type;

  /// Yıl aralığı (iki uç dahil). null = o yönde sınır yok.
  /// Sınır konunca yılı bilinmeyen (0) içerikler gizlenir.
  final int? minYear;
  final int? maxYear;

  /// En düşük puan (0–10). 0 = puan filtresi yok; 0'dan büyükse puanı
  /// olmayan içerikler gizlenir.
  final double minRating;

  final SearchSort sort;

  /// Kaydırıcıların sınırları.
  static const int firstYear = 1900;
  static int get lastYear => DateTime.now().year;
  static const double maxRating = 9;

  /// Tür dışında bir filtre ya da sıralama seçili mi? ("Temizle" butonu ve
  /// "Filtreler" rozetindeki sayı bunu kullanır.)
  bool get hasYearRange => minYear != null || maxYear != null;
  bool get hasMinRating => minRating > 0;
  bool get hasCustomSort => sort != SearchSort.popularity;

  int get activeCount =>
      (hasYearRange ? 1 : 0) + (hasMinRating ? 1 : 0) + (hasCustomSort ? 1 : 0);

  /// Tür seçimi dahil herhangi bir şey varsayılandan farklı mı?
  bool get isActive => type != null || activeCount > 0;

  /// Sonuçları süzer ve sıralar. [items] API'den gelen sırada olmalıdır;
  /// popülerlik sırası bu sıradan hesaplanır. Liste değiştirilmez.
  List<ContentItem> apply(List<ContentItem> items) {
    final kept = [
      for (final (index, item) in items.indexed)
        if (matches(item)) (index: index, item: item),
    ];

    switch (sort) {
      case SearchSort.popularity:
        // Her öğenin kendi türü içindeki sırası: Film 1, Kitap 1, Oyun 1,
        // Film 2... Eşitlikte ilk geldiği yer korunur.
        final seen = <ContentType, int>{};
        final rank = <int, int>{
          for (final e in kept)
            e.index: seen.update(e.item.type, (v) => v + 1, ifAbsent: () => 0),
        };
        kept.sort((a, b) {
          final byRank = rank[a.index]!.compareTo(rank[b.index]!);
          return byRank != 0 ? byRank : a.index.compareTo(b.index);
        });
      case SearchSort.rating:
        kept.sort((a, b) {
          final byRating = b.item.rating.compareTo(a.item.rating);
          return byRating != 0 ? byRating : a.index.compareTo(b.index);
        });
      case SearchSort.year:
        kept.sort((a, b) {
          // Yılı bilinmeyen (0) en sona.
          final ya = a.item.year > 0 ? a.item.year : -1;
          final yb = b.item.year > 0 ? b.item.year : -1;
          final byYear = yb.compareTo(ya);
          return byYear != 0 ? byYear : a.index.compareTo(b.index);
        });
    }
    return [for (final e in kept) e.item];
  }

  /// Tek bir içerik filtrelere uyuyor mu?
  bool matches(ContentItem item) {
    if (type != null && item.type != type) return false;
    if (hasYearRange) {
      if (item.year <= 0) return false;
      if (minYear != null && item.year < minYear!) return false;
      if (maxYear != null && item.year > maxYear!) return false;
    }
    if (hasMinRating && item.rating < minRating) return false;
    return true;
  }

  /// Türü koruyup yıl, puan ve sıralamayı sıfırlar ("Temizle").
  SearchFilter cleared() => SearchFilter(type: type);

  /// Verilen alanları değiştirir. Yıl sınırını kaldırmak için
  /// [clearMinYear] / [clearMaxYear], türü "Tümü" yapmak için [clearType].
  SearchFilter copyWith({
    ContentType? type,
    bool clearType = false,
    int? minYear,
    bool clearMinYear = false,
    int? maxYear,
    bool clearMaxYear = false,
    double? minRating,
    SearchSort? sort,
  }) =>
      SearchFilter(
        type: clearType ? null : (type ?? this.type),
        minYear: clearMinYear ? null : (minYear ?? this.minYear),
        maxYear: clearMaxYear ? null : (maxYear ?? this.maxYear),
        minRating: minRating ?? this.minRating,
        sort: sort ?? this.sort,
      );

  /// Yıl aralığının kısa yazısı: "2010–2020", "2010 ve sonrası",
  /// "1999 ve öncesi"; sınır yoksa null.
  String? get yearLabel {
    if (minYear != null && maxYear != null) {
      return minYear == maxYear ? '$minYear' : '$minYear–$maxYear';
    }
    if (minYear != null) return '$minYear ve sonrası';
    if (maxYear != null) return '$maxYear ve öncesi';
    return null;
  }

  /// En düşük puanın kısa yazısı: "★ 7+", "★ 7.5+"; filtre yoksa null.
  String? get ratingLabel {
    if (!hasMinRating) return null;
    final value = minRating == minRating.roundToDouble()
        ? minRating.toStringAsFixed(0)
        : minRating.toStringAsFixed(1);
    return '★ $value+';
  }

  @override
  bool operator ==(Object other) =>
      other is SearchFilter &&
      other.type == type &&
      other.minYear == minYear &&
      other.maxYear == maxYear &&
      other.minRating == minRating &&
      other.sort == sort;

  @override
  int get hashCode => Object.hash(type, minYear, maxYear, minRating, sort);

  @override
  String toString() => 'SearchFilter(type: ${type?.name}, years: '
      '$minYear–$maxYear, minRating: $minRating, sort: ${sort.name})';
}
