import 'package:flutter_test/flutter_test.dart';

import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/models/library_entry.dart';
import 'package:arsiv_app/services/sample_data.dart';
import 'package:arsiv_app/services/stats_service.dart';

void main() {
  // Testler 15 Haziran 2026'da çalışıyormuş gibi.
  final now = DateTime(2026, 6, 15, 12);
  final film = SampleData.films.first;
  final film2 = SampleData.films[1];
  final book = SampleData.books.first;
  final game = SampleData.games.first;

  LibraryEntry entry(
    ContentItem item, {
    LibraryStatus status = LibraryStatus.planned,
    int? rating,
    DateTime? added,
    DateTime? completed,
  }) =>
      LibraryEntry(
        item: item,
        status: status,
        userRating: rating,
        addedAt: added ?? DateTime(2026, 6, 1),
        completedAt: completed,
      );

  group('StatsPeriod', () {
    test('ay, yıl ve tümü sınırları', () {
      expect(StatsPeriod.thisMonth.contains(DateTime(2026, 6, 1), now), isTrue);
      expect(StatsPeriod.thisMonth.contains(DateTime(2026, 5, 31), now), isFalse);
      expect(StatsPeriod.thisMonth.contains(DateTime(2025, 6, 10), now), isFalse);
      expect(StatsPeriod.thisYear.contains(DateTime(2026, 1, 1), now), isTrue);
      expect(StatsPeriod.thisYear.contains(DateTime(2025, 12, 31), now), isFalse);
      expect(StatsPeriod.all.contains(DateTime(2001), now), isTrue);
    });

    test('etiketler', () {
      expect(StatsPeriod.values.map((p) => p.label),
          ['Bu ay', 'Bu yıl', 'Tümü']);
    });
  });

  group('StatsService.compute', () {
    test('boş kütüphane: sayılar sıfır, ortalama yok', () {
      final stats = StatsService.compute(const [], now: now);
      expect(stats.isEmpty, isTrue);
      expect(stats.doneCount, 0);
      expect(stats.averageRating, isNull);
      expect(stats.monthlyIsEmpty, isTrue);
      expect(stats.genres, isEmpty);
      for (final type in ContentType.values) {
        expect(stats.byType[type]!.total, 0);
      }
    });

    test('türe göre toplam ve biten (ekrandaki kutucuklar)', () {
      final stats = StatsService.compute([
        entry(film, status: LibraryStatus.done, completed: DateTime(2026, 6, 2)),
        entry(film2),
        entry(book, status: LibraryStatus.inProgress),
        entry(game, status: LibraryStatus.done, completed: DateTime(2026, 3, 3)),
      ], now: now);

      expect(stats.byType[ContentType.film]!.total, 2);
      expect(stats.byType[ContentType.film]!.done, 1);
      expect(stats.byType[ContentType.book]!.total, 1);
      expect(stats.byType[ContentType.book]!.done, 0);
      expect(stats.byType[ContentType.game]!.done, 1);
      expect(stats.doneCount, 2);
    });

    test('dönem: biten kayıt tamamlanma tarihine, diğerleri eklenme '
        'tarihine göre sayılır', () {
      final entries = [
        // Geçen yıl eklendi ama bu ay bitti → bu ay.
        entry(film,
            status: LibraryStatus.done,
            added: DateTime(2025, 11, 1),
            completed: DateTime(2026, 6, 10)),
        // Bu yıl Mart'ta eklendi, bitmedi → bu yıl ama bu ay değil.
        entry(book, added: DateTime(2026, 3, 1)),
        // Geçen yıl bitti → yalnızca Tümü.
        entry(game,
            status: LibraryStatus.done,
            added: DateTime(2025, 1, 1),
            completed: DateTime(2025, 2, 1)),
      ];

      expect(
          StatsService.compute(entries, period: StatsPeriod.thisMonth, now: now)
              .entries
              .map((e) => e.item),
          [film]);
      expect(
          StatsService.compute(entries, period: StatsPeriod.thisYear, now: now)
              .entries
              .map((e) => e.item),
          [film, book]);
      expect(
          StatsService.compute(entries, period: StatsPeriod.all, now: now)
              .entries
              .length,
          3);
    });

    test('aylık grafik: Tümü son 6 ay, Bu yıl Ocak’tan bu yana, Bu ay tek ay',
        () {
      final entries = [
        entry(film, status: LibraryStatus.done, completed: DateTime(2026, 6, 1)),
        entry(film2, status: LibraryStatus.done, completed: DateTime(2026, 6, 9)),
        entry(book, status: LibraryStatus.done, completed: DateTime(2026, 2, 1)),
        entry(game, status: LibraryStatus.done, completed: DateTime(2025, 12, 1)),
      ];

      final all = StatsService.compute(entries, now: now).monthly;
      expect(all.map((m) => m.month), [1, 2, 3, 4, 5, 6]);
      expect(all.map((m) => m.count), [0, 1, 0, 0, 0, 2]);

      final year = StatsService.compute(entries,
              period: StatsPeriod.thisYear, now: now)
          .monthly;
      expect(year.length, 6);
      expect(year.first.month, 1);

      final month = StatsService.compute(entries,
              period: StatsPeriod.thisMonth, now: now)
          .monthly;
      expect(month.map((m) => (m.year, m.month, m.count)), [(2026, 6, 2)]);
    });

    test('Tümü, yıl başında geçen yılın aylarına taşar', () {
      final months =
          StatsService.monthsFor(StatsPeriod.all, DateTime(2026, 2, 10));
      expect(months.map((m) => '${m.year}-${m.month}'),
          ['2025-9', '2025-10', '2025-11', '2025-12', '2026-1', '2026-2']);
    });

    test('favori türler çoktan aza; ilk 4’ten sonrası "Diğer"', () {
      ContentItem withGenres(String id, List<String> genres) => ContentItem(
            id: id,
            type: ContentType.film,
            title: id,
            year: 2026,
            rating: 0,
            genres: genres,
            description: '',
            meta: '',
            artColors: film.artColors,
          );

      final stats = StatsService.compute([
        entry(withGenres('a', ['Dram', 'Macera'])),
        entry(withGenres('b', ['Dram', 'Komedi'])),
        entry(withGenres('c', ['Dram', 'Korku', 'Gizem', 'Bilim kurgu'])),
      ], now: now);

      expect(stats.genres.first.name, 'Dram');
      expect(stats.genres.first.count, 3);

      final top = stats.topGenres(4);
      expect(top.length, 5);
      expect(top.last.name, 'Diğer');
      expect(top.fold<int>(0, (s, g) => s + g.count),
          stats.genres.fold<int>(0, (s, g) => s + g.count));
    });

    test('puan dağılımı ve ortalama puan', () {
      final stats = StatsService.compute([
        entry(film, rating: 8),
        entry(film2, rating: 10),
        entry(book, rating: 8),
        entry(game), // puansız: sayılmaz
      ], now: now);

      expect(stats.ratingCounts.length, 10);
      expect(stats.ratingCounts[7], 2); // 8 puan
      expect(stats.ratingCounts[9], 1); // 10 puan
      expect(stats.ratedCount, 3);
      expect(stats.averageRating, closeTo(8.67, 0.01));
    });

    test('aralık dışı puan sayılmaz', () {
      final stats = StatsService.compute([
        entry(film, rating: 0),
        entry(film2, rating: 11),
        entry(book, rating: 5),
      ], now: now);
      expect(stats.ratedCount, 1);
      expect(stats.averageRating, 5);
    });

    test('puan dağılımı da seçilen döneme göre', () {
      final stats = StatsService.compute([
        entry(film, rating: 9, added: DateTime(2026, 6, 3)),
        entry(book, rating: 3, added: DateTime(2025, 6, 3)),
      ], period: StatsPeriod.thisYear, now: now);
      expect(stats.ratedCount, 1);
      expect(stats.averageRating, 9);
    });
  });
}
