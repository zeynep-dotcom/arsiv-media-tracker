import 'dart:math' as math;

import 'package:arsiv_app/core/config/genre_map.dart';
import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/models/discovery_request.dart';
import 'package:arsiv_app/models/discovery_result.dart';
import 'package:arsiv_app/models/library_entry.dart';
import 'package:arsiv_app/services/app_services.dart';

/// Öneri motoru (Ahmet): her aday içeriğe 0-1 arası bir puan verir.
///
///   puan = 0,7 × tür uyumu + 0,3 × API puanı / 10
///
/// Tür uyumu, kullanıcının tür profilinden gelir:
/// - "Hangi türleri seversin?" ekranında seçilen her tür: 2
/// - Kütüphanedeki her içeriğin türleri: 1, favoriyse +1, kullanıcı puanı
///   verdiyse +(puan - 5) / 5; "Yarım kaldı" olanlar sayılmaz.
/// Profil en yüksek türe göre 0-1'e ölçeklenir; bir adayın tür uyumu,
/// türleri arasında profilde en yüksek olanın değeridir.
///
/// Kütüphanesi boş yeni kullanıcıda profil yalnızca seçtiği türlerden
/// oluşur; hiç tercih yoksa öneriler API puanına göre sıralanır.
/// Kütüphanede zaten olan içerik önerilmez.
class RecommendationService {
  RecommendationService._();

  static const double genreWeight = 0.7;
  static const double ratingWeight = 0.3;

  /// Türe göre ek aday çekilirken kullanılan en fazla tür sayısı.
  static const int candidateGenres = 3;

  /// "Bu haftanın önerisi" en iyi kaç öneri arasında haftalık döner.
  static const int weeklyPool = 3;

  /// Bir tür adını GenreMap etiketine çevirir ("Science Fiction" →
  /// "Bilim kurgu", "Humor" → "Komedi"). Tabloda yoksa null.
  static String? canonical(String raw) {
    final match = GenreMap.match(raw);
    if (match != null) return match.label;
    final q = GenreMap.normalize(raw);
    for (final genre in GenreMap.all) {
      if (GenreMap.normalize(genre.booksSubject) == q ||
          GenreMap.normalize(genre.rawgValue) == q) {
        return genre.label;
      }
    }
    return null;
  }

  static Set<String> _genresOf(ContentItem item) =>
      item.genres.map(canonical).nonNulls.toSet();

  /// Kütüphanedeki bir içeriğin profile katkısı (0-3).
  static double entryWeight(LibraryEntry entry) {
    if (entry.status == LibraryStatus.dropped) return 0;
    var weight = 1.0;
    if (entry.favorite) weight += 1;
    final rating = entry.userRating;
    if (rating != null) weight += (rating - 5) / 5;
    return weight.clamp(0.0, 3.0).toDouble();
  }

  /// Tür etiketi → 0-1 ağırlık. Hiç sinyal yoksa boş harita.
  static Map<String, double> genreProfile({
    Iterable<LibraryEntry> library = const [],
    Iterable<String> favoriteGenres = const [],
  }) {
    final raw = <String, double>{};
    void add(String genre, double weight) =>
        raw[genre] = (raw[genre] ?? 0) + weight;

    for (final genre in favoriteGenres.map(canonical).nonNulls.toSet()) {
      add(genre, 2);
    }
    for (final entry in library) {
      final weight = entryWeight(entry);
      if (weight <= 0) continue;
      for (final genre in _genresOf(entry.item)) {
        add(genre, weight);
      }
    }

    final top = raw.values.fold(0.0, math.max);
    if (top <= 0) return {};
    return {
      for (final e in raw.entries)
        if (e.value > 0) e.key: e.value / top,
    };
  }

  /// Profilde en ağır [count] tür, ağırdan hafife.
  static List<String> topGenres(Map<String, double> profile, {int count = 3}) {
    final sorted = profile.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return [for (final e in sorted.take(count)) e.key];
  }

  /// 0-1 arası tür uyumu.
  static double genreMatch(ContentItem item, Map<String, double> profile) =>
      _genresOf(item).map((g) => profile[g] ?? 0).fold(0.0, math.max);

  /// 0-1 arası öneri puanı: %70 tür uyumu, %30 API puanı.
  static double score(ContentItem item, Map<String, double> profile) =>
      genreWeight * genreMatch(item, profile) +
      ratingWeight * (item.rating.clamp(0.0, 10.0) / 10);

  /// Adayları puana göre sıralar; tekrarları ve [exclude] içindeki
  /// kimlikleri (kütüphanedekiler) atar. Eşitlikte API puanı, sonra ad.
  static List<ContentItem> rank(
    Iterable<ContentItem> candidates, {
    required Map<String, double> profile,
    Set<String> exclude = const {},
  }) {
    final unique = <String, ContentItem>{};
    for (final item in candidates) {
      if (!exclude.contains(item.id)) unique.putIfAbsent(item.id, () => item);
    }
    final scores = {
      for (final item in unique.values) item.id: score(item, profile),
    };
    return unique.values.toList()..sort((a, b) {
      final byScore = scores[b.id]!.compareTo(scores[a.id]!);
      if (byScore != 0) return byScore;
      final byRating = b.rating.compareTo(a.rating);
      return byRating != 0 ? byRating : a.title.compareTo(b.title);
    });
  }

  /// Sıralı listeden haftanın önerisi: en iyi [weeklyPool] öneri haftadan
  /// haftaya sırayla gösterilir, hafta içinde aynı kalır.
  static ContentItem? weeklyPick(List<ContentItem> ranked, {DateTime? now}) {
    if (ranked.isEmpty) return null;
    final week =
        (now ?? DateTime.now()).millisecondsSinceEpoch ~/
        const Duration(days: 7).inMilliseconds;
    return ranked[week % math.min(weeklyPool, ranked.length)];
  }

  /// [genres] türlerinde film, kitap ve oyun adayları. Bir servis hata
  /// verirse o kısım atlanır. Gelen içeriğin türleri arasında aranan tür
  /// yoksa eklenir (Google Books kategorileri tür adını içermeyebilir).
  static Future<List<ContentItem>> genreCandidates(
    Iterable<String> genres,
  ) async {
    final requests = <Future<List<ContentItem>>>[];
    for (final label in genres) {
      final genre = GenreMap.match(label);
      if (genre == null) continue;
      for (final type in ContentType.values) {
        requests.add(
          AppServices.forType(type)
              .getByGenre(genre)
              .then((items) => [for (final item in items) _tag(item, genre)])
              .catchError((Object _) => <ContentItem>[]),
        );
      }
    }
    final lists = await Future.wait(requests);
    return [for (final list in lists) ...list];
  }

  static ContentItem _tag(ContentItem item, Genre genre) =>
      _genresOf(item).contains(genre.label)
      ? item
      : item.copyWith(genres: [...item.genres, genre.label]);

  /// Keşfet'teki "Bu haftanın önerisi": [popular] satırlarının içerikleri ile
  /// profildeki ilk türlerin içerikleri birlikte sıralanır. Öneri yoksa null.
  static Future<ContentItem?> loadWeeklyPick({
    required Iterable<ContentItem> popular,
    required List<LibraryEntry> library,
    required List<String> favoriteGenres,
    DateTime? now,
  }) async {
    final profile = genreProfile(
      library: library,
      favoriteGenres: favoriteGenres,
    );
    final byGenre = await genreCandidates(
      topGenres(profile, count: candidateGenres),
    );
    final ranked = rank(
      [...popular, ...byGenre],
      profile: profile,
      exclude: {for (final e in library) e.item.id},
    );
    return weeklyPick(ranked, now: now);
  }

  // ---------------------------------------------------------------------
  // Hafta 7 · "Bu içerikten keşfet": seçilen tek kaynaktan öneri.
  // ---------------------------------------------------------------------

  /// "Bu içerikten keşfet" sonucunda en fazla kaç öneri döner.
  static const int discoveryLimit = 6;

  /// [source]'un ortak tür tablosundaki türleri, kaynaktaki sırayla.
  static List<Genre> sourceGenres(ContentItem source) {
    final result = <Genre>[];
    for (final raw in source.genres) {
      final label = canonical(raw);
      if (label == null) continue;
      final genre = GenreMap.match(label);
      if (genre != null && !result.contains(genre)) result.add(genre);
    }
    return result;
  }

  /// Kullanıcının seçtiği tek kaynaktan hedef alanda öneri üretir.
  ///
  /// Kurallar (docs/hafta7/kesif_sozlesmesi.md):
  /// - Yalnızca kaynağın kendi türleri kullanılır; kullanıcının genel zevk
  ///   profili, tür tercihleri ya da puanları gerekçeye karışmaz.
  /// - Adaylar hedef alanın servisinden, kaynağın her türü için
  ///   `getByGenre` ile toplanır.
  /// - Tür kanıtı: aday ancak kendi tür listesinde (ContentItem.genres)
  ///   kaynakla ortak bir tür varsa kabul edilir. Sorgulanan tür adaya
  ///   etiket olarak eklenmez; servis kanıtladığı türü kendisi yazar.
  /// - [libraryIds] (kütüphanedeki her durum), [hiddenIds], kaynağın
  ///   kendisi, hedef alandan olmayanlar ve tekrarlar elenir.
  /// - Puan: 0,7 × (ortak tür sayısı / kaynağın tür sayısı) +
  ///   0,3 × API puanı / 10. API puanı yoksa (0) o kısım 0 sayılır; aday
  ///   elenmez, yalnızca geride kalır.
  /// - Eşitlikte sıra: ortak tür sayısı, API puanı, ad (Türkçe karakterden
  ///   bağımsız), kimlik. Aynı girdi her zaman aynı sırayı verir.
  /// - En fazla [discoveryLimit] öneri döner.
  ///
  /// Bir türün isteği hata verirse diğer türlerin sonuçlarıyla devam edilir;
  /// hepsi hata verirse [DiscoveryStatus.serviceError] döner.
  static Future<DiscoveryResult> recommendFrom(
    DiscoveryRequest request, {
    Set<String> libraryIds = const {},
    Set<String> hiddenIds = const {},
  }) async {
    final source = request.sourceItem;
    final genres = sourceGenres(source);
    final genreLabels = [for (final g in genres) g.label];
    if (genres.isEmpty) {
      return DiscoveryResult(
        request: request,
        status: DiscoveryStatus.genreNotFound,
      );
    }

    final service = AppServices.forType(request.targetType);
    final outcomes = await Future.wait([
      for (final genre in genres)
        service
            .getByGenre(genre)
            .then<(List<ContentItem>, Object?)>((items) => (items, null))
            .catchError((Object e) => (const <ContentItem>[], e as Object?)),
    ]);
    if (outcomes.every((o) => o.$2 != null)) {
      return DiscoveryResult(
        request: request,
        status: DiscoveryStatus.serviceError,
        sourceGenres: genreLabels,
        errorMessage: '${outcomes.first.$2}',
      );
    }

    final excluded = {...libraryIds, ...hiddenIds, source.id};
    final candidates = <String, ContentItem>{};
    final matched = <String, Set<String>>{};
    for (final (items, _) in outcomes) {
      for (final item in items) {
        if (item.type != request.targetType || excluded.contains(item.id)) {
          continue;
        }
        final shared = _genresOf(item).intersection(genreLabels.toSet());
        if (shared.isEmpty) continue;
        candidates.putIfAbsent(item.id, () => item);
        (matched[item.id] ??= <String>{}).addAll(shared);
      }
    }
    if (candidates.isEmpty) {
      return DiscoveryResult(
        request: request,
        status: DiscoveryStatus.noMatch,
        sourceGenres: genreLabels,
      );
    }

    final matches = [
      for (final item in candidates.values)
        DiscoveryMatch(
          item: item,
          // Kaynaktaki sırayla.
          matchedGenres: [
            for (final label in genreLabels)
              if (matched[item.id]!.contains(label)) label,
          ],
          score:
              genreWeight * matched[item.id]!.length / genreLabels.length +
              ratingWeight * (item.rating.clamp(0.0, 10.0) / 10),
        ),
    ]..sort(_compareMatches);

    return DiscoveryResult(
      request: request,
      status: DiscoveryStatus.success,
      matches: matches.take(discoveryLimit).toList(),
      sourceGenres: genreLabels,
    );
  }

  static int _compareMatches(DiscoveryMatch a, DiscoveryMatch b) {
    var c = b.score.compareTo(a.score);
    if (c != 0) return c;
    c = b.matchedGenres.length.compareTo(a.matchedGenres.length);
    if (c != 0) return c;
    c = b.item.rating.compareTo(a.item.rating);
    if (c != 0) return c;
    c = GenreMap.normalize(a.item.title)
        .compareTo(GenreMap.normalize(b.item.title));
    return c != 0 ? c : a.item.id.compareTo(b.item.id);
  }
}
