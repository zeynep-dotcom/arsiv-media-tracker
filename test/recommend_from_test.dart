import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arsiv_app/core/config/genre_map.dart';
import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/models/discovery_request.dart';
import 'package:arsiv_app/models/discovery_result.dart';
import 'package:arsiv_app/models/discovery_samples.dart';
import 'package:arsiv_app/services/app_services.dart';
import 'package:arsiv_app/services/content_service.dart';
import 'package:arsiv_app/services/recommendation_service.dart';

ContentItem item(
  String id,
  ContentType type,
  List<String> genres, {
  double rating = 7,
  String? title,
}) => ContentItem(
  id: id,
  type: type,
  title: title ?? id,
  year: 2020,
  rating: rating,
  genres: genres,
  description: '',
  meta: '',
  artColors: const [Colors.black, Colors.black],
);

/// Tür etiketine göre sabit cevap veren sahte servis.
class GenreService implements ContentService {
  GenreService(this.byGenre, {this.failing = const {}});

  final Map<String, List<ContentItem>> byGenre;

  /// Bu türlerin isteği hata verir.
  final Set<String> failing;
  final requested = <String>[];

  @override
  Future<List<ContentItem>> getByGenre(Genre genre, {int page = 1}) async {
    requested.add(genre.label);
    if (failing.contains(genre.label)) {
      throw const ContentServiceException('servis hatası');
    }
    return byGenre[genre.label] ?? const [];
  }

  @override
  Future<List<ContentItem>> getPopular({int page = 1}) async => const [];

  @override
  Future<List<ContentItem>> search(String query, {int page = 1}) async =>
      const [];

  @override
  Future<ContentItem> getDetails(ContentItem item) async => item;
}

const film = ContentType.film;
const book = ContentType.book;
const game = ContentType.game;

void main() {
  late ContentService films, books, games;
  late GenreService filmService, bookService, gameService;

  void useServices({
    Map<String, List<ContentItem>> films = const {},
    Map<String, List<ContentItem>> books = const {},
    Map<String, List<ContentItem>> games = const {},
    Set<String> failing = const {},
  }) {
    AppServices.films = filmService = GenreService(films, failing: failing);
    AppServices.books = bookService = GenreService(books, failing: failing);
    AppServices.games = gameService = GenreService(games, failing: failing);
  }

  GenreService serviceFor(ContentType type) => switch (type) {
    ContentType.film => filmService,
    ContentType.book => bookService,
    _ => gameService,
  };

  Future<DiscoveryResult> run(
    ContentItem source,
    ContentType target, {
    Set<String> library = const {},
    Set<String> hidden = const {},
  }) => RecommendationService.recommendFrom(
    DiscoveryRequest(sourceItem: source, targetType: target),
    libraryIds: library,
    hiddenIds: hidden,
  );

  setUp(() {
    films = AppServices.films;
    books = AppServices.books;
    games = AppServices.games;
  });

  tearDown(() {
    AppServices.films = films;
    AppServices.books = books;
    AppServices.games = games;
  });

  group('DiscoveryRequest', () {
    test('kaynakla aynı alan ya da dizi hedef olamaz', () {
      final source = item('f1', film, ['Macera']);
      expect(
        () => DiscoveryRequest(sourceItem: source, targetType: film),
        throwsArgumentError,
      );
      expect(DiscoveryRequest.targetsFor(film), [book, game]);
      expect(DiscoveryRequest.targetsFor(book), [film, game]);
      expect(DiscoveryRequest.targetsFor(game), [film, book]);
    });

    test('aynı kaynak ve hedef aynı istektir', () {
      final source = item('f1', film, ['Macera']);
      final a = DiscoveryRequest(sourceItem: source, targetType: book);
      final b = DiscoveryRequest(
        sourceItem: source.copyWith(title: 'başka ad'),
        targetType: book,
      );
      final c = DiscoveryRequest(sourceItem: source, targetType: game);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a == c, isFalse);
    });
  });

  group('recommendFrom · altı yön', () {
    const pairs = [
      (film, book),
      (film, game),
      (book, film),
      (book, game),
      (game, film),
      (game, book),
    ];
    for (final (source, target) in pairs) {
      test('${source.label} → ${target.label}', () async {
        useServices(
          films: {
            'Bilim kurgu': [
              item('tmdb_1', film, ['Bilim kurgu']),
            ],
          },
          books: {
            'Bilim kurgu': [
              item('gb_1', book, ['Science Fiction']),
            ],
          },
          games: {
            'Bilim kurgu': [
              item('rawg_1', game, ['Bilim kurgu']),
            ],
          },
        );
        final src = item('kaynak', source, ['Bilim kurgu']);

        final result = await run(src, target);

        expect(result.status, DiscoveryStatus.success);
        expect(result.matches, hasLength(1));
        expect(result.matches.single.item.type, target);
        expect(result.matches.single.matchedGenres, ['Bilim kurgu']);
        // Yalnızca hedef alanın servisine gidilir.
        for (final type in [film, book, game]) {
          expect(
            serviceFor(type).requested,
            type == target ? ['Bilim kurgu'] : isEmpty,
          );
        }
      });
    }
  });

  group('recommendFrom · gerekçe seçilen kaynağa dayanır', () {
    test('kaynak değişince eşleşme ve gerekçe değişir', () async {
      useServices(
        books: {
          'Bilim kurgu': [
            item('gb_uzay', book, ['Bilim kurgu']),
          ],
          'Macera': [
            item('gb_ada', book, ['Macera']),
          ],
        },
      );

      final sci = await run(item('f_sci', film, ['Bilim kurgu']), book);
      final adv = await run(item('f_adv', film, ['Macera']), book);

      expect(sci.matches.map((m) => m.item.id), ['gb_uzay']);
      expect(adv.matches.map((m) => m.item.id), ['gb_ada']);
      expect(
        sci.explanationFor(sci.matches.single),
        'Seçtiğin “f_sci” filmiyle ortak Bilim kurgu temasında.',
      );
      expect(adv.explanationFor(adv.matches.single), contains('Macera'));
    });

    test('kaynağın İngilizce türü de ortak türe çevrilir', () async {
      useServices(
        films: {
          'Bilim kurgu': [
            item('tmdb_1', film, ['Bilim kurgu']),
          ],
        },
      );
      final result = await run(
        item('gb_kaynak', book, ['Science Fiction']),
        film,
      );
      expect(result.sourceGenres, ['Bilim kurgu']);
      expect(result.matches.single.matchedGenres, ['Bilim kurgu']);
    });

    test(
      'kendi verisinde ortak tür olmayan aday elenir, tür eklenmez',
      () async {
        // Servis "Macera" sorgusuna genel bir liste döndürmüş olsun.
        useServices(
          books: {
            'Macera': [
              item('gb_genel', book, ['Fiction']),
              item('gb_ada', book, ['Macera']),
            ],
          },
        );

        final result = await run(item('f_adv', film, ['Macera']), book);

        expect(result.matches.map((m) => m.item.id), ['gb_ada']);
        expect(result.matches.single.item.genres, ['Macera']);
      },
    );

    test('hiçbir aday kanıtlanamazsa uygun eşleşme yok döner', () async {
      useServices(
        books: {
          'Macera': [
            item('gb_genel', book, ['Fiction']),
          ],
        },
      );
      final result = await run(item('f_adv', film, ['Macera']), book);
      expect(result.status, DiscoveryStatus.noMatch);
      expect(result.matches, isEmpty);
    });
  });

  group('recommendFrom · eleme', () {
    test(
      'kütüphanedeki, gizlenen, kaynak, tekrar ve başka alan elenir',
      () async {
        useServices(
          games: {
            'Bilim kurgu': [
              item('rawg_kutuphane', game, ['Bilim kurgu']),
              item('rawg_gizli', game, ['Bilim kurgu']),
              item('rawg_iki', game, ['Bilim kurgu', 'Macera']),
              item('yanlis_alan', film, ['Bilim kurgu']),
              item('rawg_tek', game, ['Bilim kurgu']),
            ],
            'Macera': [
              item('rawg_iki', game, ['Bilim kurgu', 'Macera']),
            ],
          },
        );
        final source = item('f1', film, ['Bilim kurgu', 'Macera']);

        final result = await run(
          source,
          game,
          library: {'rawg_kutuphane'},
          hidden: {'rawg_gizli'},
        );

        expect(result.matches.map((m) => m.item.id), ['rawg_iki', 'rawg_tek']);
        expect(result.matches.first.matchedGenres, ['Bilim kurgu', 'Macera']);
      },
    );

    test('en fazla 6 öneri döner', () async {
      useServices(
        books: {
          'Gizem': [
            for (var i = 0; i < 10; i++)
              item('gb_$i', book, ['Gizem'], rating: i.toDouble()),
          ],
        },
      );
      final result = await run(item('f1', film, ['Gizem']), book);
      expect(result.matches, hasLength(RecommendationService.discoveryLimit));
      expect(result.matches.first.item.id, 'gb_9');
    });

    test('aynı sayısal kimlikli film ve oyun karışmaz', () async {
      // tmdb_10 bir film, rawg_10 bir oyun; kütüphanede film var.
      useServices(
        games: {
          'Macera': [
            item('rawg_10', game, ['Macera']),
          ],
        },
      );
      final result = await run(
        item('gb_1', book, ['Macera']),
        game,
        library: {'tmdb_10'},
      );
      expect(result.matches.single.item.id, 'rawg_10');
    });
  });

  group('recommendFrom · sıralama', () {
    test('%70 ortak tür oranı + %30 API puanı', () async {
      useServices(
        books: {
          'Bilim kurgu': [
            item('ikisi', book, ['Bilim kurgu', 'Macera'], rating: 6),
            item('tek_yuksek', book, ['Bilim kurgu'], rating: 10),
          ],
        },
      );
      final result = await run(
        item('f1', film, ['Bilim kurgu', 'Macera']),
        book,
      );

      expect(result.matches.map((m) => m.item.id), ['ikisi', 'tek_yuksek']);
      expect(result.matches[0].score, closeTo(0.7 + 0.18, 1e-9));
      expect(result.matches[1].score, closeTo(0.35 + 0.3, 1e-9));
    });

    test('puanı olmayan aday elenmez, puanlıların arkasında kalır', () async {
      useServices(
        books: {
          'Gizem': [
            item('puansiz', book, ['Gizem'], rating: 0),
            item('puanli', book, ['Gizem'], rating: 5),
          ],
        },
      );
      final result = await run(item('f1', film, ['Gizem']), book);
      expect(result.matches.map((m) => m.item.id), ['puanli', 'puansiz']);
      expect(result.matches.last.score, closeTo(0.7, 1e-9));
    });

    test('eşitlikte sıra girdi sırasından bağımsızdır', () async {
      final pool = [
        item('3', book, ['Gizem'], title: 'Çember'),
        item('1', book, ['Gizem'], title: 'Ada'),
        item('2', book, ['Gizem'], title: 'cadı'),
      ];
      useServices(books: {'Gizem': pool});
      final first = await run(item('f1', film, ['Gizem']), book);
      useServices(books: {'Gizem': pool.reversed.toList()});
      final second = await run(item('f1', film, ['Gizem']), book);

      final order = first.matches.map((m) => m.item.title).toList();
      expect(order, ['Ada', 'cadı', 'Çember']);
      expect(second.matches.map((m) => m.item.title), order);
    });
  });

  group('recommendFrom · boş ve hata durumları', () {
    test('kaynak türü eşlenemezse istek atılmaz', () async {
      useServices();
      final result = await run(item('f1', film, ['Belgesel']), book);
      expect(result.status, DiscoveryStatus.genreNotFound);
      expect(bookService.requested, isEmpty);
    });

    test('bütün istekler hata verirse servis hatası döner', () async {
      useServices(failing: {'Gizem', 'Korku'});
      final result = await run(item('f1', film, ['Gizem', 'Korku']), book);
      expect(result.status, DiscoveryStatus.serviceError);
      expect(result.errorMessage, contains('servis hatası'));
    });

    test(
      'bir tür hata verirse diğerlerinin sonuçlarıyla devam edilir',
      () async {
        useServices(
          books: {
            'Gizem': [
              item('gb_gizem', book, ['Gizem']),
            ],
          },
          failing: {'Korku'},
        );
        final result = await run(item('f1', film, ['Korku', 'Gizem']), book);
        expect(result.status, DiscoveryStatus.success);
        expect(result.matches.single.matchedGenres, ['Gizem']);
      },
    );
  });

  group('DiscoveryResult metinleri ve örnekler', () {
    test('başlık ve gerekçe kaynağın adını ve alanını taşır', () {
      final result = DiscoverySamples.success();
      expect(result.headline, 'Cephe Yolculuğu filminden kitap önerileri');
      expect(result.route, 'Film → Kitap');
      expect(
        result.explanationFor(result.matches[0]),
        'Seçtiğin “Cephe Yolculuğu” filmiyle ortak Savaş ve Dram temalarında.',
      );
      expect(
        result.explanationFor(result.matches[1]),
        'Seçtiğin “Cephe Yolculuğu” filmiyle ortak Savaş temasında.',
      );
    });

    test('örnek cevaplar dört durumu kapsar ve puanları formüle uyar', () {
      expect(DiscoverySamples.success().status, DiscoveryStatus.success);
      expect(DiscoverySamples.noMatch().status, DiscoveryStatus.noMatch);
      expect(
        DiscoverySamples.genreNotFound().status,
        DiscoveryStatus.genreNotFound,
      );
      expect(
        DiscoverySamples.serviceError().status,
        DiscoveryStatus.serviceError,
      );
      for (final m in DiscoverySamples.success().matches) {
        final expected =
            0.7 * m.matchedGenres.length / 2 + 0.3 * m.item.rating / 10;
        expect(m.score, closeTo(expected, 1e-9));
      }
    });
  });
}
