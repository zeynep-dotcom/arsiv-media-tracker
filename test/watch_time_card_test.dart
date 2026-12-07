import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arsiv_app/core/theme/app_theme.dart';
import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/models/library_entry.dart';
import 'package:arsiv_app/screens/stats/stats_screen.dart';
import 'package:arsiv_app/services/library_store.dart';
import 'package:arsiv_app/services/stats_service.dart';
import 'package:arsiv_app/widgets/stats/watch_time_card.dart';

ContentItem _film(
  String id, {
  String title = 'Film',
  int? minutes,
  List<String> genres = const ['Dram'],
}) =>
    ContentItem(
      id: id,
      type: ContentType.film,
      title: title,
      year: 2024,
      rating: 8.0,
      genres: genres,
      description: '',
      meta: '',
      length: minutes,
      artColors: const [Colors.black, Colors.black],
    );

ContentItem _book(String id, {int pages = 300}) => ContentItem(
      id: id,
      type: ContentType.book,
      title: 'Kitap $id',
      year: 2023,
      rating: 8.2,
      genres: const ['Fantastik'],
      description: '',
      meta: '',
      length: pages,
      artColors: const [Colors.black, Colors.black],
    );

ContentItem _game(String id, {int hours = 20}) => ContentItem(
      id: id,
      type: ContentType.game,
      title: 'Oyun $id',
      year: 2024,
      rating: 8.4,
      genres: const ['Macera'],
      description: '',
      meta: 'PC',
      length: hours,
      artColors: const [Colors.black, Colors.black],
    );

LibraryEntry _entry(
  ContentItem item, {
  LibraryStatus status = LibraryStatus.done,
  double progress = 1.0,
  DateTime? addedAt,
  DateTime? completedAt,
}) =>
    LibraryEntry(
      item: item,
      status: status,
      progress: progress,
      addedAt: addedAt ?? DateTime(2026, 6, 1),
      completedAt: completedAt,
    );

void main() {
  group('WatchTimeStats', () {
    test('yalnızca tamamlanan filmlerin süresini toplar, kitap ve oyunu yok sayar',
        () {
      final stats = WatchTimeStats.from([
        _entry(_film('f1', minutes: 120), status: LibraryStatus.done),
        _entry(_film('f2', minutes: 150), status: LibraryStatus.done),
        _entry(
          _film('f3', minutes: 180),
          status: LibraryStatus.inProgress,
          progress: 0.5,
        ),
        _entry(_film('f4', minutes: 90), status: LibraryStatus.planned),
        _entry(_film('f5', minutes: 100), status: LibraryStatus.dropped),
        _entry(_book('b1', pages: 400), status: LibraryStatus.done),
        _entry(_game('g1', hours: 30), status: LibraryStatus.done),
      ]);

      expect(stats.filmDoneCount, 2);
      expect(stats.doneCount, 2);
      expect(stats.filmMinutes, 270);
      expect(stats.totalMinutes, 270);
      expect(stats.totalHours, closeTo(4.5, 1e-9));
      expect(stats.unknownLengthCount, 0);
      expect(stats.isEmpty, isFalse);
    });

    test('süresi bilinmeyen tamamlanan film toplama katılmaz ve ayrıca sayılır',
        () {
      final stats = WatchTimeStats.from([
        _entry(_film('f1', minutes: 120), status: LibraryStatus.done),
        _entry(_film('f2', minutes: null), status: LibraryStatus.done),
        _entry(_film('f3', minutes: 0), status: LibraryStatus.done),
      ]);

      expect(stats.filmDoneCount, 3);
      expect(stats.totalMinutes, 120);
      expect(stats.totalHours, closeTo(2.0, 1e-9));
      expect(stats.unknownLengthCount, 2);
    });

    test('minutesForDuration film ve dizi (bölüm × 45 dk) hesabını doğru yapar',
        () {
      expect(
        WatchTimeStats.minutesForDuration(isTv: false, length: 148),
        148,
      );
      expect(
        WatchTimeStats.minutesForDuration(isTv: true, length: 24),
        24 * WatchTimeStats.defaultEpisodeMinutes,
      );
      expect(
        WatchTimeStats.minutesForDuration(isTv: false, length: null),
        isNull,
      );
      expect(
        WatchTimeStats.minutesForDuration(isTv: true, length: 0),
        isNull,
      );
    });

    test('formatHours saat değerlerini okunaklı biçimlendirir', () {
      expect(WatchTimeStats.formatHours(0), '0 saat');
      expect(WatchTimeStats.formatHours(0.25), '0.3 saat');
      expect(WatchTimeStats.formatHours(2.0), '2 saat');
      expect(WatchTimeStats.formatHours(4.5), '4.5 saat');
      expect(WatchTimeStats.formatHours(12.4), '12 saat');
    });
  });

  group('WatchTimeCard', () {
    Future<void> pumpCard(
      WidgetTester tester,
      List<LibraryEntry> entries,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: WatchTimeCard(entries: entries),
            ),
          ),
        ),
      );
    }

    testWidgets('tamamlanan film/dizi yoksa açıklayıcı boş durum gösterir',
        (tester) async {
      await pumpCard(tester, [
        _entry(_book('b1'), status: LibraryStatus.done),
        _entry(_film('f1', minutes: 120), status: LibraryStatus.planned),
      ]);

      expect(find.byKey(const Key('watch-time-empty')), findsOneWidget);
      expect(find.byKey(const Key('watch-time-total-hours')), findsNothing);
    });

    testWidgets('toplam saat, tamamlanan sayısı ve bilinmeyen süre uyarısı',
        (tester) async {
      await pumpCard(tester, [
        _entry(_film('f1', minutes: 120), status: LibraryStatus.done),
        _entry(_film('f2', minutes: 150), status: LibraryStatus.done),
        _entry(_film('f3', minutes: null), status: LibraryStatus.done),
      ]);

      expect(find.text('4.5 saat'), findsOneWidget);
      expect(find.text('3 film'), findsOneWidget);
      expect(
        find.byKey(const Key('watch-time-unknown-length')),
        findsOneWidget,
      );
    });
  });

  group('StatsScreen dönem seçici ve boş durum', () {
    final fixedNow = DateTime(2026, 6, 15, 12);

    tearDown(() {
      LibraryStore.instance.stop();
    });

    Future<void> loadEntries(List<LibraryEntry> entries) async {
      final firestore = FakeFirebaseFirestore();
      final collection = firestore.collection('users/alikagan-uid/library');
      for (final e in entries) {
        await collection.doc(e.item.id).set(e.toMap());
      }
      await LibraryStore.instance.start('alikagan-uid', collection);
    }

    Future<void> pumpStats(
      WidgetTester tester, {
      StatsPeriod initialPeriod = StatsPeriod.all,
    }) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: StatsScreen(
              initialPeriod: initialPeriod,
              now: fixedNow,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
        'Bu ay / Bu yıl / Tümü seçimi değişince sayılar, grafikler ve izleme süresi güncellenir',
        (tester) async {
      await loadEntries([
        // Bu ay tamamlanan (Haziran 2026) -> 2 saat
        _entry(
          _film('f-bu-ay', minutes: 120, genres: const ['Dram']),
          status: LibraryStatus.done,
          addedAt: DateTime(2026, 6, 1),
          completedAt: DateTime(2026, 6, 10),
        ),
        // Bu yıl ama önceki ay tamamlanan (Mart 2026) -> 3 saat
        _entry(
          _film('f-bu-yil', minutes: 180, genres: const ['Bilim kurgu']),
          status: LibraryStatus.done,
          addedAt: DateTime(2026, 3, 1),
          completedAt: DateTime(2026, 3, 5),
        ),
        // Geçen yıl tamamlanan (2025) -> 4 saat
        _entry(
          _film('f-gecen-yil', minutes: 240, genres: const ['Korku']),
          status: LibraryStatus.done,
          addedAt: DateTime(2025, 4, 1),
          completedAt: DateTime(2025, 4, 10),
        ),
      ]);

      await pumpStats(tester);

      // Dönem seçici üç seçeneği de gösterir.
      expect(find.byKey(const Key('stats-period-selector')), findsOneWidget);
      expect(find.text('Bu ay'), findsOneWidget);
      expect(find.text('Bu yıl'), findsOneWidget);
      expect(find.text('Tümü'), findsOneWidget);

      // Tümü: 3 film, 2 + 3 + 4 = 9 saat.
      expect(find.text('9 saat'), findsOneWidget);
      expect(find.text('3 film'), findsOneWidget);

      // Bu yıl: 2 film, 2 + 3 = 5 saat.
      await tester.tap(find.text('Bu yıl'));
      await tester.pumpAndSettle();
      expect(find.text('5 saat'), findsOneWidget);
      expect(find.text('2 film'), findsOneWidget);

      // Bu ay: 1 film, 2 saat.
      await tester.tap(find.text('Bu ay'));
      await tester.pumpAndSettle();
      expect(find.text('2 saat'), findsOneWidget);
      expect(find.text('1 film'), findsOneWidget);
    });

    testWidgets(
        'seçilen dönemde veri yoksa açıklayıcı boş durum görünür ve çökmez',
        (tester) async {
      await loadEntries([
        // Yalnızca geçen yıldan bir kayıt var.
        _entry(
          _film('f-eski', minutes: 120, genres: const ['Dram']),
          status: LibraryStatus.done,
          addedAt: DateTime(2025, 2, 1),
          completedAt: DateTime(2025, 2, 12),
        ),
      ]);

      await pumpStats(tester);
      expect(find.text('2 saat'), findsOneWidget);

      // "Bu ay" dönemine geçince veri yok; tüm kartlar açıklayıcı boş durum verir.
      await tester.tap(find.text('Bu ay'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('stats-period-empty')), findsOneWidget);
      expect(find.byKey(const Key('monthly-chart-empty')), findsOneWidget);
      expect(find.byKey(const Key('genre-chart-empty')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('watch-time-empty')),
        200,
      );
      expect(find.byKey(const Key('watch-time-empty')), findsOneWidget);
    });
  });
}
