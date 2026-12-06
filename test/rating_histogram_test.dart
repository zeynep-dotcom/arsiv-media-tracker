import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arsiv_app/core/theme/app_theme.dart';
import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/library_entry.dart';
import 'package:arsiv_app/screens/stats/stats_screen.dart';
import 'package:arsiv_app/services/auth_service.dart';
import 'package:arsiv_app/services/library_store.dart';
import 'package:arsiv_app/services/sample_data.dart';
import 'package:arsiv_app/services/stats_service.dart';
import 'package:arsiv_app/widgets/stats/gaming_card.dart';
import 'package:arsiv_app/widgets/stats/rating_histogram.dart';

Future<void> pumpHistogram(WidgetTester tester, LibraryStats stats) =>
    tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(body: RatingHistogram(stats: stats)),
    ));

void main() {
  final film = SampleData.films.first;
  final book = SampleData.books.first;
  final game = SampleData.games.first;

  LibraryEntry rated(ContentItem item, int? rating) => LibraryEntry(
        item: item,
        status: LibraryStatus.done,
        userRating: rating,
        addedAt: DateTime(2026, 6, 1),
        completedAt: DateTime(2026, 6, 2),
      );

  test('formatAverage', () {
    expect(RatingHistogram.formatAverage(7.84), '7.8');
    expect(RatingHistogram.formatAverage(8), '8');
    expect(RatingHistogram.formatAverage(7.96), '8');
  });

  testWidgets('ortalama, puan sayısı ve 1–10 çubukları', (tester) async {
    final stats = StatsService.compute([
      rated(film, 8),
      rated(book, 8),
      rated(game, 5),
    ]);
    await pumpHistogram(tester, stats);

    expect(find.byKey(const Key('rating-average')), findsOneWidget);
    expect(find.text('7'), findsWidgets); // (8+8+5)/3 = 7.0 → "7"
    expect(find.text('3 puan'), findsOneWidget);
    // Her puan için bir çubuk: 1'den 10'a etiketler.
    for (var score = 1; score <= 10; score++) {
      expect(find.bySemanticsLabel(RegExp('^$score puan: ')), findsOneWidget);
    }
    expect(find.bySemanticsLabel('8 puan: 2 kez'), findsOneWidget);
    expect(find.bySemanticsLabel('5 puan: 1 kez'), findsOneWidget);
    expect(find.bySemanticsLabel('1 puan: 0 kez'), findsOneWidget);
  });

  testWidgets('puan yoksa açıklayıcı boş durum', (tester) async {
    final stats = StatsService.compute([rated(film, null)]);
    await pumpHistogram(tester, stats);
    expect(find.byKey(const Key('rating-histogram-empty')), findsOneWidget);
    expect(find.byKey(const Key('rating-average')), findsNothing);
  });

  group('İstatistik ekranı', () {
    setUp(() {
      LibraryStore.instance.stop();
      AuthService.instance = AuthService(
        auth: MockFirebaseAuth(signedIn: true),
        firestore: FakeFirebaseFirestore(),
      );
    });
    tearDown(LibraryStore.instance.stop);

    testWidgets('puan dağılımı ve oyun kartı ekranda görünür',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 4000);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final store = LibraryStore.instance;
      store.add(film);
      store.setStatus(film, LibraryStatus.done);
      store.rate(film, 9);
      store.add(game);
      store.setStatus(game, LibraryStatus.inProgress);

      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: const Scaffold(body: StatsScreen()),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Puan dağılımı'), findsOneWidget);
      expect(find.byType(RatingHistogram), findsOneWidget);
      expect(find.text('1 puan'), findsOneWidget);
      expect(find.text('Oyunlar'), findsOneWidget);
      expect(find.byType(GamingCard), findsOneWidget);
      expect(find.text('1 oyun · 0 bitti'), findsOneWidget);
    });
  });
}
