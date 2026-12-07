import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:arsiv_app/core/config/genre_map.dart';
import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/services/content_service.dart';
import 'package:arsiv_app/services/library_store.dart';
import 'package:arsiv_app/services/tmdb_service.dart';

http.Response _json(Object body, {int status = 200}) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

/// Savaş satırı Enes'in #39 PR'ında GenreMap'e ekleniyor; #39 birleşmeden
/// önce de aynı TMDB kimliğiyle (10752) test edebilmek için ortak yardımcı.
Genre _warGenre() =>
    GenreMap.match('Savaş') ??
    const Genre(
      label: 'Savaş',
      aliases: ['savaş', 'savas', 'war'],
      tmdbId: 10752,
      booksSubject: 'war',
      rawgParam: 'tags',
      rawgValue: 'war',
    );

Map<String, dynamic> _rawMovie({
  required int id,
  required String title,
  String? originalTitle,
  String? releaseDate = '2020-01-10',
  num? voteAverage = 8.1,
  List<int> genreIds = const [10752],
  String? overview = 'Örnek Türkçe film özeti.',
  String? posterPath = '/poster.jpg',
  String? backdropPath = '/backdrop.jpg',
}) =>
    {
      'id': id,
      'title': title,
      'original_title': originalTitle ?? title,
      'release_date': releaseDate,
      'vote_average': voteAverage,
      'genre_ids': genreIds,
      'overview': overview,
      'poster_path': posterPath,
      'backdrop_path': backdropPath,
    };

void main() {
  group('TMDB ortak tür karşılıkları (Savaş, Bilim kurgu, Macera)', () {
    test('üç demo türünün TMDB kimlikleri genreNames ve GenreMap ile tutarlıdır',
        () {
      final war = _warGenre();
      final sciFi = GenreMap.match('Bilim kurgu')!;
      final adventure = GenreMap.match('Macera')!;

      expect(war.tmdbId, 10752);
      expect(TmdbService.genreNames[10752], 'Savaş');

      expect(sciFi.tmdbId, 878);
      expect(TmdbService.genreNames[878], 'Bilim kurgu');

      expect(adventure.tmdbId, 12);
      expect(TmdbService.genreNames[12], 'Macera');
    });

    test('getByGenre üç demo türünde doğru with_genres parametresini gönderir',
        () async {
      final requestedGenreIds = <String>[];
      final client = MockClient((request) async {
        expect(request.url.path, '/3/discover/movie');
        expect(request.url.queryParameters['sort_by'], 'popularity.desc');
        expect(request.url.queryParameters['language'], 'tr-TR');
        final id = request.url.queryParameters['with_genres']!;
        requestedGenreIds.add(id);
        return _json({
          'results': [
            _rawMovie(
              id: int.parse(id),
              title: 'Film $id',
              genreIds: [int.parse(id)],
            ),
          ],
        });
      });

      final service = TmdbService(client: client, token: 'eyJ.test.token');
      final warFilms = await service.getByGenre(_warGenre());
      final sciFiFilms =
          await service.getByGenre(GenreMap.match('Bilim kurgu')!);
      final advFilms = await service.getByGenre(GenreMap.match('Macera')!);

      expect(requestedGenreIds, ['10752', '878', '12']);
      expect(warFilms.single.genres, contains('Savaş'));
      expect(sciFiFilms.single.genres, contains('Bilim kurgu'));
      expect(advFilms.single.genres, contains('Macera'));
    });
  });

  group('Tür kanıtı ve üçüncü türün korunması', () {
    test('kanıtı olmayan film elenir; sorgulanan tür adaya koşulsuz eklenmez',
        () async {
      final client = MockClient((_) async => _json({
            'results': [
              // Gerçek savaş filmi (3. sırada Savaş var).
              _rawMovie(
                id: 101,
                title: '1917',
                genreIds: [18, 28, 10752],
              ),
              // Genel listeden sızan, genre_ids içinde 10752 olmayan film.
              _rawMovie(
                id: 102,
                title: 'Alakasız Komedi',
                genreIds: [35, 10749],
              ),
              // genre_ids boş film.
              _rawMovie(
                id: 103,
                title: 'Türsüz Film',
                genreIds: const [],
              ),
            ],
          }));

      final films = await TmdbService(client: client, token: 'eyJ.test.token')
          .getByGenre(_warGenre());

      expect(films.map((f) => f.id), ['tmdb_101']);
      expect(films.single.genres, ['Dram', 'Aksiyon', 'Savaş']);
    });

    test('mapGenres ve themeLabels 3. sıradaki ortak türleri korur', () {
      expect(
        TmdbService.mapGenres(const [18, 28, 10752, 878]),
        ['Dram', 'Aksiyon', 'Savaş', 'Bilim kurgu'],
      );
      expect(
        TmdbService.themeLabels(const [18, 10751, 12, 10752]),
        ['Dram', 'Macera', 'Savaş'],
      );
    });

    test('getDetails kaynak filmdeki 3. ortak türü (ör. Savaş) düşürmez',
        () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/3/movie/530915');
        return _json({
          'id': 530915,
          'runtime': 119,
          'overview': 'İki askerin zamana karşı yolculuğu.',
          'vote_average': 8.0,
          'genres': [
            {'id': 18, 'name': 'Dram'},
            {'id': 28, 'name': 'Aksiyon'},
            {'id': 10752, 'name': 'Savaş'},
          ],
          'credits': {
            'crew': [
              {'job': 'Director', 'name': 'Sam Mendes'},
            ],
          },
        });
      });

      const base = ContentItem(
        id: 'tmdb_530915',
        type: ContentType.film,
        title: '1917',
        year: 2019,
        rating: 8.0,
        genres: ['Dram', 'Aksiyon'],
        description: 'Kısa',
        meta: '1917',
        artColors: [Colors.black, Colors.black],
      );

      final detailed =
          await TmdbService(client: client, token: 'eyJ.test.token')
              .getDetails(base);

      expect(detailed.id, 'tmdb_530915');
      expect(detailed.genres, ['Dram', 'Aksiyon', 'Savaş']);
      expect(detailed.creator, 'Sam Mendes');
      expect(detailed.length, 119);
    });
  });

  group('Kimlik ayrımı, puan ölçeği, eksik alanlar ve hatalı cevaplar', () {
    test('film (tmdb_<id>) ve dizi (tmdb_tv_<id>) kimlikleri çakışmaz',
        () async {
      expect(TmdbService.movieIdFrom('tmdb_42'), '42');
      expect(TmdbService.movieIdFrom('tmdb_tv_42'), isNull);
      expect(TmdbService.movieIdFrom('rawg_42'), isNull);
      expect(TmdbService.movieIdFrom('tmdb_'), isNull);

      final client = MockClient((_) async => fail('dizi için film isteği atılmamalı'));
      const tvItem = ContentItem(
        id: 'tmdb_tv_1396',
        type: ContentType.film,
        title: 'Dizi Kaydı',
        year: 2008,
        rating: 8.9,
        genres: ['Dram'],
        description: '',
        meta: '',
        artColors: [Colors.black, Colors.black],
      );
      final result = await TmdbService(client: client, token: 'eyJ.test.token')
          .getDetails(tvItem);
      expect(result, same(tvItem));
    });

    test('ratingOutOf10 puanı 0-10 aralığında tutar; eksik puan 0 olur', () {
      expect(TmdbService.ratingOutOf10(null), 0);
      expect(TmdbService.ratingOutOf10(0), 0);
      expect(TmdbService.ratingOutOf10(-2), 0);
      expect(TmdbService.ratingOutOf10(double.nan), 0);
      expect(TmdbService.ratingOutOf10(7.8), 7.8);
      expect(TmdbService.ratingOutOf10(12.5), 10.0);
    });

    test('eksik puan, boş afiş/arka plan ve eksik özet çökmeden dönüştürülür',
        () async {
      final client = MockClient((_) async => _json({
            'results': [
              _rawMovie(
                id: 77,
                title: 'Sessiz Cephe',
                voteAverage: null,
                posterPath: '',
                backdropPath: null,
                overview: '   ',
                genreIds: const [10752],
              ),
              _rawMovie(
                id: 78,
                title: 'Sıfır Puanlı Film',
                voteAverage: 0,
                posterPath: null,
                backdropPath: '',
                genreIds: const [10752],
              ),
            ],
          }));

      final films = await TmdbService(client: client, token: 'eyJ.test.token')
          .getByGenre(_warGenre());

      expect(films.length, 2);
      expect(films[0].id, 'tmdb_77');
      expect(films[0].rating, 0);
      expect(films[0].hasRating, isFalse);
      expect(films[0].imageUrl, isNull);
      expect(films[0].backdropUrl, isNull);
      expect(films[0].description, 'Türkçe açıklama bulunmuyor.');

      expect(films[1].rating, 0);
      expect(films[1].hasRating, isFalse);
      expect(films[1].imageUrl, isNull);
    });

    test('boş liste, results alanı olmayan cevap ve 401/429 hataları',
        () async {
      final emptyClient = MockClient((_) async => _json({'results': []}));
      expect(
        await TmdbService(client: emptyClient, token: 'eyJ.test.token')
            .getByGenre(_warGenre()),
        isEmpty,
      );

      final malformedClient = MockClient((_) async => _json({'page': 1}));
      expect(
        await TmdbService(client: malformedClient, token: 'eyJ.test.token')
            .getByGenre(_warGenre()),
        isEmpty,
      );

      final unauthorized =
          MockClient((_) async => _json({'status_message': 'Invalid API key'}, status: 401));
      expect(
        TmdbService(client: unauthorized, token: 'eyJ.test.token')
            .getByGenre(_warGenre()),
        throwsA(isA<ContentServiceException>()
            .having((e) => e.statusCode, 'statusCode', 401)),
      );

      final rateLimited =
          MockClient((_) async => _json({'status_message': 'Too many'}, status: 429));
      expect(
        TmdbService(client: rateLimited, token: 'eyJ.test.token')
            .getByGenre(_warGenre()),
        throwsA(isA<ContentServiceException>()
            .having((e) => e.statusCode, 'statusCode', 429)),
      );

      final noKeyClient = MockClient((_) async => fail('istek atılmamalı'));
      expect(
        TmdbService(client: noKeyClient, token: '').getByGenre(_warGenre()),
        throwsA(isA<ContentServiceException>()),
      );
    });
  });

  group('Servis düzeyinde Kitap → Film ve Oyun → Film akışları', () {
    tearDown(LibraryStore.instance.stop);

    test('Kitap (Bilim kurgu) → Film adayı bulunur, Detay açılır ve kütüphaneye eklenir',
        () async {
      final client = MockClient((request) async {
        if (request.url.path == '/3/discover/movie') {
          expect(request.url.queryParameters['with_genres'], '878');
          return _json({
            'results': [
              _rawMovie(
                id: 157336,
                title: 'Yıldızlararası',
                originalTitle: 'Interstellar',
                releaseDate: '2014-11-05',
                voteAverage: 8.4,
                genreIds: [12, 18, 878],
              ),
            ],
          });
        }
        if (request.url.path == '/3/movie/157336') {
          return _json({
            'id': 157336,
            'runtime': 169,
            'overview': 'Yeni bir yuva arayan astronotların yolculuğu.',
            'vote_average': 8.4,
            'genres': [
              {'id': 12, 'name': 'Macera'},
              {'id': 18, 'name': 'Dram'},
              {'id': 878, 'name': 'Bilim kurgu'},
            ],
            'credits': {
              'crew': [
                {'job': 'Director', 'name': 'Christopher Nolan'},
              ],
            },
          });
        }
        return fail('beklenmeyen istek: ${request.url}');
      });

      const sourceBook = ContentItem(
        id: 'gb_dune',
        type: ContentType.book,
        title: 'Dune',
        year: 1965,
        rating: 9.0,
        genres: ['Bilim kurgu'],
        description: 'Çöl gezegeni',
        meta: '412 sayfa',
        artColors: [Colors.black, Colors.black],
      );

      final matchedGenre = GenreMap.match(sourceBook.genres.first)!;
      final service = TmdbService(client: client, token: 'eyJ.test.token');
      final candidates = await service.getByGenre(matchedGenre);

      expect(candidates.length, 1);
      final film = candidates.single;
      expect(film.id, 'tmdb_157336');
      expect(film.type, ContentType.film);
      expect(film.genres, contains('Bilim kurgu'));

      // Detay geçişi ve kütüphaneye ekleme doğru tmdb_<id> kimliğiyle çalışır.
      final detailed = await service.getDetails(film);
      expect(detailed.creator, 'Christopher Nolan');
      expect(detailed.length, 169);

      LibraryStore.instance.add(detailed);
      expect(LibraryStore.instance.contains(detailed), isTrue);
      expect(LibraryStore.instance.entryFor(detailed)?.item.id, 'tmdb_157336');
    });

    test('Oyun (Macera, Savaş) → Film adayları her iki türde de kanıtlı döner',
        () async {
      final client = MockClient((request) async {
        final gid = request.url.queryParameters['with_genres'];
        if (gid == '12') {
          return _json({
            'results': [
              _rawMovie(
                id: 85,
                title: 'Kutsal Hazine Avcıları',
                genreIds: [12, 28],
                voteAverage: 7.9,
              ),
            ],
          });
        }
        if (gid == '10752') {
          return _json({
            'results': [
              _rawMovie(
                id: 857,
                title: 'Er Ryan\'ı Kurtarmak',
                genreIds: [18, 36, 10752],
                voteAverage: 8.2,
              ),
            ],
          });
        }
        return _json({'results': []});
      });

      const sourceGame = ContentItem(
        id: 'rawg_3696',
        type: ContentType.game,
        title: 'Örnek Savaş ve Macera Oyunu',
        year: 2022,
        rating: 8.5,
        genres: ['Macera', 'Savaş'],
        description: '',
        meta: 'PC',
        artColors: [Colors.black, Colors.black],
      );

      final service = TmdbService(client: client, token: 'eyJ.test.token');
      final adventureFilms =
          await service.getByGenre(GenreMap.match(sourceGame.genres[0])!);
      final warFilms = await service.getByGenre(_warGenre());

      expect(adventureFilms.single.id, 'tmdb_85');
      expect(adventureFilms.single.genres, contains('Macera'));
      expect(warFilms.single.id, 'tmdb_857');
      expect(warFilms.single.genres, contains('Savaş'));
      expect(TmdbService.attribution, contains('TMDB'));
    });
  });
}
