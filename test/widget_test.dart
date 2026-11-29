import 'dart:convert';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:arsiv_app/app.dart';
import 'package:arsiv_app/core/config/genre_map.dart';
import 'package:arsiv_app/core/theme/app_theme.dart';
import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/models/library_entry.dart';
import 'package:arsiv_app/services/app_services.dart';
import 'package:arsiv_app/services/auth_service.dart';
import 'package:arsiv_app/services/content_service.dart';
import 'package:arsiv_app/services/google_books_service.dart';
import 'package:arsiv_app/services/http_json.dart';
import 'package:arsiv_app/services/library_store.dart';
import 'package:arsiv_app/services/rawg_service.dart';
import 'package:arsiv_app/services/sample_data.dart';
import 'package:arsiv_app/services/tmdb_service.dart';
import 'package:arsiv_app/widgets/film_extras_section.dart';
import 'package:arsiv_app/widgets/tv_details_section.dart';

/// Testlerde internete çıkmamak için sahte servis.
class FakeService implements ContentService {
  FakeService(this.items);
  final List<ContentItem> items;

  @override
  Future<List<ContentItem>> getPopular({int page = 1}) async =>
      page == 1 ? items : const [];

  @override
  Future<List<ContentItem>> search(String query, {int page = 1}) async =>
      page > 1
          ? const []
          : items
              .where(
                  (b) => b.title.toLowerCase().contains(query.toLowerCase()))
              .toList();

  @override
  Future<List<ContentItem>> getByGenre(Genre genre, {int page = 1}) async =>
      page == 1 ? items : const [];

  @override
  Future<ContentItem> getDetails(ContentItem item) async => item;
}

/// Testleri telefon boyutunda çalıştır (varsayılan 800x600 çok küçük).
void usePhoneScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
}

http.Response jsonResponse(Object body) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), 200);

void main() {
  setUp(() {
    AppServices.films = FakeService(SampleData.films);
    AppServices.tv = FakeService(SampleData.tvSeries);
    AppServices.books = FakeService(SampleData.books);
    AppServices.games = FakeService(SampleData.games);
    LibraryStore.instance.stop();
    // Uygulama AuthGate'ten açılır; testler giriş yapmış kullanıcıyla başlar.
    AuthService.instance = AuthService(
      auth: MockFirebaseAuth(signedIn: true),
      firestore: FakeFirebaseFirestore(),
    );
  });

  testWidgets('Alt menü dört ekran arasında geçiş yapar',
      (WidgetTester tester) async {
    usePhoneScreen(tester);
    await tester.pumpWidget(const ArsivApp());
    await tester.pumpAndSettle();

    expect(find.text('ARŞİV'), findsOneWidget);
    expect(find.text('Popüler Filmler'), findsOneWidget);

    await tester.tap(find.text('Kütüphanem').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Bu liste boş'), findsWidgets);

    await tester.tap(find.text('İstatistik'));
    await tester.pumpAndSettle();
    expect(find.text('İstatistiklerim'), findsOneWidget);
    expect(find.text('Kütüphanen boş'), findsOneWidget);

    await tester.tap(find.text('Ara'));
    await tester.pumpAndSettle();
    expect(find.text('Film, kitap, oyun ya da tür ara'), findsOneWidget);
  });

  testWidgets('Detay ekranından kütüphaneye eklenir',
      (WidgetTester tester) async {
    usePhoneScreen(tester);
    await tester.pumpWidget(const ArsivApp());
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Detay'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Detay'));
    await tester.pumpAndSettle();
    expect(find.text('Kütüphaneme Ekle'), findsOneWidget);

    await tester.ensureVisible(find.text('Kütüphaneme Ekle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kütüphaneme Ekle'));
    await tester.pump();
    expect(find.text('Kütüphanende'), findsOneWidget);
  });

  test('Bitti seçilince istatistik verisi oluşur', () {
    final store = LibraryStore.instance;
    final film = SampleData.films.first;
    store.add(film);
    expect(store.entryFor(film)!.status, LibraryStatus.planned);

    store.setStatus(film, LibraryStatus.done);
    final entry = store.entryFor(film)!;
    expect(entry.progress, 1);
    expect(entry.completedAt, isNotNull);

    store.setStatus(film, LibraryStatus.planned);
    expect(store.entryFor(film)!.completedAt, isNull);
  });

  group('GenreMap', () {
    test('Türkçe tür adlarını tanır', () {
      expect(GenreMap.match('korku')?.tmdbId, 27);
      expect(GenreMap.match('  KORKU ')?.booksSubject, 'horror');
      expect(GenreMap.match('Bilim kurgu')?.tmdbId, 878);
      expect(GenreMap.match('Dram')?.tmdbId, 18);
      expect(GenreMap.match('gerilim')?.booksSubject, 'thriller');
      expect(GenreMap.all.length, 9);
      expect(GenreMap.match('Harry Potter'), isNull);
    });
  });

  group('GoogleBooksService', () {
    test('volumeInfo alanlarını ContentItem modeline çevirir', () async {
      final client = MockClient((request) async {
        expect(request.url.queryParameters['q'], 'intitle:dune');
        return jsonResponse({
          'items': [
            {
              'id': 'abc',
              'volumeInfo': {
                'title': 'Dune',
                'authors': ['Frank Herbert'],
                'publishedDate': '1965-08-01',
                'pageCount': 412,
                'averageRating': 4.5,
                'categories': ['Fiction'],
                'description': '<p>Çöl gezegeni</p>',
                'imageLinks': {
                  'thumbnail':
                      'http://books.google.com/x?id=abc&zoom=1&edge=curl',
                },
              },
            },
            {'id': 'no-title', 'volumeInfo': <String, dynamic>{}},
          ],
        });
      });

      final books =
          await GoogleBooksService(client: client, apiKey: '').search('dune');

      expect(books, hasLength(1));
      final book = books.single;
      expect(book.title, 'Dune');
      expect(book.type, ContentType.book);
      expect(book.year, 1965);
      expect(book.rating, 9.0);
      expect(book.meta, 'Frank Herbert · 412 sayfa');
      expect(book.description, 'Çöl gezegeni');
      expect(book.imageUrl, 'https://books.google.com/x?id=abc&zoom=1');
    });

    test('tür araması önce subject, boşsa yedek sorgularla yapılır', () async {
      final queries = <String?>[];
      final client = MockClient((request) async {
        queries.add(request.url.queryParameters['q']);
        return jsonResponse({'items': []});
      });
      final result = await GoogleBooksService(client: client, apiKey: '')
          .getByGenre(GenreMap.match('korku')!);
      expect(result, isEmpty);
      expect(queries, ['subject:horror', 'horror', 'Korku']);
    });

    test('503 gelirse tekrar dener ve sonucu döndürür', () async {
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        if (calls == 1) return http.Response('', 503);
        return jsonResponse({
          'items': [
            {
              'id': 'x',
              'volumeInfo': {'title': 'Roman'},
            },
          ],
        });
      });
      final books =
          await GoogleBooksService(client: client, apiKey: '').getPopular();
      expect(calls, 2);
      expect(books.single.title, 'Roman');
    });

    test('429 yanıtında anlaşılır hata verir', () async {
      final client = MockClient((_) async => http.Response('', 429));
      expect(
        GoogleBooksService(client: client, apiKey: '').getPopular(),
        throwsA(isA<ContentServiceException>()),
      );
    });

    test('getDetails /volumes/{id} ile yazar, sayfa ve açıklamayı ekler',
        () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/books/v1/volumes/abc');
        return jsonResponse({
          'id': 'abc',
          'volumeInfo': {
            'title': 'Dune',
            'authors': ['Frank Herbert', 'Brian Herbert'],
            'pageCount': 896,
            'averageRating': 4.0,
            'description': '<p>Tam <b>açıklama</b></p>',
            'categories': ['Fiction / Science Fiction / General'],
            'imageLinks': {
              'thumbnail': 'http://books.google.com/t.jpg',
              'large': 'http://books.google.com/l.jpg&edge=curl',
            },
          },
        });
      });
      const listItem = ContentItem(
        id: 'gb_abc',
        type: ContentType.book,
        title: 'Dune',
        year: 1965,
        rating: 0,
        genres: ['Kitap'],
        description: 'Kısa',
        meta: '',
        artColors: [],
      );

      final detail = await GoogleBooksService(client: client, apiKey: '')
          .getDetails(listItem);

      expect(detail.creator, 'Frank Herbert, Brian Herbert');
      expect(detail.length, 896);
      expect(detail.lengthLabel, '896 sayfa');
      expect(detail.description, 'Tam açıklama');
      expect(detail.rating, 8.0);
      expect(detail.genres, ['Science Fiction']);
      expect(detail.imageUrl, 'https://books.google.com/l.jpg');
      expect(detail.title, 'Dune'); // değişmeyen alanlar korunur
    });

    test('getDetails başka kaynağın öğesinde istek atmaz', () async {
      final client = MockClient((_) async => fail('istek atılmamalı'));
      final film = SampleData.films.first;
      final result = await GoogleBooksService(client: client, apiKey: '')
          .getDetails(film);
      expect(result, same(film));
    });

    test('sayfalama startIndex parametresiyle yapılır', () async {
      final starts = <String?>[];
      final client = MockClient((request) async {
        starts.add(request.url.queryParameters['startIndex']);
        return jsonResponse({'items': []});
      });
      final service = GoogleBooksService(client: client, apiKey: '');
      await service.search('dune');
      await service.search('dune', page: 3);
      expect(starts, ['0', '40']);
    });

    test('popülerin 2. sayfası 1. sayfada sonuç veren sorguyla istenir',
        () async {
      final requests = <String>[];
      final client = MockClient((request) async {
        final q = request.url.queryParameters['q']!;
        final start = request.url.queryParameters['startIndex']!;
        requests.add('$q@$start');
        if (q == 'roman') return jsonResponse({'items': []});
        return jsonResponse({
          'items': [
            {
              'id': 'n$start',
              'volumeInfo': {'title': 'Novel $start'},
            },
          ],
        });
      });
      final service = GoogleBooksService(client: client, apiKey: '');
      final page1 = await service.getPopular();
      final page2 = await service.getPopular(page: 2);
      expect(page1.single.title, 'Novel 0');
      expect(page2.single.title, 'Novel 20');
      expect(requests, ['roman@0', 'novel@0', 'novel@20']);
    });
  });

  group('JsonFetcher', () {
    test('süresi dolan önbellek 429 gelince yedek olarak kullanılır', () async {
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        return calls == 1
            ? jsonResponse({'ok': true})
            : http.Response('', 429);
      });
      final fetcher = JsonFetcher(
        source: 'Test',
        client: client,
        cacheFor: Duration.zero,
        retries: 0,
      );
      final uri = Uri.https('example.com', '/x');
      expect(await fetcher.get(uri), {'ok': true});
      expect(await fetcher.get(uri), {'ok': true}); // 429, önbellekten
      expect(calls, 2);
    });

    test('önbellek yoksa 503 hata olarak iletilir', () async {
      final client = MockClient((_) async => http.Response('', 503));
      final fetcher = JsonFetcher(
        source: 'Test',
        client: client,
        retries: 0,
      );
      expect(
        fetcher.get(Uri.https('example.com', '/y')),
        throwsA(isA<ContentServiceException>()),
      );
    });
  });

  group('TmdbService', () {
    test('sonuçları ContentItem modeline çevirir', () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/3/discover/movie');
        expect(request.url.queryParameters['with_genres'], '27');
        expect(request.headers['Authorization'], 'Bearer eyJ.test.token');
        return jsonResponse({
          'results': [
            {
              'id': 42,
              'title': 'Korku Evi',
              'original_title': 'House of Fear',
              'release_date': '2024-10-31',
              'vote_average': 7.3,
              'genre_ids': [27, 53],
              'overview': 'Bir ev, bir sır.',
              'poster_path': '/p.jpg',
              'backdrop_path': '/b.jpg',
            },
          ],
        });
      });

      final films = await TmdbService(client: client, token: 'eyJ.test.token')
          .getByGenre(GenreMap.match('korku')!);

      final film = films.single;
      expect(film.type, ContentType.film);
      expect(film.year, 2024);
      expect(film.rating, 7.3);
      expect(film.genres, ['Korku', 'Gerilim']);
      expect(film.meta, 'House of Fear');
      expect(film.imageUrl, 'https://image.tmdb.org/t/p/w500/p.jpg');
      expect(film.backdropUrl, 'https://image.tmdb.org/t/p/w780/b.jpg');
    });

    test('kısa API Key api_key parametresiyle gönderilir', () async {
      final client = MockClient((request) async {
        expect(request.url.queryParameters['api_key'],
            '0123456789abcdef0123456789abcdef');
        expect(request.headers.containsKey('Authorization'), isFalse);
        return jsonResponse({'results': []});
      });
      await TmdbService(
              client: client, token: '0123456789abcdef0123456789abcdef')
          .getPopular();
    });

    test('anahtar yoksa istek atmadan hata verir', () async {
      final client = MockClient((_) async => fail('istek atılmamalı'));
      expect(
        TmdbService(client: client, token: '').getPopular(),
        throwsA(isA<ContentServiceException>()),
      );
    });

    test('getPopular sayfa numarasını page parametresiyle gönderir', () async {
      final client = MockClient((request) async {
        expect(request.url.queryParameters['page'], '2');
        return jsonResponse({'results': []});
      });
      final films = await TmdbService(client: client, token: 'eyJ.test.token')
          .getPopular(page: 2);
      expect(films, isEmpty);
    });

    test('getDetails /3/movie/{id} ile yönetmen, süre, tür ve açıklamayı ekler',
        () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/3/movie/42');
        expect(request.url.queryParameters['append_to_response'], 'credits');
        expect(request.url.queryParameters['language'], 'tr-TR');
        return jsonResponse({
          'id': 42,
          'runtime': 148,
          'overview': 'Rüya içinde rüya.',
          'vote_average': 8.8,
          'genres': [
            {'id': 878, 'name': 'Bilim-Kurgu'},
            {'id': 28, 'name': 'Aksiyon'},
          ],
          'credits': {
            'crew': [
              {'job': 'Producer', 'name': 'Emma Thomas'},
              {'job': 'Director', 'name': 'Christopher Nolan'},
            ],
          },
        });
      });

      const base = ContentItem(
        id: 'tmdb_42',
        type: ContentType.film,
        title: 'Başlangıç',
        year: 2010,
        rating: 8.0,
        genres: ['Film'],
        description: 'Kısa',
        meta: 'Inception',
        artColors: [],
      );

      final detail = await TmdbService(client: client, token: 'eyJ.test.token')
          .getDetails(base);

      expect(detail.creator, 'Christopher Nolan');
      expect(detail.creatorLabel, 'Yönetmen');
      expect(detail.length, 148);
      expect(detail.lengthLabel, '148 dk');
      expect(detail.description, 'Rüya içinde rüya.');
      expect(detail.genres, ['Bilim kurgu', 'Aksiyon']);
      expect(detail.rating, 8.8);
      expect(detail.title, 'Başlangıç');
      expect(detail.meta, 'Inception');
    });

    test('getDetails örnek veride istek göndermeden öğeyi döndürür', () async {
      final client = MockClient((_) async => fail('istek atılmamalı'));
      final sample = SampleData.films.first;
      final detail = await TmdbService(client: client, token: 'eyJ.test.token')
          .getDetails(sample);
      expect(detail, same(sample));
    });

    test('getWatchProviders Türkiye (TR) platformlarını tekrarsız getirir',
        () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/3/movie/42/watch/providers');
        return jsonResponse({
          'id': 42,
          'results': {
            'US': {
              'flatrate': [
                {'provider_id': 9, 'provider_name': 'Amazon Prime'}
              ]
            },
            'TR': {
              'flatrate': [
                {
                  'provider_id': 8,
                  'provider_name': 'Netflix',
                  'logo_path': '/netflix.jpg',
                },
              ],
              'rent': [
                {
                  'provider_id': 8,
                  'provider_name': 'Netflix',
                  'logo_path': '/netflix.jpg',
                },
                {
                  'provider_id': 2,
                  'provider_name': 'Apple TV',
                  'logo_path': '/apple.jpg',
                },
              ],
            },
          },
        });
      });

      const item = ContentItem(
        id: 'tmdb_42',
        type: ContentType.film,
        title: 'Başlangıç',
        year: 2010,
        rating: 8.8,
        genres: ['Bilim kurgu'],
        description: '',
        meta: '',
        artColors: [],
      );

      final providers =
          await TmdbService(client: client, token: 'eyJ.test.token')
              .getWatchProviders(item);

      expect(providers.map((p) => p.name), ['Netflix', 'Apple TV']);
      expect(
        providers.first.logoUrl,
        'https://image.tmdb.org/t/p/w92/netflix.jpg',
      );
    });

    test('getWatchProviders TR verisi yoksa boş liste döner', () async {
      final client = MockClient((_) async => jsonResponse({
            'id': 42,
            'results': {
              'US': {'flatrate': []},
            },
          }));
      const item = ContentItem(
        id: 'tmdb_42',
        type: ContentType.film,
        title: 'X',
        year: 2020,
        rating: 0,
        genres: ['Film'],
        description: '',
        meta: '',
        artColors: [],
      );
      final providers =
          await TmdbService(client: client, token: 'eyJ.test.token')
              .getWatchProviders(item);
      expect(providers, isEmpty);
    });

    test('getTrailerUrl resmi YouTube fragmanını seçer, yoksa null döner',
        () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/3/movie/42/videos');
        return jsonResponse({
          'id': 42,
          'results': [
            {
              'site': 'YouTube',
              'type': 'Teaser',
              'official': true,
              'key': 'teaser123',
            },
            {
              'site': 'YouTube',
              'type': 'Trailer',
              'official': true,
              'key': 'YoHD9XEInc0',
            },
          ],
        });
      });
      const item = ContentItem(
        id: 'tmdb_42',
        type: ContentType.film,
        title: 'Başlangıç',
        year: 2010,
        rating: 8.8,
        genres: ['Bilim kurgu'],
        description: '',
        meta: '',
        artColors: [],
      );

      final url = await TmdbService(client: client, token: 'eyJ.test.token')
          .getTrailerUrl(item);
      expect(url.toString(), 'https://www.youtube.com/watch?v=YoHD9XEInc0');

      final emptyClient =
          MockClient((_) async => jsonResponse({'id': 42, 'results': []}));
      final noUrl =
          await TmdbService(client: emptyClient, token: 'eyJ.test.token')
              .getTrailerUrl(item);
      expect(noUrl, isNull);
    });

    testWidgets(
        'FilmExtrasSection platformları, JustWatch kaynağını ve fragman butonunu gösterir',
        (tester) async {
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/watch/providers')) {
          return jsonResponse({
            'results': {
              'TR': {
                'flatrate': [
                  {'provider_id': 8, 'provider_name': 'Netflix'},
                  {'provider_id': 337, 'provider_name': 'Disney Plus'},
                ],
              },
            },
          });
        }
        return jsonResponse({
          'results': [
            {
              'site': 'YouTube',
              'type': 'Trailer',
              'official': true,
              'key': 'abc123xyz',
            },
          ],
        });
      });
      final service = TmdbService(client: client, token: 'eyJ.test.token');
      const item = ContentItem(
        id: 'tmdb_42',
        type: ContentType.film,
        title: 'Başlangıç',
        year: 2010,
        rating: 8.8,
        genres: ['Bilim kurgu'],
        description: '',
        meta: '',
        artColors: [],
      );

      Uri? launched;
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: FilmExtrasSection(
            item: item,
            service: service,
            onLaunchUrl: (url) async {
              launched = url;
              return true;
            },
          ),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Nerede izlenir'), findsOneWidget);
      expect(find.text('Kaynak: JustWatch'), findsOneWidget);
      expect(find.text('Netflix'), findsOneWidget);
      expect(find.text('Disney Plus'), findsOneWidget);
      expect(find.text('Fragmanı izle'), findsOneWidget);

      await tester.tap(find.text('Fragmanı izle'));
      await tester.pump();
      expect(launched.toString(), 'https://www.youtube.com/watch?v=abc123xyz');
    });

    testWidgets(
        'FilmExtrasSection platform ve fragman yoksa hiçbir şey göstermez',
        (tester) async {
      final client =
          MockClient((_) async => jsonResponse({'results': <String, dynamic>{}}));
      final service = TmdbService(client: client, token: 'eyJ.test.token');
      const item = ContentItem(
        id: 'tmdb_42',
        type: ContentType.film,
        title: 'Başlangıç',
        year: 2010,
        rating: 8.8,
        genres: ['Bilim kurgu'],
        description: '',
        meta: '',
        artColors: [],
      );

      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: FilmExtrasSection(item: item, service: service),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Nerede izlenir'), findsNothing);
      expect(find.text('Kaynak: JustWatch'), findsNothing);
      expect(find.text('Fragmanı izle'), findsNothing);
    });

    test('/3/search/tv?language=tr-TR ile dizi arar ve ContentType.tv döner',
        () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/3/search/tv');
        expect(request.url.queryParameters['language'], 'tr-TR');
        expect(request.url.queryParameters['query'], 'Breaking Bad');
        return jsonResponse({
          'results': [
            {
              'id': 1396,
              'name': 'Breaking Bad',
              'original_name': 'Breaking Bad',
              'first_air_date': '2008-01-20',
              'vote_average': 8.9,
              'genre_ids': [18, 80],
              'overview': 'Kimya öğretmeni Walter White hikâyesi.',
              'poster_path': '/bb.jpg',
              'backdrop_path': '/bb_bg.jpg',
            },
          ],
        });
      });

      final service = TmdbService.tv(client: client, token: 'kisa_anahtar');
      final results = await service.search('Breaking Bad');

      final tv = results.single;
      expect(tv.id, 'tmdb_tv_1396');
      expect(tv.type, ContentType.tv);
      expect(tv.type.unit, 'bölüm');
      expect(tv.title, 'Breaking Bad');
      expect(tv.year, 2008);
      expect(tv.rating, 8.9);
      expect(tv.genres, ['Dram', 'Suç']);
      expect(tv.description, 'Kimya öğretmeni Walter White hikâyesi.');
    });

    test('/3/tv/{id} ile sezon sayısı, toplam bölüm sayısı (length), özet ve türleri getirir',
        () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/3/tv/1396');
        expect(request.url.queryParameters['language'], 'tr-TR');
        return jsonResponse({
          'id': 1396,
          'name': 'Breaking Bad',
          'number_of_seasons': 5,
          'number_of_episodes': 62,
          'vote_average': 8.9,
          'overview': 'Kanser teşhisi konulan bir kimya öğretmeni.',
          'genres': [
            {'id': 18, 'name': 'Dram'},
            {'id': 80, 'name': 'Suç'},
          ],
          'created_by': [
            {'name': 'Vince Gilligan'},
          ],
        });
      });

      const base = ContentItem(
        id: 'tmdb_tv_1396',
        type: ContentType.tv,
        title: 'Breaking Bad',
        year: 2008,
        rating: 8.5,
        genres: ['Dizi'],
        description: 'Kısa açıklama',
        meta: '',
        artColors: [Color(0xFF000000), Color(0xFFFFFFFF)],
      );

      final detailed = await TmdbService.tv(client: client, token: 'kisa_anahtar')
          .getDetails(base);

      expect(detailed.meta, '5 sezon');
      expect(detailed.length, 62);
      expect(detailed.lengthLabel, '62 bölüm');
      expect(detailed.progressLabel(12 / 24), '31 / 62 bölüm');
      expect(detailed.copyWith(length: 24).progressLabel(0.5), '12 / 24 bölüm');
      expect(detailed.description, 'Kanser teşhisi konulan bir kimya öğretmeni.');
      expect(detailed.genres, ['Dram', 'Suç']);
      expect(detailed.creator, 'Vince Gilligan');
    });

    test('/3/tv/{id}/watch/providers ile dizi TR platformlarını getirir',
        () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/3/tv/1396/watch/providers');
        return jsonResponse({
          'results': {
            'TR': {
              'flatrate': [
                {
                  'provider_id': 8,
                  'provider_name': 'Netflix',
                  'logo_path': '/netflix.jpg',
                },
              ],
            },
          },
        });
      });

      const tv = ContentItem(
        id: 'tmdb_tv_1396',
        type: ContentType.tv,
        title: 'Breaking Bad',
        year: 2008,
        rating: 8.9,
        genres: ['Dram'],
        description: 'Özet',
        meta: '5 sezon',
        length: 62,
        artColors: [Color(0xFF000000), Color(0xFFFFFFFF)],
      );

      final providers = await TmdbService.tv(client: client, token: 'kisa_anahtar')
          .getWatchProviders(tv);

      expect(providers.single.name, 'Netflix');
    });

    testWidgets(
        'TvDetailsSection sezon, bölüm, tür, özet, 12 / 24 bölüm ilerlemesi ve TR platformlarını gösterir',
        (WidgetTester tester) async {
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/watch/providers')) {
          return jsonResponse({
            'results': {
              'TR': {
                'flatrate': [
                  {'provider_id': 8, 'provider_name': 'Netflix'},
                ],
              },
            },
          });
        }
        return jsonResponse({});
      });

      final service = TmdbService.tv(client: client, token: 'kisa_anahtar');
      const tvItem = ContentItem(
        id: 'tmdb_tv_99',
        type: ContentType.tv,
        title: 'Kuzey İstasyonu',
        year: 2024,
        rating: 8.5,
        genres: ['Dram', 'Bilim kurgu'],
        description: 'Buzulların altındaki araştırma istasyonu.',
        meta: '3 sezon',
        length: 24,
        artColors: [Color(0xFF000000), Color(0xFFFFFFFF)],
      );

      LibraryStore.instance.add(tvItem);
      LibraryStore.instance.setProgress(tvItem, 0.5);

      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: TvDetailsSection(item: tvItem, service: service),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('3 sezon'), findsOneWidget);
      expect(find.text('24 bölüm'), findsOneWidget);
      expect(find.text('12 / 24 bölüm'), findsOneWidget);
      expect(find.text('Dram'), findsOneWidget);
      expect(find.text('Bilim kurgu'), findsOneWidget);
      expect(
        find.text('Buzulların altındaki araştırma istasyonu.'),
        findsOneWidget,
      );
      expect(find.text('Nerede izlenir'), findsOneWidget);
      expect(find.text('Kaynak: JustWatch'), findsOneWidget);
      expect(find.text('Netflix'), findsOneWidget);
    });

    testWidgets(
        'Ara ekranında dizi aranır, Detay açılır ve Kütüphanem ekranına eklenir',
        (WidgetTester tester) async {
      usePhoneScreen(tester);
      await tester.pumpWidget(const ArsivApp());
      await tester.pumpAndSettle();

      // Ara ekranına geç ve "Diziler" çipini seç
      await tester.tap(find.text('Ara'));
      await tester.pumpAndSettle();
      expect(find.text('Diziler'), findsWidgets);
      await tester.tap(find.text('Diziler').last);
      await tester.pumpAndSettle();

      // Dizi adıyla arama yap (DİZ-1)
      await tester.enterText(find.byType(TextField), 'Kuzey');
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(find.text('Kuzey İstasyonu'), findsOneWidget);

      // Dizi kartına dokunup Detay ekranını aç (DİZ-2)
      await tester.tap(find.text('Kuzey İstasyonu'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Kütüphaneme Ekle'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(TvDetailsSection));
      await tester.pumpAndSettle();
      expect(find.text('3 sezon'), findsOneWidget);
      expect(find.text('24 bölüm'), findsOneWidget);
      expect(
        find.textContaining('Buzulların altındaki araştırma istasyonunda'),
        findsOneWidget,
      );

      // Kütüphaneye ekle ve ilerlemeyi %50 (12 / 24 bölüm) yap (DİZ-4)
      await tester.ensureVisible(find.text('Kütüphaneme Ekle'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kütüphaneme Ekle'));
      await tester.pumpAndSettle();
      expect(find.text('Kütüphanende'), findsOneWidget);

      LibraryStore.instance.setProgress(SampleData.tvSeries.first, 0.5);
      await tester.pumpAndSettle();
      expect(find.text('12 / 24 bölüm'), findsOneWidget);

      // Geri dönüp Kütüphanem ve İstatistik ekranlarını kontrol et (DİZ-5)
      Navigator.of(tester.element(find.byType(TvDetailsSection))).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kütüphanem').last);
      await tester.pumpAndSettle();
      expect(find.text('Dizi · 12 / 24 bölüm'), findsOneWidget);
    });
  });

  group('RawgService', () {
    test('sonuçları ContentItem modeline çevirir', () async {
      final client = MockClient((request) async {
        expect(request.url.queryParameters['tags'], 'horror');
        expect(request.url.queryParameters['key'], 'k');
        return jsonResponse({
          'results': [
            {
              'id': 7,
              'name': 'Karanlık Koridor',
              'released': '2023-02-14',
              'rating': 4.2,
              'background_image': 'https://media.rawg.io/x.jpg',
              'genres': [
                {'name': 'Action', 'slug': 'action'},
              ],
              'parent_platforms': [
                {
                  'platform': {'name': 'PC'},
                },
                {
                  'platform': {'name': 'PlayStation'},
                },
              ],
            },
          ],
        });
      });

      final games = await RawgService(client: client, apiKey: 'k')
          .getByGenre(GenreMap.match('korku')!);

      final game = games.single;
      expect(game.type, ContentType.game);
      expect(game.year, 2023);
      expect(game.rating, closeTo(8.4, 0.001));
      expect(game.genres, ['Aksiyon']);
      expect(game.meta, 'PC · PlayStation');
      expect(game.imageUrl, 'https://media.rawg.io/x.jpg');
    });

    test('getPopular sayfa numarasını page parametresiyle gönderir', () async {
      final client = MockClient((request) async {
        expect(request.url.queryParameters['page'], '3');
        return jsonResponse({'results': []});
      });
      final games =
          await RawgService(client: client, apiKey: 'k').getPopular(page: 3);
      expect(games, isEmpty);
    });

    test('son sayfadan sonrası (404) boş liste döner', () async {
      final client = MockClient(
          (_) async => http.Response('{"detail":"Invalid page."}', 404));
      final games =
          await RawgService(client: client, apiKey: 'k').getPopular(page: 50);
      expect(games, isEmpty);
    });

    test('getDetails description_raw, playtime ve geliştiriciyi ekler',
        () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/api/games/7');
        expect(request.url.queryParameters['key'], 'k');
        return jsonResponse({
          'id': 7,
          'name': 'Karanlık Koridor',
          'description_raw': 'Terk edilmiş bir hastanede geçen korku oyunu.'
              '\n\n\n\nKaranlıkta hayatta kal.\n\nEspañol\nUn juego de terror.',
          'playtime': 12,
          'developers': [
            {'name': 'Gece Stüdyo'},
            {'name': 'Ayna Games'},
            {'name': 'Üçüncü Ekip'},
          ],
        });
      });

      final base = ContentItem(
        id: 'rawg_7',
        type: ContentType.game,
        title: 'Karanlık Koridor',
        year: 2023,
        rating: 8.4,
        genres: const ['Aksiyon'],
        description: 'Aksiyon türünde bir oyun.',
        meta: 'PC',
        artColors: const [Color(0xFF000000), Color(0xFFFFFFFF)],
      );

      final detail =
          await RawgService(client: client, apiKey: 'k').getDetails(base);

      expect(detail.description,
          'Terk edilmiş bir hastanede geçen korku oyunu.\n\nKaranlıkta hayatta kal.');
      expect(detail.length, 12);
      expect(detail.lengthLabel, '12 saat');
      expect(detail.creator, 'Gece Stüdyo, Ayna Games');
      // Listeden gelen alanlar korunur.
      expect(detail.title, 'Karanlık Koridor');
      expect(detail.year, 2023);
      expect(detail.meta, 'PC');
    });

    test('getDetails boş alanlarda eski bilgiyi korur', () async {
      final client = MockClient((_) async => jsonResponse({
            'id': 7,
            'description_raw': '',
            'playtime': 0,
            'developers': [],
          }));
      final base = ContentItem(
        id: 'rawg_7',
        type: ContentType.game,
        title: 'X',
        year: 0,
        rating: 0,
        genres: const ['Oyun'],
        description: 'Liste açıklaması',
        meta: '',
        artColors: const [Color(0xFF000000), Color(0xFFFFFFFF)],
      );
      final detail =
          await RawgService(client: client, apiKey: 'k').getDetails(base);
      expect(detail.description, 'Liste açıklaması');
      expect(detail.length, isNull);
      expect(detail.creator, isNull);
    });

    test('getDetails örnek veride istek göndermeden öğeyi döndürür',
        () async {
      var requests = 0;
      final client = MockClient((_) async {
        requests++;
        return jsonResponse({});
      });
      final sample = SampleData.games.first;
      final detail =
          await RawgService(client: client, apiKey: 'k').getDetails(sample);
      expect(requests, 0);
      expect(detail, same(sample));
    });

    test('örnek oyunların açıklaması tek satırdan uzundur', () {
      for (final game in SampleData.games) {
        expect(game.description, contains('\n\n'), reason: game.title);
        expect(game.creator, isNotNull, reason: game.title);
        expect(game.lengthLabel, isNotNull, reason: game.title);
      }
    });

    test('ilk sayfadaki 404 hatası yutulmaz', () async {
      final client =
          MockClient((_) async => http.Response('{"detail":"x"}', 404));
      expect(
        RawgService(client: client, apiKey: 'k').getPopular(),
        throwsA(isA<ContentServiceException>()
            .having((e) => e.statusCode, 'statusCode', 404)),
      );
    });
  });
}
