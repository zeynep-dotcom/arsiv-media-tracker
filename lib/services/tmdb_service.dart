import 'package:http/http.dart' as http;

import 'package:arsiv_app/core/config/env.dart';
import 'package:arsiv_app/core/config/genre_map.dart';
import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/services/content_service.dart';
import 'package:arsiv_app/services/google_books_service.dart';
import 'package:arsiv_app/services/http_json.dart';

/// Türkiye'de bir filmin izlenebileceği platform (JustWatch kaynaklı).
class WatchProvider {
  const WatchProvider({required this.id, required this.name, this.logoUrl});

  final int id;
  final String name;
  final String? logoUrl;
}

/// TMDB film ve dizi servisi (Ali Kağan).
///
/// TMDB anahtarı env.json içindeki TMDB_TOKEN alanından gelir. İki tür de
/// çalışır: uzun "API Read Access Token" (eyJ... ile başlar, Bearer başlığıyla
/// gönderilir) ya da 32 karakterlik kısa "API Key" (api_key parametresiyle).
/// Anahtar yoksa servis hata verir ve ekran örnek veriye döner.
class TmdbService implements ContentService {
  TmdbService({
    http.Client? client,
    String? token,
    this.type = ContentType.film,
  })  : _http = JsonFetcher(source: 'TMDB', client: client),
        _token = token ?? Env.tmdbToken;

  /// Dizi ([ContentType.tv]) uç noktalarını kullanan TMDB servisi.
  TmdbService.tv({http.Client? client, String? token})
      : this(client: client, token: token, type: ContentType.tv);

  final JsonFetcher _http;
  final String _token;
  final ContentType type;
  final Map<String, Future<dynamic>> _tvDetailFutures = {};

  bool get _isTv => type == ContentType.tv;

  /// Kısa v3 anahtarı mı? (32 karakter, nokta içermez)
  bool get _isShortKey => _token.length <= 40 && !_token.contains('.');

  static const _imageBase = 'https://image.tmdb.org/t/p';

  /// TMDB film ve dizi tür kimliklerinin Türkçe adları (kartlarda gösterilir).
  static const Map<int, String> genreNames = {
    28: 'Aksiyon', 12: 'Macera', 16: 'Animasyon', 35: 'Komedi', 80: 'Suç',
    99: 'Belgesel', 18: 'Dram', 10751: 'Aile', 14: 'Fantastik', 36: 'Tarih',
    27: 'Korku', 10402: 'Müzik', 9648: 'Gizem', 10749: 'Romantik',
    878: 'Bilim kurgu', 10770: 'TV filmi', 53: 'Gerilim', 10752: 'Savaş',
    37: 'Western', 10759: 'Aksiyon & Macera', 10762: 'Çocuk', 10763: 'Haber',
    10764: 'Reality', 10765: 'Bilim kurgu', 10766: 'Pembe Dizi',
    10767: 'Talk Show', 10768: 'Savaş & Politik',
  };

  @override
  Future<List<ContentItem>> getPopular({int page = 1}) =>
      _isTv ? getPopularTv(page: page) : _fetch('/3/movie/popular', {}, page: page);

  @override
  Future<List<ContentItem>> search(String query, {int page = 1}) {
    if (_isTv) return searchTv(query, page: page);
    final q = query.trim();
    if (q.isEmpty) return Future.value(const []);
    return _fetch('/3/search/movie', {'query': q}, page: page);
  }

  @override
  Future<List<ContentItem>> getByGenre(Genre genre, {int page = 1}) =>
      _isTv
          ? getTvByGenre(genre, page: page)
          : _fetch(
              '/3/discover/movie',
              {'with_genres': '${genre.tmdbId}', 'sort_by': 'popularity.desc'},
              page: page,
            );

  /// Popüler dizileri `/3/tv/popular?language=tr-TR` uç noktasından getirir.
  Future<List<ContentItem>> getPopularTv({int page = 1}) =>
      _fetch('/3/tv/popular', {}, page: page, tv: true);

  /// `/3/search/tv?language=tr-TR` uç noktasıyla dizi araması yapar.
  Future<List<ContentItem>> searchTv(String query, {int page = 1}) {
    final q = query.trim();
    if (q.isEmpty) return Future.value(const []);
    return _fetch('/3/search/tv', {'query': q}, page: page, tv: true);
  }

  /// `/3/discover/tv` uç noktasıyla türe göre popüler dizileri getirir.
  Future<List<ContentItem>> getTvByGenre(Genre genre, {int page = 1}) {
    final tvGenreId = switch (genre.tmdbId) {
      28 || 12 => '10759',
      878 || 14 => '10765',
      _ => '${genre.tmdbId}',
    };
    return _fetch(
      '/3/discover/tv',
      {'with_genres': tvGenreId, 'sort_by': 'popularity.desc'},
      page: page,
      tv: true,
    );
  }

  static bool _isTvItem(ContentItem item) =>
      item.type == ContentType.tv || item.id.startsWith('tmdb_tv_');

  static String? _extractTmdbId(ContentItem item) {
    if (item.id.startsWith('tmdb_tv_')) return item.id.substring(8);
    if (item.id.startsWith('tmdb_')) return item.id.substring(5);
    return null;
  }

  /// Detay ekranı açılınca film için `/3/movie/{id}?append_to_response=credits&language=tr-TR`,
  /// dizi için `/3/tv/{id}?language=tr-TR` isteğiyle detayları getirir.
  /// TMDB'den gelmeyen öğeler (örnek veri) aynen döner.
  @override
  Future<ContentItem> getDetails(ContentItem item) async {
    if (_isTvItem(item)) return getTvDetails(item);
    final movieId = _extractTmdbId(item);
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
    final rating = (body['vote_average'] as num?)?.toDouble();

    final genres = <String>[];
    for (final g in (body['genres'] as List?) ?? const []) {
      if (g is Map) {
        final id = (g['id'] as num?)?.toInt();
        final name = (id != null ? genreNames[id] : null) ??
            (g['name'] as String?)?.trim();
        if (name != null && name.isNotEmpty) genres.add(name);
      }
    }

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
      genres: genres.isEmpty ? null : genres.take(2).toList(),
      rating: rating != null && rating > 0 ? rating : null,
    );
  }

  /// `/3/tv/{id}?language=tr-TR` uç noktasından dizinin sezon sayısını,
  /// toplam bölüm sayısını (`length`), Türkçe özetini, türlerini ve
  /// yaratıcısını (`creator`) getirir.
  Future<ContentItem> getTvDetails(ContentItem item) async {
    final tvId = _extractTmdbId(item);
    if (tvId == null) return item;
    if (_token.isEmpty) {
      throw const ContentServiceException('TMDB anahtarı yok (env.json).');
    }
    final uri = Uri.https('api.themoviedb.org', '/3/tv/$tvId', {
      'language': 'tr-TR',
      if (_isShortKey) 'api_key': _token,
    });
    final future = _tvDetailFutures.putIfAbsent(
      tvId,
      () => _http.get(uri, headers: {
        if (!_isShortKey) 'Authorization': 'Bearer $_token',
        'Accept': 'application/json',
      }).catchError((Object e) {
        _tvDetailFutures.remove(tvId);
        throw e;
      }),
    );
    final body = await future;
    if (body is! Map) {
      throw const ContentServiceException('TMDB beklenmeyen yanıt verdi.');
    }

    final seasons = (body['number_of_seasons'] as num?)?.toInt() ?? 0;
    final episodes = (body['number_of_episodes'] as num?)?.toInt() ?? 0;
    final overview = (body['overview'] as String?)?.trim() ?? '';
    final rating = (body['vote_average'] as num?)?.toDouble();

    final genres = <String>[];
    for (final g in (body['genres'] as List?) ?? const []) {
      if (g is Map) {
        final id = (g['id'] as num?)?.toInt();
        final name = (id != null ? genreNames[id] : null) ??
            (g['name'] as String?)?.trim();
        if (name != null && name.isNotEmpty && !genres.contains(name)) {
          genres.add(name);
        }
      }
    }

    final creators = <String>[];
    for (final c in (body['created_by'] as List?) ?? const []) {
      if (c is Map) {
        final name = (c['name'] as String?)?.trim();
        if (name != null && name.isNotEmpty && !creators.contains(name)) {
          creators.add(name);
        }
      }
    }

    return item.copyWith(
      description: overview.isEmpty ? null : overview,
      creator: creators.isEmpty ? null : creators.take(2).join(', '),
      length: episodes > 0 ? episodes : null,
      meta: seasons > 0 ? '$seasons sezon' : null,
      genres: genres.isEmpty ? null : genres.take(2).toList(),
      rating: rating != null && rating > 0 ? rating : null,
    );
  }

  /// Film için `/3/movie/{id}/watch/providers`, dizi için
  /// `/3/tv/{id}/watch/providers` uç noktasından Türkiye (TR) izleme
  /// platformlarını (abonelik, ücretsiz, kiralama, satın alma) getirir.
  /// TMDB'den gelmeyen öğelerde ya da sonuç yoksa boş liste döner.
  Future<List<WatchProvider>> getWatchProviders(ContentItem item) async {
    final tmdbId = _extractTmdbId(item);
    if (tmdbId == null) return const [];
    if (_token.isEmpty) return const [];
    final kind = _isTvItem(item) ? 'tv' : 'movie';
    final uri = Uri.https(
      'api.themoviedb.org',
      '/3/$kind/$tmdbId/watch/providers',
      {if (_isShortKey) 'api_key': _token},
    );
    final body = await _http.get(uri, headers: {
      if (!_isShortKey) 'Authorization': 'Bearer $_token',
      'Accept': 'application/json',
    });
    final results = body is Map ? body['results'] : null;
    final tr = results is Map ? results['TR'] : null;
    if (tr is! Map) return const [];

    final seen = <int>{};
    final providers = <WatchProvider>[];
    for (final bucket in const ['flatrate', 'free', 'ads', 'rent', 'buy']) {
      for (final raw in (tr[bucket] as List?) ?? const []) {
        if (raw is! Map) continue;
        final id = (raw['provider_id'] as num?)?.toInt();
        final name = (raw['provider_name'] as String?)?.trim();
        final logo = (raw['logo_path'] as String?)?.trim();
        if (id == null || name == null || name.isEmpty) continue;
        if (seen.add(id)) {
          providers.add(WatchProvider(
            id: id,
            name: name,
            logoUrl: logo == null || logo.isEmpty ? null : '$_imageBase/w92$logo',
          ));
        }
      }
    }
    return providers;
  }

  /// `/3/movie/{id}/videos` (veya dizi için `/3/tv/{id}/videos`) uç noktasından
  /// YouTube fragman bağlantısını bulur. Önce Türkçe (`tr-TR`) sonuçlara bakar,
  /// bulamazsa tüm dillere (`include_video_language=tr,en,null`) bakar.
  /// Fragman yoksa null döner.
  Future<Uri?> getTrailerUrl(ContentItem item) async {
    final tmdbId = _extractTmdbId(item);
    if (tmdbId == null) return null;
    if (_token.isEmpty) return null;
    final kind = _isTvItem(item) ? 'tv' : 'movie';
    final uri = Uri.https(
      'api.themoviedb.org',
      '/3/$kind/$tmdbId/videos',
      {
        'language': 'tr-TR',
        'include_video_language': 'tr,en,null',
        if (_isShortKey) 'api_key': _token,
      },
    );
    final body = await _http.get(uri, headers: {
      if (!_isShortKey) 'Authorization': 'Bearer $_token',
      'Accept': 'application/json',
    });
    final results = body is Map ? body['results'] : null;
    if (results is! List || results.isEmpty) return null;

    final videos = <Map<dynamic, dynamic>>[];
    for (final v in results) {
      if (v is Map && v['site'] == 'YouTube') {
        final key = (v['key'] as String?)?.trim();
        if (key != null && key.isNotEmpty) videos.add(v);
      }
    }
    if (videos.isEmpty) return null;

    Map<dynamic, dynamic>? pick(bool Function(Map<dynamic, dynamic>) test) {
      for (final v in videos) {
        if (test(v)) return v;
      }
      return null;
    }

    final chosen =
        pick((v) => v['type'] == 'Trailer' && v['official'] == true) ??
        pick((v) => v['type'] == 'Trailer') ??
        pick((v) => v['type'] == 'Teaser') ??
        videos.first;

    final key = (chosen['key'] as String).trim();
    return Uri.https('www.youtube.com', '/watch', {'v': key});
  }

  Future<List<ContentItem>> _fetch(
    String path,
    Map<String, String> params, {
    int page = 1,
    bool tv = false,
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
    final mapper = tv ? _toTvContentItem : _toContentItem;
    return results.map(mapper).whereType<ContentItem>().toList();
  }

  static ContentItem? _toContentItem(dynamic raw) {
    if (raw is! Map) return null;
    final title = (raw['title'] as String?)?.trim();
    final id = raw['id'];
    if (title == null || title.isEmpty || id == null) return null;

    final genreIds =
        (raw['genre_ids'] as List?)?.whereType<int>().toList() ?? const <int>[];
    final genres = genreIds
        .map((g) => genreNames[g])
        .whereType<String>()
        .take(2)
        .toList();
    final overview = (raw['overview'] as String?)?.trim() ?? '';
    final original = (raw['original_title'] as String?)?.trim() ?? '';
    final poster = raw['poster_path'] as String?;
    final backdrop = raw['backdrop_path'] as String?;

    return ContentItem(
      id: 'tmdb_$id',
      type: ContentType.film,
      title: title,
      year: parseYear(raw['release_date'] as String?),
      rating: (raw['vote_average'] as num?)?.toDouble() ?? 0,
      genres: genres.isEmpty ? const ['Film'] : genres,
      description:
          overview.isEmpty ? 'Türkçe açıklama bulunmuyor.' : overview,
      meta: original.isNotEmpty && original != title ? original : '',
      imageUrl: poster == null ? null : '$_imageBase/w500$poster',
      backdropUrl: backdrop == null ? null : '$_imageBase/w780$backdrop',
      artColors: fallbackColors('tmdb_$id'),
    );
  }

  static ContentItem? _toTvContentItem(dynamic raw) {
    if (raw is! Map) return null;
    final name =
        ((raw['name'] as String?) ?? (raw['title'] as String?))?.trim();
    final id = raw['id'];
    if (name == null || name.isEmpty || id == null) return null;

    final genreIds =
        (raw['genre_ids'] as List?)?.whereType<int>().toList() ?? const <int>[];
    final genres = genreIds
        .map((g) => genreNames[g])
        .whereType<String>()
        .take(2)
        .toList();
    final overview = (raw['overview'] as String?)?.trim() ?? '';
    final original =
        ((raw['original_name'] as String?) ?? (raw['original_title'] as String?))
            ?.trim() ??
        '';
    final poster = raw['poster_path'] as String?;
    final backdrop = raw['backdrop_path'] as String?;

    return ContentItem(
      id: 'tmdb_tv_$id',
      type: ContentType.tv,
      title: name,
      year: parseYear(
        (raw['first_air_date'] as String?) ?? (raw['release_date'] as String?),
      ),
      rating: (raw['vote_average'] as num?)?.toDouble() ?? 0,
      genres: genres.isEmpty ? const ['Dizi'] : genres,
      description:
          overview.isEmpty ? 'Türkçe açıklama bulunmuyor.' : overview,
      meta: original.isNotEmpty && original != name ? original : '',
      imageUrl: poster == null ? null : '$_imageBase/w500$poster',
      backdropUrl: backdrop == null ? null : '$_imageBase/w780$backdrop',
      artColors: fallbackColors('tmdb_tv_$id'),
    );
  }
}
