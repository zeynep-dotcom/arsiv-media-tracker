import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:arsiv_app/core/config/genre_map.dart';
import 'package:arsiv_app/core/theme/app_theme.dart';
import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/screens/detail/detail_screen.dart';
import 'package:arsiv_app/screens/discover/discover_screen.dart';
import 'package:arsiv_app/services/app_services.dart';
import 'package:arsiv_app/services/content_service.dart';
import 'package:arsiv_app/services/library_store.dart';
import 'package:arsiv_app/services/tmdb_service.dart';
import 'package:arsiv_app/widgets/tonight_sheet.dart';

http.Response _json(Object body, {int status = 200}) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

Map<String, dynamic> _movieJson(int id, String title) => {
      'id': id,
      'title': title,
      'original_title': title,
      'release_date': '2024-05-01',
      'vote_average': 8.0,
      'genre_ids': [878],
      'overview': '$title özeti.',
      'poster_path': null,
      'backdrop_path': null,
    };

Map<String, dynamic> _tvJson(int id, String name) => {
      'id': id,
      'name': name,
      'original_name': name,
      'first_air_date': '2024-02-10',
      'vote_average': 8.4,
      'genre_ids': [10765],
      'overview': '$name dizi özeti.',
      'poster_path': null,
      'backdrop_path': null,
    };

ContentItem _item(String id, String title) => ContentItem(
      id: id,
      type: ContentType.film,
      title: title,
      year: 2024,
      rating: 8.0,
      genres: const ['Bilim kurgu'],
      description: 'Açıklama',
      meta: '',
      artColors: const [Colors.black, Colors.black],
    );

class _StubContentService implements ContentService {
  @override
  Future<List<ContentItem>> getByGenre(Genre genre, {int page = 1}) async =>
      const [];

  @override
  Future<ContentItem> getDetails(ContentItem item) async => item;

  @override
  Future<List<ContentItem>> getPopular({int page = 1}) async => const [];

  @override
  Future<List<ContentItem>> search(String query, {int page = 1}) async =>
      const [];
}

void main() {
  group('TmdbService.discoverTonight ve platformlar', () {
    test('film keşfinde with_runtime.lte ve with_genres doğru gönderilir',
        () async {
      final seenParams = <Map<String, String>>[];
      final client = MockClient((request) async {
        expect(request.url.path, '/3/discover/movie');
        seenParams.add(request.url.queryParameters);
        return _json({
          'results': [_movieJson(10, 'Kısa Bilim Kurgu')],
        });
      });

      final service = TmdbService(client: client, token: 'eyJ.test.token');
      final sciFi = GenreMap.match('Bilim kurgu')!;

      final withLimit = await service.discoverTonight(
        genre: sciFi,
        maxRuntimeMinutes: 90,
      );
      expect(withLimit.single.id, 'tmdb_10');
      expect(seenParams.last['with_genres'], '878');
      expect(seenParams.last['with_runtime.lte'], '90');

      // "Fark etmez" -> with_runtime.lte gönderilmez.
      await service.discoverTonight(genre: sciFi, maxRuntimeMinutes: null);
      expect(seenParams.last.containsKey('with_runtime.lte'), isFalse);
      expect(seenParams.last['with_genres'], '878');
    });

    test('dizi keşfinde /3/discover/tv, bölüm süresi ve TV türü gönderilir',
        () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/3/discover/tv');
        expect(request.url.queryParameters['with_genres'], '10765');
        expect(request.url.queryParameters['with_runtime.lte'], '90');
        return _json({
          'results': [_tvJson(55, 'Yıldız İstasyonu')],
        });
      });

      final service = TmdbService(client: client, token: 'eyJ.test.token');
      final list = await service.discoverTonight(
        tv: true,
        genre: GenreMap.match('Bilim kurgu'),
        maxRuntimeMinutes: 90,
      );

      expect(list.single.id, 'tmdb_tv_55');
      expect(list.single.title, 'Yıldız İstasyonu');
      expect(list.single.genres, ['Bilim kurgu']);
    });

    test('getTonightWatchProviders film ve dizi için TR platformlarını getirir',
        () async {
      final paths = <String>[];
      final client = MockClient((request) async {
        paths.add(request.url.path);
        return _json({
          'results': {
            'TR': {
              'flatrate': [
                {
                  'provider_id': 8,
                  'provider_name': 'Netflix',
                  'logo_path': '/nf.png',
                },
              ],
              'buy': [
                {
                  'provider_id': 8,
                  'provider_name': 'Netflix',
                  'logo_path': '/nf.png',
                },
                {
                  'provider_id': 2,
                  'provider_name': 'Apple TV',
                  'logo_path': null,
                },
              ],
            },
          },
        });
      });

      final service = TmdbService(client: client, token: 'eyJ.test.token');
      final filmProviders =
          await service.getTonightWatchProviders(_item('tmdb_10', 'F'));
      final tvProviders =
          await service.getTonightWatchProviders(_item('tmdb_tv_55', 'D'));

      expect(paths, ['/3/movie/10/watch/providers', '/3/tv/55/watch/providers']);
      expect(filmProviders.map((p) => p.name), ['Netflix', 'Apple TV']);
      expect(
        filmProviders.first.logoUrl,
        'https://image.tmdb.org/t/p/w92/nf.png',
      );
      expect(tvProviders.length, 2);
    });
  });

  group('TonightPicker', () {
    test('tercihlerden ilk geçerli türü ön seçer ve uygun adayları süzer', () {
      expect(
        TonightPicker.initialGenre(['Bilinmeyen', 'Bilim kurgu', 'Dram'])
            ?.label,
        'Bilim kurgu',
      );
      expect(TonightPicker.initialGenre(const []), isNull);

      final filtered = TonightPicker.filterEligible(
        [
          _item('tmdb_1', 'Kütüphanede'),
          _item('tmdb_2', 'Gizli'),
          _item('tmdb_3', 'Gösterildi'),
          _item('tmdb_4', 'Uygun 1'),
          _item('tmdb_4', 'Tekrar'),
          _item('tmdb_5', 'Uygun 2'),
        ],
        libraryIds: {'tmdb_1'},
        hiddenIds: {'tmdb_2'},
        shownIds: {'tmdb_3'},
      );
      expect(filtered.map((i) => i.id), ['tmdb_4', 'tmdb_5']);
    });
  });

  group('TonightSheet widget akışı', () {
    late ContentService origFilms, origBooks, origGames;

    setUp(() {
      origFilms = AppServices.films;
      origBooks = AppServices.books;
      origGames = AppServices.games;
      LibraryStore.instance.stop();
    });

    tearDown(() {
      AppServices.films = origFilms;
      AppServices.books = origBooks;
      AppServices.games = origGames;
      LibraryStore.instance.stop();
    });

    Future<void> pumpSheet(
      WidgetTester tester, {
      required TmdbService service,
      Set<String> hiddenIds = const {},
      List<String> favoriteGenres = const ['Bilim kurgu'],
    }) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: TonightSheet(
              service: service,
              hiddenIds: hiddenIds,
              favoriteGenres: favoriteGenres,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
        'tercih türü ön seçili açılır, kütüphane ve gizlenenler elenir, Başka göster yeni 3 öneri getirir ve Detay açılır',
        (tester) async {
      final seenQueries = <Uri>[];
      final client = MockClient((request) async {
        seenQueries.add(request.url);
        if (request.url.path.endsWith('/watch/providers')) {
          return _json({
            'results': {
              'TR': {
                'flatrate': [
                  {'provider_id': 8, 'provider_name': 'Netflix'},
                ],
              },
            },
          });
        }
        if (request.url.path == '/3/discover/movie') {
          return _json({
            'results': [
              _movieJson(1, 'Kütüphane Filmi'),
              _movieJson(2, 'Gizlenen Film'),
              _movieJson(3, 'Film Üç'),
              _movieJson(4, 'Film Dört'),
              _movieJson(5, 'Film Beş'),
              _movieJson(6, 'Film Altı'),
              _movieJson(7, 'Film Yedi'),
              _movieJson(8, 'Film Sekiz'),
            ],
          });
        }
        return _json({'results': []});
      });

      final service = TmdbService(client: client, token: 'eyJ.test.token');
      AppServices.films = service;
      LibraryStore.instance.add(_item('tmdb_1', 'Kütüphane Filmi'));

      await pumpSheet(
        tester,
        service: service,
        hiddenIds: const {'tmdb_2'},
        favoriteGenres: const ['Bilim kurgu'],
      );

      // İlk istek Bilim kurgu (878) + 90 dk ile atılır.
      final firstDiscover =
          seenQueries.firstWhere((u) => u.path == '/3/discover/movie');
      expect(firstDiscover.queryParameters['with_genres'], '878');
      expect(firstDiscover.queryParameters['with_runtime.lte'], '90');

      // Kütüphanedeki (1) ve gizlenen (2) elenir; 3, 4, 5 gösterilir.
      expect(find.text('Kütüphane Filmi'), findsNothing);
      expect(find.text('Gizlenen Film'), findsNothing);
      expect(find.text('Film Üç'), findsOneWidget);
      expect(find.text('Film Dört'), findsOneWidget);
      expect(find.text('Film Beş'), findsOneWidget);
      expect(find.text('Film Altı'), findsNothing);
      // Platform rozeti görünür.
      expect(find.text('Netflix'), findsWidgets);

      // "Başka göster" yeni 3 öneri getirir (6, 7, 8).
      await tester.tap(find.byKey(const Key('tonight-show-more')));
      await tester.pumpAndSettle();
      expect(find.text('Film Üç'), findsNothing);
      expect(find.text('Film Altı'), findsOneWidget);
      expect(find.text('Film Yedi'), findsOneWidget);
      expect(find.text('Film Sekiz'), findsOneWidget);

      // Karta dokununca mevcut Detay ekranına gider.
      await tester.tap(find.text('Film Altı'));
      await tester.pumpAndSettle();
      expect(find.byType(DetailScreen), findsOneWidget);
      expect(find.text('Film Altı'), findsOneWidget);
    });

    testWidgets('boş sonuç ve servis hatasında Tekrar dene çalışır',
        (tester) async {
      var shouldFail = true;
      final client = MockClient((request) async {
        if (request.url.path == '/3/discover/movie') {
          if (shouldFail) {
            return _json({'status_message': 'Unauthorized'}, status: 401);
          }
          return _json({'results': []});
        }
        return _json({'results': []});
      });

      final service = TmdbService(client: client, token: 'eyJ.test.token');
      await pumpSheet(tester, service: service, favoriteGenres: const []);

      // İlk çağrıda hata durumu ve Tekrar dene görünür.
      expect(find.byKey(const Key('tonight-error')), findsOneWidget);
      expect(find.text('Tekrar dene'), findsOneWidget);

      // Tekrar dene -> boş sonuç durumu.
      shouldFail = false;
      await tester.tap(find.text('Tekrar dene'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tonight-empty')), findsOneWidget);
    });

    testWidgets('Keşfet ekranındaki "Bu akşam ne izlesem?" düğmesi paneli açar',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final client = MockClient((request) async {
        if (request.url.path == '/3/discover/movie') {
          return _json({
            'results': [_movieJson(99, 'Akşam Filmi')],
          });
        }
        return _json({'results': []});
      });
      AppServices.films = TmdbService(client: client, token: 'eyJ.test.token');
      AppServices.books = _StubContentService();
      AppServices.games = _StubContentService();

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: const Scaffold(body: DiscoverScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('tonight-trigger-button')), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const Key('tonight-trigger-button')),
      );
      await tester.tap(find.byKey(const Key('tonight-trigger-button')));
      await tester.pumpAndSettle();

      expect(find.byType(TonightSheet), findsOneWidget);
      expect(find.text('Akşam Filmi'), findsOneWidget);
    });
  });
}
