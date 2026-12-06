import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arsiv_app/core/theme/app_theme.dart';
import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/models/library_entry.dart';
import 'package:arsiv_app/widgets/stats/gaming_card.dart';

ContentItem game(String id, {int? hours, String platforms = ''}) => ContentItem(
      id: id,
      type: ContentType.game,
      title: id,
      year: 2020,
      rating: 8,
      genres: const [],
      description: '',
      meta: platforms,
      length: hours,
      artColors: const [Colors.black, Colors.white],
    );

const film = ContentItem(
  id: 'film',
  type: ContentType.film,
  title: 'Film',
  year: 2020,
  rating: 8,
  genres: [],
  description: '',
  meta: 'PC', // filmin meta'sı platform sayılmamalı
  length: 120,
  artColors: [Colors.black, Colors.white],
);

LibraryEntry entry(
  ContentItem item, {
  LibraryStatus status = LibraryStatus.planned,
  double progress = 0,
}) =>
    LibraryEntry(item: item, status: status, progress: progress);

Future<void> pumpCard(WidgetTester tester, List<LibraryEntry> entries) =>
    tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(
        body: SingleChildScrollView(child: GamingCard(entries: entries)),
      ),
    ));

void main() {
  group('GamingStats.hoursFor', () {
    test('tamamlanan oyunun süresinin tamamı sayılır', () {
      final e = entry(game('a', hours: 40), status: LibraryStatus.done);
      expect(GamingStats.hoursFor(e), 40);
    });

    test('devam eden ve yarım kalan oyunda süre × ilerleme', () {
      expect(
          GamingStats.hoursFor(entry(game('a', hours: 40),
              status: LibraryStatus.inProgress, progress: 0.25)),
          10);
      expect(
          GamingStats.hoursFor(entry(game('a', hours: 20),
              status: LibraryStatus.dropped, progress: 0.5)),
          10);
    });

    test('izlenecek oyun 0 saat, süresi bilinmeyen oynanmış oyun null', () {
      expect(GamingStats.hoursFor(entry(game('a', hours: 40))), 0);
      expect(GamingStats.hoursFor(entry(game('a'))), 0);
      expect(
          GamingStats.hoursFor(
              entry(game('a'), status: LibraryStatus.done)),
          isNull);
    });

    test('ilerleme 0–1 dışına taşmaz', () {
      expect(
          GamingStats.hoursFor(entry(game('a', hours: 10),
              status: LibraryStatus.inProgress, progress: 1.7)),
          10);
    });
  });

  group('GamingStats.platformsOf', () {
    test('meta bölünür, RAWG adları kısaltılır, tekrar atılır', () {
      expect(GamingStats.platformsOf('PC · PlayStation · Xbox'),
          ['PC', 'PlayStation', 'Xbox']);
      expect(GamingStats.platformsOf('Apple Macintosh · PC · PC'),
          ['macOS', 'PC']);
      expect(GamingStats.platformsOf(''), isEmpty);
    });
  });

  group('GamingStats.from', () {
    test('yalnızca oyunları sayar; toplam saat ve platformlar', () {
      final stats = GamingStats.from([
        entry(game('a', hours: 40, platforms: 'PC · PlayStation'),
            status: LibraryStatus.done),
        entry(game('b', hours: 20, platforms: 'PC'),
            status: LibraryStatus.inProgress, progress: 0.5),
        entry(game('c', platforms: 'Switch'), status: LibraryStatus.done),
        entry(game('d', hours: 100, platforms: 'Xbox')), // izlenecek
        entry(film, status: LibraryStatus.done),
      ]);

      expect(stats.gameCount, 4);
      expect(stats.doneCount, 2);
      expect(stats.totalHours, 50);
      expect(stats.unknownLengthCount, 1);
      expect(stats.platforms, const [
        PlatformCount('PC', 2),
        PlatformCount('PlayStation', 1),
        PlatformCount('Switch', 1),
        PlatformCount('Xbox', 1),
      ]);
    });

    test('boş liste ve oyunsuz liste boş sayılır', () {
      expect(GamingStats.from(const []).isEmpty, isTrue);
      expect(
          GamingStats.from([entry(film, status: LibraryStatus.done)]).isEmpty,
          isTrue);
    });

    test('ilk 5 platformdan sonrası "Diğer"de toplanır', () {
      final stats = GamingStats.from([
        for (final (i, p) in ['A', 'B', 'C', 'D', 'E', 'F', 'G'].indexed)
          entry(game('g$i', platforms: p)),
      ]);
      final top = stats.topPlatforms();
      expect(top.length, 6);
      expect(top.last, const PlatformCount('Diğer', 2));
    });
  });

  test('formatHours', () {
    expect(GamingStats.formatHours(0), '0 saat');
    expect(GamingStats.formatHours(7.3), '7.5 saat');
    expect(GamingStats.formatHours(4), '4 saat');
    expect(GamingStats.formatHours(42.4), '42 saat');
  });

  group('GamingCard', () {
    testWidgets('toplam saat, oyun sayısı, platformlar ve RAWG kaynağı',
        (tester) async {
      await pumpCard(tester, [
        entry(game('a', hours: 40, platforms: 'PC · PlayStation'),
            status: LibraryStatus.done),
        entry(game('b', hours: 20, platforms: 'PC'),
            status: LibraryStatus.inProgress, progress: 0.5),
        entry(game('c', platforms: 'Switch'), status: LibraryStatus.done),
      ]);

      expect(find.text('50 saat'), findsOneWidget);
      expect(find.text('3 oyun · 2 bitti'), findsOneWidget);
      expect(find.byKey(const Key('gaming-unknown-length')), findsOneWidget);
      expect(find.text('PC'), findsOneWidget);
      expect(find.text('2 oyun'), findsOneWidget);
      expect(find.text('Switch'), findsOneWidget);
      expect(find.byKey(const Key('gaming-rawg-attribution')), findsOneWidget);
      expect(find.textContaining('RAWG (rawg.io)'), findsOneWidget);
    });

    testWidgets('oyun yoksa boş durum ve yine RAWG kaynağı', (tester) async {
      await pumpCard(tester, [entry(film, status: LibraryStatus.done)]);
      expect(find.byKey(const Key('gaming-card-empty')), findsOneWidget);
      expect(find.byKey(const Key('gaming-total-hours')), findsNothing);
      expect(find.byKey(const Key('gaming-rawg-attribution')), findsOneWidget);
    });

    testWidgets('süresi bilinmeyen yoksa uyarı çıkmaz', (tester) async {
      await pumpCard(tester, [
        entry(game('a', hours: 12, platforms: 'PC'),
            status: LibraryStatus.done),
      ]);
      expect(find.text('12 saat'), findsOneWidget);
      expect(find.byKey(const Key('gaming-unknown-length')), findsNothing);
    });
  });
}
