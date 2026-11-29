import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:arsiv_app/core/theme/app_theme.dart';
import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/services/rawg_service.dart';
import 'package:arsiv_app/services/sample_data.dart';
import 'package:arsiv_app/widgets/game_showcase.dart';

http.Response jsonResponse(Object body) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), 200);

const _game = ContentItem(
  id: 'rawg_7',
  type: ContentType.game,
  title: 'Karanlık Koridor',
  year: 2023,
  rating: 8.4,
  genres: ['Aksiyon'],
  description: 'Aksiyon türünde bir oyun.',
  meta: 'PC · PlayStation · Switch',
  artColors: [Color(0xFF000000), Color(0xFFFFFFFF)],
);

/// Galeri ve seri isteklerine sahte yanıt veren istemci.
MockClient rawgClient({
  List<String> screenshots = const [],
  List<Map<String, dynamic>> series = const [],
}) =>
    MockClient((request) async {
      final path = request.url.path;
      if (path == '/api/games/7/screenshots') {
        return jsonResponse({
          'results': [
            for (final (i, url) in screenshots.indexed)
              {'id': i, 'image': url, 'is_deleted': false},
          ],
        });
      }
      if (path == '/api/games/7/game-series') {
        return jsonResponse({'results': series});
      }
      return http.Response('{}', 404);
    });

Widget host(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

void main() {
  group('RawgService oyun vitrini', () {
    test('getScreenshots görsel adreslerini döndürür, silinenleri atlar',
        () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/api/games/7/screenshots');
        expect(request.url.queryParameters['key'], 'k');
        return jsonResponse({
          'results': [
            {'id': 1, 'image': 'https://media.rawg.io/s1.jpg'},
            {'id': 2, 'image': 'https://media.rawg.io/s2.jpg', 'is_deleted': true},
            {'id': 3, 'image': 'https://media.rawg.io/s3.jpg'},
          ],
        });
      });
      final urls =
          await RawgService(client: client, apiKey: 'k').getScreenshots(_game);
      expect(urls, [
        'https://media.rawg.io/s1.jpg',
        'https://media.rawg.io/s3.jpg',
      ]);
    });

    test('getGameSeries serideki oyunları ContentItem olarak döndürür',
        () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/api/games/7/game-series');
        return jsonResponse({
          'results': [
            {'id': 8, 'name': 'Karanlık Koridor 2', 'released': '2025-01-01'},
            {'id': 7, 'name': 'Karanlık Koridor'},
            {'id': 6, 'name': 'Karanlık Koridor: Başlangıç'},
          ],
        });
      });
      final games =
          await RawgService(client: client, apiKey: 'k').getGameSeries(_game);
      expect(games.map((g) => g.id), ['rawg_8', 'rawg_6']);
      expect(games.first.type, ContentType.game);
      expect(games.first.year, 2025);
    });

    test('seri yoksa boş liste döner', () async {
      final client = MockClient((_) async => jsonResponse({'results': []}));
      final games =
          await RawgService(client: client, apiKey: 'k').getGameSeries(_game);
      expect(games, isEmpty);
    });

    test('örnek veride istek atmadan boş döner', () async {
      final client = MockClient((_) async => fail('istek atılmamalı'));
      final service = RawgService(client: client, apiKey: 'k');
      final sample = SampleData.games.first;
      expect(await service.getScreenshots(sample), isEmpty);
      expect(await service.getGameSeries(sample), isEmpty);
    });

    test('platformNames kısa ve tekrarsız adlar üretir', () {
      final names = RawgService.platformNames({
        'parent_platforms': [
          {'platform': {'name': 'PC'}},
          {'platform': {'name': 'PlayStation'}},
          {'platform': {'name': 'Nintendo'}},
          {'platform': {'name': 'Apple Macintosh'}},
        ],
        'platforms': [
          {'platform': {'name': 'PC'}},
          {'platform': {'name': 'PlayStation 5'}},
          {'platform': {'name': 'Nintendo Switch'}},
          {'platform': {'name': 'macOS'}},
        ],
      });
      expect(names, ['PC', 'PlayStation', 'Switch', 'macOS']);
    });

    test('getDetails tüm platformları meta alanına yazar', () async {
      final client = MockClient((_) async => jsonResponse({
            'id': 7,
            'parent_platforms': [
              {'platform': {'name': 'PC'}},
              {'platform': {'name': 'PlayStation'}},
              {'platform': {'name': 'Xbox'}},
              {'platform': {'name': 'Nintendo'}},
            ],
            'platforms': [
              {'platform': {'name': 'Nintendo Switch'}},
            ],
          }));
      final detail = await RawgService(client: client, apiKey: 'k')
          .getDetails(_game.copyWith(meta: 'PC'));
      expect(detail.meta, 'PC · PlayStation · Xbox · Switch');
    });
  });

  group('GameShowcase', () {
    testWidgets('platform çipleri, galeri ve "Aynı seriden" görünür',
        (tester) async {
      final service = RawgService(
        apiKey: 'k',
        client: rawgClient(
          screenshots: ['https://media.rawg.io/a.jpg', 'https://media.rawg.io/b.jpg'],
          series: [
            {'id': 8, 'name': 'Karanlık Koridor 2'},
          ],
        ),
      );
      await tester.pumpWidget(
          host(GameShowcase(item: _game, service: service)));
      await tester.pumpAndSettle();

      expect(find.text('Platformlar'), findsOneWidget);
      expect(find.widgetWithText(Chip, 'PC'), findsOneWidget);
      expect(find.widgetWithText(Chip, 'PlayStation'), findsOneWidget);
      expect(find.widgetWithText(Chip, 'Switch'), findsOneWidget);

      expect(find.text('Ekran görüntüleri (2)'), findsOneWidget);
      expect(find.byKey(const Key('screenshot-gallery')), findsOneWidget);

      expect(find.text('Aynı seriden'), findsOneWidget);
      expect(find.text('Karanlık Koridor 2'), findsOneWidget);
    });

    testWidgets('görüntüye dokununca tam ekran açılır ve kapanır',
        (tester) async {
      final service = RawgService(
        apiKey: 'k',
        client: rawgClient(screenshots: [
          'https://media.rawg.io/a.jpg',
          'https://media.rawg.io/b.jpg',
        ]),
      );
      await tester.pumpWidget(
          host(GameShowcase(item: _game, service: service)));
      await tester.pumpAndSettle();

      await tester.tap(find.descendant(
        of: find.byKey(const Key('screenshot-gallery')),
        matching: find.byType(GestureDetector),
      ).at(1));
      await tester.pumpAndSettle();

      expect(find.byType(ScreenshotViewer), findsOneWidget);
      expect(find.text('2 / 2'), findsOneWidget);

      await tester.tap(find.byTooltip('Kapat'));
      await tester.pumpAndSettle();
      expect(find.byType(ScreenshotViewer), findsNothing);
    });

    testWidgets('seri ve görüntü yoksa bu bölümler hiç görünmez',
        (tester) async {
      final service = RawgService(apiKey: 'k', client: rawgClient());
      await tester.pumpWidget(
          host(GameShowcase(item: _game, service: service)));
      await tester.pumpAndSettle();

      expect(find.text('Platformlar'), findsOneWidget);
      expect(find.textContaining('Ekran görüntüleri'), findsNothing);
      expect(find.text('Aynı seriden'), findsNothing);
    });

    testWidgets('servis hata verirse vitrin çökmez', (tester) async {
      final service = RawgService(
        apiKey: 'k',
        client: MockClient((_) async => http.Response('{}', 404)),
      );
      await tester.pumpWidget(
          host(GameShowcase(item: _game, service: service)));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Aynı seriden'), findsNothing);
    });
  });
}
