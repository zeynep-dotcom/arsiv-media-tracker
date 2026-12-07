// Hafta 7 · Enes: "Bu içerikten keşfet" akışında Oyun hedefi (RAWG).
//
// Sabit cevaplarla çalışır; gerçek RAWG'a istek atmaz, anahtar istemez.
// Canlı sorgu kanıtı: docs/hafta7/rawg_kesif_kaniti.md
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:arsiv_app/core/config/genre_map.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/services/content_service.dart';
import 'package:arsiv_app/services/rawg_service.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

Map<String, String> _slug(String slug) => {'slug': slug, 'name': slug};

/// RAWG /api/games listesindeki bir oyunun kısaltılmış hâli (canlı yanıttaki
/// alan adlarıyla aynı).
Map<String, Object?> _game(
  int id,
  String name, {
  List<String> genres = const [],
  List<String> tags = const [],
  num? rating,
  String? image = 'https://media.rawg.io/x.jpg',
  String? released = '2012-06-26',
}) =>
    {
      'id': id,
      'name': name,
      'released': released,
      'rating': rating,
      'rating_top': 4,
      'background_image': image,
      'genres': [for (final g in genres) _slug(g)],
      'tags': [for (final t in tags) _slug(t)],
      'parent_platforms': [
        {
          'platform': {'name': 'PC'},
        },
      ],
    };

Genre _genre(String label) => GenreMap.match(label)!;

/// İstekleri kaydeden, verilen cevabı dönen sahte RAWG.
class _FakeRawg {
  _FakeRawg(this.respond);
  final http.Response Function(Uri uri) respond;
  final requests = <Uri>[];

  RawgService service() => RawgService(
        apiKey: 'test-key',
        client: MockClient((request) async {
          requests.add(request.url);
          return respond(request.url);
        }),
      );
}

void main() {
  group('GenreMap · RAWG sütunu (tür mü etiket mi?)', () {
    test('Savaş ve Bilim kurgu RAWG etiketi, Macera RAWG türüdür', () {
      expect(_genre('Savaş').rawgParam, 'tags');
      expect(_genre('Savaş').rawgValue, 'war');
      expect(_genre('Bilim kurgu').rawgParam, 'tags');
      expect(_genre('Bilim kurgu').rawgValue, 'sci-fi');
      expect(_genre('Macera').rawgParam, 'genres');
      expect(_genre('Macera').rawgValue, 'adventure');
    });

    test('Savaş Türkçe ve İngilizce adla bulunur', () {
      expect(GenreMap.match('SAVAŞ')?.label, 'Savaş');
      expect(GenreMap.match('savas')?.label, 'Savaş');
      expect(GenreMap.match('war')?.label, 'Savaş');
    });

    test('her türün RAWG sütunu dolu ve genres/tags dışında değer yok', () {
      for (final g in GenreMap.all) {
        expect(['genres', 'tags'], contains(g.rawgParam), reason: g.label);
        expect(g.rawgValue, isNotEmpty, reason: g.label);
      }
    });
  });

  group('getByGenre · doğru filtre', () {
    for (final (label, param, value) in [
      ('Savaş', 'tags', 'war'),
      ('Bilim kurgu', 'tags', 'sci-fi'),
      ('Macera', 'genres', 'adventure'),
    ]) {
      test('$label → $param=$value ile sorgulanır', () async {
        final rawg = _FakeRawg((_) => _json({'results': []}));
        await rawg.service().getByGenre(_genre(label));

        final q = rawg.requests.single.queryParameters;
        expect(rawg.requests.single.path, '/api/games');
        expect(q[param], value);
        // Diğer parametreyle (tür yerine etiket ya da tersi) aranmaz.
        expect(q.containsKey(param == 'tags' ? 'genres' : 'tags'), isFalse);
      });
    }
  });

  group('getByGenre · tür kanıtı', () {
    test('etiketi gerçekten taşıyan oyun "Savaş" etiketiyle döner', () async {
      final rawg = _FakeRawg((_) => _json({
            'results': [
              _game(4332, 'Spec Ops: The Line',
                  genres: ['shooter', 'action'],
                  tags: ['singleplayer', 'war', 'military'],
                  rating: 4.1),
            ],
          }));
      final games = await rawg.service().getByGenre(_genre('Savaş'));

      expect(games, hasLength(1));
      expect(games.single.genres, ['Nişancı', 'Aksiyon', 'Savaş']);
    });

    test('filtre yok sayılıp genel liste dönerse türü olmayan oyun elenir, '
        'sorgulanan tür oyuna eklenmez', () async {
      final rawg = _FakeRawg((_) => _json({
            'results': [
              _game(3328, 'The Witcher 3',
                  genres: ['action', 'role-playing-games-rpg'],
                  tags: ['open-world', 'fantasy']),
              _game(998, 'Battlefield 1',
                  genres: ['shooter', 'action'], tags: ['war']),
            ],
          }));
      final games = await rawg.service().getByGenre(_genre('Savaş'));

      expect(games.map((g) => g.title), ['Battlefield 1']);
      expect(games.every((g) => g.genres.contains('Savaş')), isTrue);
    });

    test('Macera kanıtı oyunun türlerinden gelir; üçüncü sıradaki tür de '
        'kaybolmaz', () async {
      final rawg = _FakeRawg((_) => _json({
            'results': [
              _game(274755, 'Hades',
                  genres: ['indie', 'action', 'adventure'], tags: []),
            ],
          }));
      final games = await rawg.service().getByGenre(_genre('Macera'));

      // Kartta ilk iki tür görünür; Macera kanıtlı olduğu için eklenir.
      expect(games.single.genres, ['Bağımsız', 'Aksiyon', 'Macera']);
    });

    test('Bilim kurgu etiketi Türkçe ortak ada çevrilir', () async {
      final rawg = _FakeRawg((_) => _json({
            'results': [
              _game(4200, 'Portal 2',
                  genres: ['shooter', 'puzzle'], tags: ['sci-fi'], rating: 4.57),
            ],
          }));
      final games = await rawg.service().getByGenre(_genre('Bilim kurgu'));
      expect(games.single.genres, contains('Bilim kurgu'));
    });
  });

  group('Ortak modele dönüşüm', () {
    test('kimlik, tür, yıl, puan ve kapak doğru aktarılır', () async {
      final rawg = _FakeRawg((_) => _json({
            'results': [
              _game(4332, 'Spec Ops: The Line',
                  genres: ['shooter'], tags: ['war'], rating: 4.1),
            ],
          }));
      final game = (await rawg.service().getByGenre(_genre('Savaş'))).single;

      expect(game.id, 'rawg_4332');
      expect(game.type, ContentType.game);
      expect(game.title, 'Spec Ops: The Line');
      expect(game.year, 2012);
      expect(game.rating, closeTo(8.2, 1e-9)); // 4.1 / 5 → 8.2 / 10
      expect(game.hasRating, isTrue);
      expect(game.imageUrl, 'https://media.rawg.io/x.jpg');
      expect(game.meta, 'PC');
    });

    test('puan yoksa 0 olur ve "puan yok" sayılır', () async {
      final rawg = _FakeRawg((_) => _json({
            'results': [
              _game(1, 'Puansız', tags: ['war'], rating: null),
              _game(2, 'Oysuz', tags: ['war'], rating: 0),
            ],
          }));
      final games = await rawg.service().getByGenre(_genre('Savaş'));

      expect(games.map((g) => g.rating), [0, 0]);
      expect(games.any((g) => g.hasRating), isFalse);
      expect(games.first.shortInfo, '2012');
    });

    test('kapak yoksa adres boş kalır, yerine renkli görsel çizilir', () async {
      final rawg = _FakeRawg((_) => _json({
            'results': [
              _game(3, 'Kapaksız', tags: ['war'], image: null, released: null),
            ],
          }));
      final game = (await rawg.service().getByGenre(_genre('Savaş'))).single;

      expect(game.imageUrl, isNull);
      expect(game.backdropUrl, isNull);
      expect(game.artColors, isNotEmpty);
      expect(game.year, 0);
    });

    test('ratingOutOf10 ölçeği 0-10 aralığında tutar', () {
      expect(RawgService.ratingOutOf10(4.38), closeTo(8.76, 1e-9));
      expect(RawgService.ratingOutOf10(5), 10);
      expect(RawgService.ratingOutOf10(7), 10); // bozuk veri taşmaz
      expect(RawgService.ratingOutOf10(-1), 0);
      expect(RawgService.ratingOutOf10(null), 0);
    });

    test('themeLabels yalnızca doğru alandaki slug\'ı kanıt sayar', () {
      // "war" türlerde (genres) değil etiketlerde aranır; "adventure"
      // etiketlerde değil türlerde.
      expect(
        RawgService.themeLabels({
          'genres': [_slug('war')],
          'tags': [_slug('adventure')],
        }),
        isEmpty,
      );
      expect(
        RawgService.themeLabels({
          'genres': [_slug('adventure')],
          'tags': [_slug('war'), _slug('sci-fi')],
        }),
        ['Bilim kurgu', 'Macera', 'Savaş'],
      );
    });

    test('türü de etiketi de olmayan oyun "Oyun" etiketiyle görünür', () {
      expect(RawgService.withThemeLabels(const [], const {}), ['Oyun']);
    });
  });

  group('Boş liste ve servis hatası', () {
    test('boş sonuç boş liste döner', () async {
      final rawg = _FakeRawg((_) => _json({'count': 0, 'results': []}));
      expect(await rawg.service().getByGenre(_genre('Savaş')), isEmpty);
    });

    test('results alanı olmayan cevap boş liste döner', () async {
      final rawg = _FakeRawg((_) => _json({'detail': 'x'}));
      expect(await rawg.service().getByGenre(_genre('Macera')), isEmpty);
    });

    test('geçersiz anahtar (401) anlaşılır hata fırlatır', () async {
      final rawg = _FakeRawg((_) => _json({'error': 'key'}, 401));
      await expectLater(
        rawg.service().getByGenre(_genre('Savaş')),
        throwsA(isA<ContentServiceException>()
            .having((e) => e.statusCode, 'statusCode', 401)
            .having((e) => e.message, 'message', contains('RAWG'))),
      );
    });

    test('istek sınırı (429) hata fırlatır, sessizce boş dönmez', () async {
      final rawg = _FakeRawg((_) => _json({}, 429));
      await expectLater(
        rawg.service().getByGenre(_genre('Bilim kurgu')),
        throwsA(isA<ContentServiceException>()
            .having((e) => e.statusCode, 'statusCode', 429)),
      );
    });

    test('anahtar yoksa istek atılmadan hata fırlatır', () async {
      final rawg = _FakeRawg((_) => _json({'results': []}));
      final service = RawgService(
        apiKey: '',
        client: MockClient((r) async {
          rawg.requests.add(r.url);
          return _json({'results': []});
        }),
      );
      await expectLater(
        service.getByGenre(_genre('Savaş')),
        throwsA(isA<ContentServiceException>()),
      );
      expect(rawg.requests, isEmpty);
    });
  });

  group('Film → Oyun ve Kitap → Oyun (servis düzeyinde)', () {
    // Seçilen kaynağın türleri ortak tabloyla eşlenir; her eşleşen tür için
    // RAWG'dan aday gelir. Motorun kendisi (recommendFrom) Ahmet'te; burada
    // yalnızca RAWG'ın her kaynak türüne doğru, kanıtlı aday verdiği
    // doğrulanır.
    Future<Map<String, List<String>>> candidatesFor(List<String> sourceGenres) async {
      final rawg = _FakeRawg((uri) {
        final q = uri.queryParameters;
        if (q['tags'] == 'war') {
          return _json({
            'results': [
              _game(998, 'Battlefield 1', genres: ['shooter'], tags: ['war']),
            ],
          });
        }
        if (q['tags'] == 'sci-fi') {
          return _json({
            'results': [
              _game(4200, 'Portal 2', genres: ['puzzle'], tags: ['sci-fi']),
            ],
          });
        }
        if (q['genres'] == 'adventure') {
          return _json({
            'results': [
              _game(3439, 'Life is Strange', genres: ['adventure']),
            ],
          });
        }
        return _json({'results': []});
      });
      final service = rawg.service();
      final out = <String, List<String>>{};
      for (final name in sourceGenres) {
        final genre = GenreMap.match(name);
        if (genre == null) continue; // ortak tabloda yoksa aday aranmaz
        final games = await service.getByGenre(genre);
        out[genre.label] = [
          for (final g in games)
            if (g.genres.contains(genre.label)) g.title,
        ];
      }
      return out;
    }

    test('Savaş filmi → Savaş etiketli oyun', () async {
      expect(await candidatesFor(['Savaş', 'Dram']), {
        'Savaş': ['Battlefield 1'],
        'Dram': <String>[],
      });
    });

    test('Bilim kurgu kitabı → Bilim kurgu etiketli oyun', () async {
      expect(await candidatesFor(['Bilim kurgu']), {
        'Bilim kurgu': ['Portal 2'],
      });
    });

    test('Macera kaynağı → Macera türündeki oyun; eşlenemeyen tür atlanır',
        () async {
      expect(await candidatesFor(['Macera', 'Biyografi']), {
        'Macera': ['Life is Strange'],
      });
    });
  });
}
