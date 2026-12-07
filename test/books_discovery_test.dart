import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:arsiv_app/core/config/genre_map.dart';
import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/models/discovery_request.dart';
import 'package:arsiv_app/models/discovery_result.dart';
import 'package:arsiv_app/services/app_services.dart';
import 'package:arsiv_app/services/content_service.dart';
import 'package:arsiv_app/services/google_books_service.dart';
import 'package:arsiv_app/services/recommendation_service.dart';

http.Response _json(Object body) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), 200);

Map<String, dynamic> _book(String id, String title,
        {List<String>? categories, double? rating, bool cover = true}) =>
    {
      'id': id,
      'volumeInfo': {
        'title': title,
        'categories': ?categories,
        'averageRating': ?rating,
        if (cover) 'imageLinks': {'thumbnail': 'http://books.google.com/$id.jpg'},
      },
    };

Genre _genre(String label) => GenreMap.all.firstWhere((g) => g.label == label);

/// Sorguya göre sabit cevap veren sahte Google Books; gelen sorguları kaydeder.
MockClient _books(Map<String, List<Map<String, dynamic>>> byQuery,
    {List<String>? log}) {
  return MockClient((request) async {
    final q = request.url.queryParameters['q'] ?? '';
    log?.add('$q@${request.url.queryParameters['startIndex']}');
    return _json({'items': byQuery[q] ?? []});
  });
}

void main() {
  group('Google Books tür kanıtı (Hafta 7)', () {
    test('konu filtresinden gelen kitaba GenreMap etiketi yazılır', () async {
      final log = <String>[];
      final client = _books({
        'subject:"war stories"': [
          _book('a', 'Catch-22', categories: ['Fiction'], rating: 4.5),
          _book('b', 'Silahlara Veda'),
        ],
      }, log: log);

      final books = await GoogleBooksService(client: client, apiKey: '')
          .getByGenre(_genre('Savaş'));

      expect(log.first, 'subject:"war stories"@0');
      expect(books.map((b) => b.genres), [
        ['Fiction', 'Savaş'],
        ['Savaş'], // kategorisi yok: "Kitap" yerine yalnızca kanıtlı tür
      ]);
    });

    test('konu boşsa düz kelime aramasında tür koşulsuz eklenmez', () async {
      final client = _books({
        'war stories': [
          _book('a', 'War Paint', categories: ['Cooking']), // başlıkta "war"
          _book('b', 'Under Fire', categories: ['Fiction / War & Military']),
        ],
      });

      final books = await GoogleBooksService(client: client, apiKey: '')
          .getByGenre(_genre('Savaş'));

      expect(books[0].genres, isNot(contains('Savaş')));
      expect(books[1].genres, contains('Savaş')); // kendi kategorisinden
    });

    test('çok kelimeli konu tırnakla, tek kelimeli tırnaksız aranır', () {
      expect(GoogleBooksService.subjectQuery(_genre('Bilim kurgu')),
          'subject:"science fiction"');
      expect(GoogleBooksService.subjectQuery(_genre('Macera')),
          'subject:adventure');
    });

    test('kategoriden tür kanıtı: genel kategoriler etiket üretmez', () {
      expect(GoogleBooksService.categoryLabels(['Action and adventure fiction']),
          contains('Macera'));
      expect(GoogleBooksService.categoryLabels(['Fiction / Science Fiction']),
          contains('Bilim kurgu'));
      expect(GoogleBooksService.categoryLabels(['Fiction', 'Juvenile Fiction']),
          isEmpty);
      expect(GoogleBooksService.categoryLabels(['Science']), isEmpty);
    });

    test('2. sayfa da konu filtresiyle istenir ve etiketlenir', () async {
      final log = <String>[];
      final client = _books({
        'subject:adventure': [_book('a', 'Treasure Island')],
      }, log: log);

      final books = await GoogleBooksService(client: client, apiKey: '')
          .getByGenre(_genre('Macera'), page: 2);

      expect(log, ['subject:adventure@20']);
      expect(books.single.genres, contains('Macera'));
    });
  });

  group('Eksik veri ve hatalar', () {
    test('puan yoksa 0, kapak yoksa null; puan 0-10 ölçeğinde', () async {
      final client = _books({
        'subject:adventure': [
          _book('a', 'Puanlı', rating: 4.0),
          _book('b', 'Puansız ve kapaksız', cover: false),
        ],
      });

      final books = await GoogleBooksService(client: client, apiKey: '')
          .getByGenre(_genre('Macera'));

      expect(books[0].rating, 8.0);
      expect(books[1].rating, 0);
      expect(books[1].imageUrl, isNull);
    });

    test('hiç sonuç yoksa boş liste döner', () async {
      final books = await GoogleBooksService(client: _books({}), apiKey: '')
          .getByGenre(_genre('Savaş'));
      expect(books, isEmpty);
    });

    test('kota hatasında (429) anlaşılır hata fırlatılır', () async {
      final client = MockClient((_) async => http.Response('', 429));
      expect(
        GoogleBooksService(client: client, apiKey: '')
            .getByGenre(_genre('Savaş')),
        throwsA(isA<ContentServiceException>()),
      );
    });

    test('Detay, keşiften gelen tür etiketini korur', () async {
      final client = MockClient((_) async => _json({
            'id': 'a',
            'volumeInfo': {
              'title': 'Catch-22',
              'categories': ['Fiction / General'],
            },
          }));
      const item = ContentItem(
        id: 'gb_a',
        type: ContentType.book,
        title: 'Catch-22',
        year: 1961,
        rating: 0,
        genres: ['Fiction', 'Savaş'],
        description: '',
        meta: '',
        artColors: [],
      );

      final detail = await GoogleBooksService(client: client, apiKey: '')
          .getDetails(item);

      expect(detail.genres, contains('Savaş'));
      expect(detail.id, 'gb_a'); // ekleme doğru kimlikle yapılır
    });
  });

  group('Motorla birlikte: Film → Kitap', () {
    late ContentService original;
    setUp(() => original = AppServices.books);
    tearDown(() => AppServices.books = original);

    const warFilm = ContentItem(
      id: 'tmdb_1',
      type: ContentType.film,
      title: 'Cephe Yolculuğu',
      year: 2024,
      rating: 7.5,
      genres: ['Savaş'],
      description: '',
      meta: '',
      artColors: [Color(0xFF000000), Color(0xFF000000)],
    );

    test('konu filtresinden gelen savaş romanları önerilir', () async {
      AppServices.books = GoogleBooksService(
        apiKey: '',
        client: _books({
          'subject:"war stories"': [
            _book('a', 'Catch-22', rating: 4.5),
            _book('b', 'Silahlara Veda', rating: 4.0),
          ],
        }),
      );

      final result = await RecommendationService.recommendFrom(
        DiscoveryRequest(sourceItem: warFilm, targetType: ContentType.book),
      );

      expect(result.status, DiscoveryStatus.success);
      expect(result.matches.first.item.id, 'gb_a');
      expect(result.matches.first.matchedGenres, contains('Savaş'));
    });

    test('kanıtı olmayan kitaplar önerilmez (uygun eşleşme yok)', () async {
      AppServices.books = GoogleBooksService(
        apiKey: '',
        client: _books({
          'war stories': [_book('a', 'War Paint', categories: ['Cooking'])],
        }),
      );

      final result = await RecommendationService.recommendFrom(
        DiscoveryRequest(sourceItem: warFilm, targetType: ContentType.book),
      );

      expect(result.status, DiscoveryStatus.noMatch);
    });
  });
}