import 'package:http/http.dart' as http;

import 'package:arsiv_app/core/config/env.dart';
import 'package:arsiv_app/core/config/genre_map.dart';
import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/services/content_service.dart';
import 'package:arsiv_app/services/google_books_service.dart';
import 'package:arsiv_app/services/http_json.dart';

/// TMDB film servisi (Ali Kağan).
///
/// TMDB anahtarı env.json içindeki TMDB_TOKEN alanından gelir. İki tür de
/// çalışır: uzun "API Read Access Token" (eyJ... ile başlar, Bearer başlığıyla
/// gönderilir) ya da 32 karakterlik kısa "API Key" (api_key parametresiyle).
/// Anahtar yoksa servis hata verir ve ekran örnek veriye döner.
class TmdbService implements ContentService {
  TmdbService({http.Client? client, String? token})
      : _http = JsonFetcher(source: 'TMDB', client: client),
        _token = token ?? Env.tmdbToken;

  final JsonFetcher _http;
  final String _token;

  /// Kısa v3 anahtarı mı? (32 karakter, nokta içermez)
  bool get _isShortKey => _token.length <= 40 && !_token.contains('.');

  static const _imageBase = 'https://image.tmdb.org/t/p';

  /// TMDB kullanım koşulları gereği film sonucu gösteren ekranlarda
  /// kullanılabilecek kaynak notu (Hafta 7 · Film hedefi).
  static const attribution =
      "Film verileri TMDB kaynaklıdır. Bu ürün TMDB API'sini kullanır ancak "
      'TMDB tarafından onaylanmamıştır.';

  /// TMDB film tür kimliklerinin Türkçe adları (kartlarda ve tür kanıtında
  /// kullanılır). Savaş (10752), Bilim kurgu (878) ve Macera (12) TMDB v3
  /// `/3/genre/movie/list` sabit kimlikleridir.
  static const Map<int, String> genreNames = {
    28: 'Aksiyon', 12: 'Macera', 16: 'Animasyon', 35: 'Komedi', 80: 'Suç',
    99: 'Belgesel', 18: 'Dram', 10751: 'Aile', 14: 'Fantastik', 36: 'Tarih',
    27: 'Korku', 10402: 'Müzik', 9648: 'Gizem', 10749: 'Romantik',
    878: 'Bilim kurgu', 10770: 'TV filmi', 53: 'Gerilim', 10752: 'Savaş',
    37: 'Western',
  };

  /// Yalnızca film kimliklerinden (`tmdb_<id>`) sayısal TMDB kimliğini çıkarır.
  /// Dizi kimlikleri (`tmdb_tv_<id>`) ya da diğer sağlayıcı kimlikleri için
  /// `null` döner; böylece film ve dizi sağlayıcı kimlikleri çakışmaz ve
  /// mevcut `tmdb_<id>` kayıtları korunur.
  static String? movieIdFrom(String id) {
    if (!id.startsWith('tmdb_') || id.startsWith('tmdb_tv_')) return null;
    final raw = id.substring(5).trim();
    return raw.isEmpty ? null : raw;
  }

  /// TMDB `vote_average` puanı 0–10 ölçeğindedir. Puan yoksa, NaN ya da
  /// sıfır ve altındaysa 0 döner ([ContentItem.hasRating] false olur);
  /// üst sınır 10'a sabitlenir.
  static double ratingOutOf10(num? voteAverage) {
    final value = (voteAverage ?? 0).toDouble();
    if (value.isNaN || value <= 0) return 0;
    return value.clamp(0, 10).toDouble();
  }

  /// Kartta görünen ilk iki TMDB türünün ardına, filmin kendi `genre_ids`
  /// (ya da detaydaki `genres`) verisinde bulunan diğer ortak tür etiketlerini
  /// ekler. Böylece 3. veya 4. sıradaki bir ortak tür (ör. Savaş, Bilim kurgu,
  /// Macera) öneri motorunda kaybolmaz.
  static List<String> mapGenres(
    Iterable<int> genreIds, {
    Iterable<String> fallbackNames = const [],
  }) {
    final all = <String>[];
    for (final id in genreIds) {
      final name = genreNames[id];
      if (name != null && !all.contains(name)) all.add(name);
    }
    for (final raw in fallbackNames) {
      final trimmed = raw.trim();
      if (trimmed.isNotEmpty && !all.contains(trimmed)) all.add(trimmed);
    }
    if (all.isEmpty) return const [];

    final result = all.take(2).toList();
    for (final label in all.skip(2)) {
      final isCommon = GenreMap.match(label) != null || label == 'Savaş';
      if (isCommon && !result.contains(label)) result.add(label);
    }
    return result;
  }

  /// Filmin kendi TMDB `genre_ids` listesinden doğrulanabilen ortak tür
  /// etiketlerini döndürür. Sorgu parametresine değil yalnızca filmin kendi
  /// verisine bakılır.
  static List<String> themeLabels(Iterable<int> genreIds) {
    final labels = <String>[];
    for (final id in genreIds) {
      final name = genreNames[id];
      if (name == null) continue;
      final canonical = GenreMap.match(name)?.label ??
          (name == 'Savaş' ? 'Savaş' : null);
      if (canonical != null && !labels.contains(canonical)) {
        labels.add(canonical);
      }
    }
    return labels;
  }

  @override
  Future<List<ContentItem>> getPopular({int page = 1}) =>
      _fetch('/3/movie/popular', {}, page: page);

  @override
  Future<List<ContentItem>> search(String query, {int page = 1}) {
    final q = query.trim();
    if (q.isEmpty) return Future.value(const []);
    return _fetch('/3/search/movie', {'query': q}, page: page);
  }

  /// Türe göre filmler (Hafta 7 · Kitap → Film ve Oyun → Film keşfi için).
  ///
  /// `/3/discover/movie` isteğini `with_genres=${genre.tmdbId}` ile atar.
  /// Yalnızca kendi `genre_ids` listesinde [Genre.tmdbId] bulunan filmler
  /// döndürülür; TMDB genel liste döndürse bile kanıtı olmayan filme sorgulanan
  /// tür etiketi eklenmez ve o film listeden çıkarılır.
  @override
  Future<List<ContentItem>> getByGenre(Genre genre, {int page = 1}) => _fetch(
        '/3/discover/movie',
        {'with_genres': '${genre.tmdbId}', 'sort_by': 'popularity.desc'},
        page: page,
        requiredGenreId: genre.tmdbId,
      );

  /// Detay ekranı açılınca /3/movie/{id}?append_to_response=credits&language=tr-TR
  /// isteğiyle yönetmen (creator), süre (length, dakika), türler ve tam
  /// açıklamayı getirir. TMDB film kimliği taşımayan öğeler (örnek veri ya da
  /// `tmdb_tv_` dizileri) istek atılmadan aynen döner.
  @override
  Future<ContentItem> getDetails(ContentItem item) async {
    final movieId = movieIdFrom(item.id);
    if (movieId == null) return item;
    if (_token.isEmpty) {
      throw const ContentServiceException('TMDB anahtarı yok (env.json).');
    }
    final uri = Uri.https('api.themoviedb.org', '/3/movie/$movieId', {
      'language': 'tr-TR',
      'append_to_response': 'credits',
      if (_isShortKey) 'api_key': _token,
    });
    final body = await _http.get(uri, headers: {
      if (!_isShortKey) 'Authorization': 'Bearer $_token',
      'Accept': 'application/json',
    });
    if (body is! Map) {
      throw const ContentServiceException('TMDB beklenmeyen yanıt verdi.');
    }

    final runtime = (body['runtime'] as num?)?.toInt() ?? 0;
    final overview = (body['overview'] as String?)?.trim() ?? '';
    final rating = ratingOutOf10(body['vote_average'] as num?);

    final genreIds = <int>[];
    final fallbackNames = <String>[];
    for (final g in (body['genres'] as List?) ?? const []) {
      if (g is Map) {
        final id = (g['id'] as num?)?.toInt();
        if (id != null && genreNames.containsKey(id)) {
          genreIds.add(id);
        } else {
          final name = (g['name'] as String?)?.trim();
          if (name != null && name.isNotEmpty) fallbackNames.add(name);
        }
      }
    }
    final genres = mapGenres(genreIds, fallbackNames: fallbackNames);

    final directors = <String>[];
    final credits = body['credits'];
    final crew = credits is Map ? credits['crew'] : null;
    for (final c in (crew as List?) ?? const []) {
      if (c is Map && c['job'] == 'Director') {
        final name = (c['name'] as String?)?.trim();
        if (name != null && name.isNotEmpty && !directors.contains(name)) {
          directors.add(name);
        }
      }
    }

    return item.copyWith(
      description: overview.isEmpty ? null : overview,
      creator: directors.isEmpty ? null : directors.take(2).join(', '),
      length: runtime > 0 ? runtime : null,
      genres: genres.isEmpty ? null : genres,
      rating: rating > 0 ? rating : null,
    );
  }

  Future<List<ContentItem>> _fetch(
    String path,
    Map<String, String> params, {
    int page = 1,
    int? requiredGenreId,
  }) async {
    if (page < 1) return const [];
    if (_token.isEmpty) {
      throw const ContentServiceException('TMDB anahtarı yok (env.json).');
    }
    final uri = Uri.https('api.themoviedb.org', path, {
      ...params,
      'language': 'tr-TR',
      'include_adult': 'false',
      'page': '$page',
      if (_isShortKey) 'api_key': _token,
    });
    final dynamic body;
    try {
      body = await _http.get(uri, headers: {
        if (!_isShortKey) 'Authorization': 'Bearer $_token',
        'Accept': 'application/json',
      });
    } on ContentServiceException catch (e) {
      if (page > 1 && (e.statusCode == 400 || e.statusCode == 404)) {
        return const [];
      }
      rethrow;
    }
    final results = (body is Map ? body['results'] : null) as List<dynamic>?;
    if (results == null) return const [];
    return results
        .map((raw) => _toContentItem(raw, requiredGenreId: requiredGenreId))
        .whereType<ContentItem>()
        .toList();
  }

  static ContentItem? _toContentItem(
    dynamic raw, {
    int? requiredGenreId,
  }) {
    if (raw is! Map) return null;
    final title = (raw['title'] as String?)?.trim();
    final id = raw['id'];
    if (title == null || title.isEmpty || id == null) return null;

    final genreIds =
        (raw['genre_ids'] as List?)?.whereType<int>().toList() ?? const <int>[];
    if (requiredGenreId != null && !genreIds.contains(requiredGenreId)) {
      return null;
    }

    final genres = mapGenres(genreIds);
    final overview = (raw['overview'] as String?)?.trim() ?? '';
    final original = (raw['original_title'] as String?)?.trim() ?? '';
    final poster = (raw['poster_path'] as String?)?.trim();
    final backdrop = (raw['backdrop_path'] as String?)?.trim();

    return ContentItem(
      id: 'tmdb_$id',
      type: ContentType.film,
      title: title,
      year: parseYear(raw['release_date'] as String?),
      rating: ratingOutOf10(raw['vote_average'] as num?),
      genres: genres.isEmpty ? const ['Film'] : genres,
      description:
          overview.isEmpty ? 'Türkçe açıklama bulunmuyor.' : overview,
      meta: original.isNotEmpty && original != title ? original : '',
      imageUrl: poster == null || poster.isEmpty
          ? null
          : '$_imageBase/w500$poster',
      backdropUrl: backdrop == null || backdrop.isEmpty
          ? null
          : '$_imageBase/w780$backdrop',
      artColors: fallbackColors('tmdb_$id'),
    );
  }
}
