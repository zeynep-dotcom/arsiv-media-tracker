import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'package:arsiv_app/core/config/env.dart';
import 'package:arsiv_app/core/config/genre_map.dart';
import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/services/content_service.dart';
import 'package:arsiv_app/services/http_json.dart';

/// Google Books API servisi (Abdulkadir).
///
/// Anahtar isteğe bağlıdır: anahtarsız da çalışır ama günlük istek sınırı
/// düşüktür. Anahtar env.json içindeki GOOGLE_BOOKS_KEY alanından gelir.
class GoogleBooksService implements ContentService {
  GoogleBooksService({http.Client? client, String? apiKey})
    : _http = JsonFetcher(source: 'Google Books', client: client),
      _apiKey = apiKey ?? Env.googleBooksKey;

  final JsonFetcher _http;
  final String _apiKey;

  /// Google Books bir istekte en fazla 40 sonuç verir; biz 20'şer alıyoruz.
  static const pageSize = 20;

  /// Sayfalamada 2. ve sonraki sayfalar, 1. sayfada sonuç veren sorguyla
  /// istenir (popüler satır ve her tür için ayrı ayrı hatırlanır).
  String? _popularQuery;
  final Map<String, String> _genreQueries = {};

  /// Google Books'ta "popüler" uç noktası yok. Keşfet için sırayla bu
  /// sorguları deneriz; bazı bölgelerde konu sorgusu boş dönebiliyor.
  static const popularQueries = ['roman', 'novel', 'subject:fiction'];

  @override
  Future<List<ContentItem>> getPopular({int page = 1}) async {
    if (page <= 1) {
      final (query, items) = await _firstNonEmpty(popularQueries);
      _popularQuery = query;
      return items;
    }
    return _fetch({'q': _popularQuery ?? popularQueries.first}, page: page);
  }

  /// Sorguları sırayla dener; bir sorgu hata verirse ya da boş dönerse
  /// sıradakine geçer. Sonuç veren sorguyu da döndürür (sonraki sayfalar
  /// için). Hepsi hata verirse son hatayı iletir.
  Future<(String?, List<ContentItem>)> _firstNonEmpty(
    List<String> queries,
  ) async {
    ContentServiceException? lastError;
    for (final q in queries) {
      try {
        final items = await _fetch({'q': q});
        if (items.isNotEmpty) return (q, items);
      } on ContentServiceException catch (e) {
        lastError = e;
      }
    }
    if (lastError != null) throw lastError;
    return (null, const <ContentItem>[]);
  }

  @override
  Future<List<ContentItem>> search(String query, {int page = 1}) {
    final q = query.trim();
    if (q.isEmpty) return Future.value(const []);
    return _fetch({'q': 'intitle:$q'}, page: page);
  }

   /// Tür araması (Hafta 7 tür kanıtı kuralıyla).
  ///
  /// Önce konu filtresi denenir (`subject:"war stories"`); bu filtre canlı
  /// denemeyle doğrulandığı için (docs/hafta7/books_kesif_kaniti.md) buradan
  /// gelen her kitaba GenreMap etiketi ("Savaş") yazılır. Konu sorgusu boş
  /// dönerse eski yedek sorgular (düz kelime) denenir; bu kitaplara tür
  /// etiketi yazılmaz, yalnızca kendi kategorisi türü taşıyorsa etiketlenir.
  @override
  Future<List<ContentItem>> getByGenre(Genre genre, {int page = 1}) async {
    final subject = subjectQuery(genre);
    String? query;
    List<ContentItem> items;
    if (page <= 1) {
      (query, items) = await _firstNonEmpty([
        subject,
        genre.booksSubject,
        genre.label,
      ]);
      if (query != null) _genreQueries[genre.label] = query;
    } else {
      query = _genreQueries[genre.label] ?? subject;
      items = await _fetch({'q': query}, page: page);
    }
    if (query != subject) return items;
    return [
      for (final item in items)
        item.copyWith(
          genres: withLabels(
            item.genres.where((g) => g != 'Kitap').toList(),
            [genre.label],
          ),
        ),
    ];
  }

  /// Konu filtresi; birden çok kelimeli konular tırnakla aranır
  /// (`subject:science fiction` "science" konusu + "fiction" kelimesi olurdu).
  static String subjectQuery(Genre genre) {
    final s = genre.booksSubject;
    return s.contains(' ') ? 'subject:"$s"' : 'subject:$s';
  }

  /// Kitabın kendi kategorilerinden kanıtlanan GenreMap etiketleri:
  /// "Adventure stories" → Macera, "Fiction / War & Military" → Savaş.
  /// Yalnızca "Fiction" gibi genel kategoriler etiket üretmez.
  static List<String> categoryLabels(List<String> categories) {
    final text = ' ${categories.map(_words).join(' ')} ';
    return [
      for (final genre in GenreMap.all)
        if ([genre.booksSubject, ...genre.aliases]
            .any((term) => text.contains(' ${_words(term)} ')))
          genre.label,
    ];
  }

  static String _words(String s) => GenreMap.normalize(s)
      .replaceAll(RegExp(r'[^a-z0-9çğıöşü]+'), ' ')
      .trim();

  /// [genres]'in sonuna, olmayan [labels]'ı ekler; ikisi de boşsa "Kitap".
  static List<String> withLabels(List<String> genres, Iterable<String> labels) {
    final result = [...genres];
    for (final label in labels) {
      if (!result.contains(label)) result.add(label);
    }
    return result.isEmpty ? const ['Kitap'] : result;
  }

  static bool _isGenreLabel(String g) => GenreMap.all.any((x) => x.label == g);

  /// Detay ekranı için /books/v1/volumes/{id} isteğiyle tam açıklamayı,
  /// yazarları, sayfa sayısını ve daha büyük kapağı getirir.
  @override
  Future<ContentItem> getDetails(ContentItem item) async {
    if (!item.id.startsWith('gb_')) return item; // örnek veri ya da başka API
    final volumeId = item.id.substring(3);
    final body = await _http.get(_uri('/books/v1/volumes/$volumeId', {}));
    final info = body is Map ? body['volumeInfo'] : null;
    if (info is! Map) {
      throw const ContentServiceException('Google Books detay bulunamadı.');
    }

    final authors = _strings(info['authors']);
    final pageCount = (info['pageCount'] as num?)?.toInt();
    final rating5 = (info['averageRating'] as num?)?.toDouble();
    final description = info['description'] as String?;
       // Detaydaki kategoriler daha ayrıntılı; keşiften gelen tür etiketi
    // ("Savaş") Detay'a girince kaybolmasın.
    final categories = _strings(info['categories']);
    final detail = _detailGenres(categories);
    final labels = {
      ...item.genres.where(_isGenreLabel),
      ...categoryLabels(categories),
    };
    final genres =
       detail.isEmpty && labels.isEmpty ? <String>[] : withLabels(detail, labels);

    return item.copyWith(
      description: description == null || description.trim().isEmpty
          ? null
          : _cleanDescription(description),
      creator: authors.isEmpty ? null : authors.join(', '),
      length: pageCount != null && pageCount > 0 ? pageCount : null,
      rating: rating5 == null ? null : rating5 * 2,
      genres: genres.isEmpty ? null : genres,
      imageUrl: _coverUrl(info['imageLinks'], large: true),
    );
  }

  /// Barkoddan okunan değeri ISBN'e çevirir: boşluk ve tireleri atar.
  /// 10 haneli ISBN ya da 978/979 ile başlayan 13 haneli ISBN değilse
  /// (ör. market ürünü barkodu) null döner.
  static String? normalizeIsbn(String raw) {
    final code = raw.toUpperCase().replaceAll(RegExp(r'[^0-9X]'), '');
    final isIsbn10 = RegExp(r'^\d{9}[\dX]$').hasMatch(code);
    final isIsbn13 = RegExp(r'^97[89]\d{10}$').hasMatch(code);
    return isIsbn10 || isIsbn13 ? code : null;
  }

  /// Barkodla kitap bulma: `q=isbn:...` ile arar. Kitap bulunamazsa ya da
  /// değer ISBN değilse null döner; ağ hatasında hata fırlatır.
  Future<ContentItem?> findByIsbn(String raw) async {
    final isbn = normalizeIsbn(raw);
    if (isbn == null) return null;
    final items = await _fetch({'q': 'isbn:$isbn'});
    if (items.isEmpty) return null;
    final book = items.first;
    // Google Books'ta kapağı olmayan baskılarda Open Library'nin ISBN
    // kapağı denenir; o da yoksa PosterArt çizili afişi gösterir.
    return book.imageUrl != null
        ? book
        : book.copyWith(imageUrl: openLibraryCover(isbn));
  }

  /// Open Library kapak adresi. `default=false` sayesinde kapak yoksa
  /// boş resim yerine 404 döner ve uygulama çizili afişe geçer.
  static String openLibraryCover(String isbn) =>
      'https://covers.openlibrary.org/b/isbn/$isbn-L.jpg?default=false';

  Uri _uri(String path, Map<String, String> params) =>
      Uri.https('www.googleapis.com', path, {
        ...params,
        // Konum belirlenemeyen ağlarda (ör. mobil veri) boş sonuç gelmesin.
        'country': 'TR',
        if (_apiKey.isNotEmpty) 'key': _apiKey,
      });

  Future<List<ContentItem>> _fetch(
    Map<String, String> params, {
    int page = 1,
  }) async {
    final uri = _uri('/books/v1/volumes', {
      ...params,
      'printType': 'books',
      'maxResults': '$pageSize',
      'startIndex': '${(page < 1 ? 0 : page - 1) * pageSize}',
    });
    final body = await _http.get(uri);
    final items = (body is Map ? body['items'] : null) as List<dynamic>?;
    if (items == null || items.isEmpty) {
      final total = body is Map ? body['totalItems'] : null;
      debugPrint(
        '[Google Books] boş yanıt · q=${params['q']} · totalItems=$total',
      );
      return const [];
    }

    final seen = <String>{};
    final result = <ContentItem>[];
    for (final raw in items) {
      final item = _toContentItem(raw);
      // Aynı kitabın farklı baskıları tekrar gelmesin.
      if (item != null && seen.add(item.title.toLowerCase())) {
        result.add(item);
      }
    }
    return result;
  }

  /// volumeInfo alanlarını ortak modele çevirir. Başlığı olmayan kayıt atlanır.
  static ContentItem? _toContentItem(dynamic raw) {
    if (raw is! Map) return null;
    final info = raw['volumeInfo'];
    if (info is! Map) return null;

    final title = (info['title'] as String?)?.trim();
    if (title == null || title.isEmpty) return null;

    final id = raw['id'] as String? ?? title;
    final authors =
        (info['authors'] as List?)?.whereType<String>().toList() ??
        const <String>[];
    final pageCount = info['pageCount'] as int?;
    final rating5 = (info['averageRating'] as num?)?.toDouble();
    final categories =
        (info['categories'] as List?)?.whereType<String>().toList() ??
        const <String>[];

    final metaParts = [
      if (authors.isNotEmpty) authors.take(2).join(', '),
      if (pageCount != null && pageCount > 0) '$pageCount sayfa',
    ];

    return ContentItem(
      id: 'gb_$id',
      type: ContentType.book,
      title: title,
      year: parseYear(info['publishedDate'] as String?),
      rating: rating5 == null ? 0 : rating5 * 2, // 5'lik puanı 10'luğa çevir
       genres: withLabels(categories.take(2).toList(), categoryLabels(categories)),
      description: _cleanDescription(info['description'] as String?),
      meta: metaParts.isEmpty ? 'Yazar bilgisi yok' : metaParts.join(' · '),
      imageUrl: _coverUrl(info['imageLinks']),
      artColors: fallbackColors(id),
    );
  }

  static List<String> _strings(dynamic list) =>
      (list as List?)?.whereType<String>().toList() ?? const <String>[];

  /// Detaydaki kategoriler "Fiction / Science Fiction / General" biçiminde
  /// gelir; anlamlı son parçaları alır, tekrarları ve "General"ı atar.
  static List<String> _detailGenres(List<String> categories) {
    final result = <String>[];
    for (final c in categories) {
      final parts = c.split('/').map((p) => p.trim()).toList();
      final pick = parts.lastWhere(
        (p) => p.isNotEmpty && p.toLowerCase() != 'general',
        orElse: () => parts.first,
      );
      if (pick.isNotEmpty && !result.contains(pick)) result.add(pick);
    }
    return result.take(2).toList();
  }

  /// Kapak adresi. [large] ise Detay için büyük boyutu tercih eder.
  static String? _coverUrl(dynamic links, {bool large = false}) {
    if (links is! Map) return null;
    final url =
        (large
                ? (links['large'] ??
                      links['medium'] ??
                      links['small'] ??
                      links['thumbnail'] ??
                      links['smallThumbnail'])
                : (links['thumbnail'] ?? links['smallThumbnail']))
            as String?;
    if (url == null) return null;
    // Android http adreslerini engeller; kapakları https ile iste.
    return url.replaceFirst('http://', 'https://').replaceAll('&edge=curl', '');
  }

  static String _cleanDescription(String? text) {
    if (text == null || text.trim().isEmpty) return 'Açıklama bulunmuyor.';
    return text.replaceAll(RegExp(r'<[^>]*>'), '').trim();
  }
}

/// Görsel gelmezse kimliğe göre sabit bir renk çifti seçilir.
List<Color> fallbackColors(String id) {
  const palettes = [
    [Color(0xFF5FA8D3), Color(0xFF173B52)],
    [Color(0xFFF4B23E), Color(0xFF5A3A0A)],
    [Color(0xFF9BC53D), Color(0xFF2E4110)],
    [Color(0xFF7C8494), Color(0xFF22262E)],
    [Color(0xFFE5484D), Color(0xFF6E1219)],
    [Color(0xFFC04CFD), Color(0xFF3A1052)],
  ];
  return palettes[id.hashCode.abs() % palettes.length];
}
