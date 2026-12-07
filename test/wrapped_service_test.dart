// Hafta 8 · Enes: "2026 Özetim" hesapları (WrappedService).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/models/library_entry.dart';
import 'package:arsiv_app/models/wrapped_summary.dart';
import 'package:arsiv_app/services/wrapped_service.dart';

ContentItem _item(
  String title,
  ContentType type, {
  List<String> genres = const [],
  int? length,
}) =>
    ContentItem(
      id: '${type.name}_$title',
      type: type,
      title: title,
      year: 2020,
      rating: 7,
      genres: genres,
      description: '',
      meta: '',
      artColors: const [Colors.black, Colors.white],
      length: length,
    );

LibraryEntry _done(
  ContentItem item, {
  required DateTime at,
  int? rating,
  DateTime? added,
}) =>
    LibraryEntry(
      item: item,
      status: LibraryStatus.done,
      progress: 1,
      userRating: rating,
      addedAt: added ?? at.subtract(const Duration(days: 3)),
      completedAt: at,
    );

void main() {
  final inception = _item('Başlangıç', ContentType.film,
      genres: ['Bilim kurgu', 'Aksiyon'], length: 148);
  final dune = _item('Dune', ContentType.film,
      genres: ['Bilim kurgu', 'Macera'], length: 155);
  final miserables =
      _item('Sefiller', ContentType.book, genres: ['Dram'], length: 1463);
  final witcher = _item('The Witcher 3', ContentType.game,
      genres: ['RPG', 'Macera'], length: 43);
  final hades =
      _item('Hades', ContentType.game, genres: ['Aksiyon'], length: 22);

  /// 2025 ve 2026'ya yayılmış örnek kütüphane.
  List<LibraryEntry> library() => [
        _done(inception, at: DateTime(2026, 3, 10), rating: 9),
        _done(dune, at: DateTime(2026, 3, 20), rating: 8),
        _done(miserables, at: DateTime(2026, 8, 2), rating: 7),
        _done(witcher, at: DateTime(2026, 11, 5), rating: 10),
        _done(hades, at: DateTime(2025, 12, 30), rating: 9),
        // Tamamlanmamışlar hiçbir yılda sayılmaz.
        LibraryEntry(
          item: _item('Elden Ring', ContentType.game,
              genres: ['RPG'], length: 60),
          status: LibraryStatus.inProgress,
          progress: 0.5,
          addedAt: DateTime(2026, 4, 1),
        ),
        LibraryEntry(
          item: _item('Simyacı', ContentType.book, genres: ['Dram'], length: 188),
          addedAt: DateTime(2026, 5, 1),
        ),
      ];

  group('Yıl süzgeci', () {
    test('2026 yalnızca o yıl tamamlananları sayar', () {
      final s = WrappedService.compute(library(), year: 2026);
      expect(s.year, 2026);
      expect(s.totalCompleted, 4);
      expect(s.hasEnoughData, isTrue);
    });

    test('aynı kütüphaneyle 2025 özeti farklı çıkar', () {
      final s = WrappedService.compute(library(), year: 2025);
      expect(s.totalCompleted, 1);
      expect(s.byType[ContentType.game], 1);
      expect(s.topRated?.item.title, 'Hades');
      expect(s.busiestMonth, 12);
      expect(s.hasEnoughData, isFalse);
    });

    test('bir içerik daha tamamlanınca sayı değişir', () {
      final lib = library();
      final before = WrappedService.compute(lib, year: 2026).totalCompleted;
      final elden = lib.firstWhere((e) => e.item.title == 'Elden Ring');
      elden
        ..status = LibraryStatus.done
        ..completedAt = DateTime(2026, 12, 1);
      expect(WrappedService.compute(lib, year: 2026).totalCompleted, before + 1);
    });

    test('31 Aralık 23:59 o yıla, 1 Ocak 00:00 sonraki yıla sayılır', () {
      final lib = [
        _done(inception, at: DateTime(2026, 12, 31, 23, 59)),
        _done(dune, at: DateTime(2027, 1, 1)),
      ];
      expect(WrappedService.compute(lib, year: 2026).totalCompleted, 1);
      expect(WrappedService.compute(lib, year: 2027).totalCompleted, 1);
    });

    test('tamamlanma tarihi olmayan eski kayıt eklenme tarihine göre sayılır',
        () {
      final old = LibraryEntry(
        item: dune,
        status: LibraryStatus.done,
        addedAt: DateTime(2026, 2, 3),
      );
      final s = WrappedService.compute([old], year: 2026);
      expect(s.totalCompleted, 1);
      expect(s.busiestMonth, 2);
    });

    test('availableYears yeniden eskiye, yalnızca tamamlanan yıllar', () {
      expect(WrappedService.availableYears(library()), [2026, 2025]);
      expect(WrappedService.availableYears(const []), isEmpty);
    });
  });

  group('Alan dağılımı', () {
    test('her alan bulunur, tamamlanmayan alan 0', () {
      final s = WrappedService.compute(library(), year: 2026);
      expect(s.byType[ContentType.film], 2);
      expect(s.byType[ContentType.book], 1);
      expect(s.byType[ContentType.game], 1);
      expect(s.byType.keys.toSet(), ContentType.values.toSet());
      expect(s.byType.values.fold<int>(0, (a, b) => a + b), s.totalCompleted);
    });
  });

  group('En sevilen tür', () {
    test('en sık geçen tür ve sayısı', () {
      final s = WrappedService.compute(library(), year: 2026);
      // Bilim kurgu 2, Macera 2 → eşitlikte alfabetik: Bilim kurgu.
      expect(s.topGenre, 'Bilim kurgu');
      expect(s.topGenreCount, 2);
    });

    test('eşitlikte alfabetik ilk tür seçilir', () {
      final lib = [
        _done(_item('A', ContentType.film, genres: ['Gerilim']),
            at: DateTime(2026, 1, 1)),
        _done(_item('B', ContentType.film, genres: ['Dram']),
            at: DateTime(2026, 1, 2)),
      ];
      expect(WrappedService.compute(lib, year: 2026).topGenre, 'Dram');
    });

    test('"Oyun" gibi alan adı yer tutucusu tür sayılmaz', () {
      final lib = [
        _done(_item('X', ContentType.game, genres: ['Oyun']),
            at: DateTime(2026, 1, 1)),
        _done(_item('Y', ContentType.game, genres: ['Oyun']),
            at: DateTime(2026, 1, 2)),
        _done(_item('Z', ContentType.game, genres: ['Bulmaca']),
            at: DateTime(2026, 1, 3)),
      ];
      final s = WrappedService.compute(lib, year: 2026);
      expect(s.topGenre, 'Bulmaca');
      expect(s.topGenreCount, 1);
    });

    test('hiç tür yoksa null', () {
      final lib = [_done(_item('X', ContentType.film), at: DateTime(2026, 1, 1))];
      final s = WrappedService.compute(lib, year: 2026);
      expect(s.topGenre, isNull);
      expect(s.topGenreCount, 0);
    });
  });

  group('En iyi içerik', () {
    test('en yüksek kullanıcı puanı', () {
      final s = WrappedService.compute(library(), year: 2026);
      expect(s.topRated?.item.title, 'The Witcher 3');
      expect(s.topRated?.userRating, 10);
    });

    test('eşit puanda daha yeni tamamlanan, sonra başlık', () {
      final lib = [
        _done(inception, at: DateTime(2026, 3, 1), rating: 9),
        _done(dune, at: DateTime(2026, 5, 1), rating: 9),
      ];
      expect(WrappedService.compute(lib, year: 2026).topRated?.item.title,
          'Dune');

      final sameDay = [
        _done(dune, at: DateTime(2026, 5, 1), rating: 9),
        _done(inception, at: DateTime(2026, 5, 1), rating: 9),
      ];
      expect(WrappedService.compute(sameDay, year: 2026).topRated?.item.title,
          'Başlangıç');
    });

    test('puan verilmemişse null; puansız kayıt aday olmaz', () {
      final lib = [
        _done(inception, at: DateTime(2026, 3, 1)),
        _done(dune, at: DateTime(2026, 4, 1), rating: 4),
      ];
      expect(WrappedService.compute(lib, year: 2026).topRated?.item.title,
          'Dune');
      expect(
        WrappedService.compute([_done(inception, at: DateTime(2026, 3, 1))],
                year: 2026)
            .topRated,
        isNull,
      );
    });
  });

  group('En yoğun ay', () {
    test('en çok tamamlanan ay ve aylık dağılım', () {
      final s = WrappedService.compute(library(), year: 2026);
      expect(s.busiestMonth, 3);
      expect(s.busiestMonthName, 'Mart');
      expect(s.busiestMonthCount, 2);
      expect(s.monthly, hasLength(12));
      expect(s.monthly[2], 2);
      expect(s.monthly[7], 1);
      expect(s.monthly[10], 1);
      expect(s.monthly.fold<int>(0, (a, b) => a + b), s.totalCompleted);
    });

    test('eşitlikte yıl içinde önce gelen ay', () {
      final lib = [
        _done(inception, at: DateTime(2026, 9, 1)),
        _done(dune, at: DateTime(2026, 4, 1)),
      ];
      expect(WrappedService.compute(lib, year: 2026).busiestMonth, 4);
    });
  });

  group('Süre', () {
    test('film dakikası + oyun saati; kitap sayfa olarak ayrı', () {
      final s = WrappedService.compute(library(), year: 2026);
      // Film: (148 + 155) / 60 = 5.05 saat; oyun: 43 saat.
      expect(s.hoursByType[ContentType.film], closeTo(303 / 60, 1e-9));
      expect(s.hoursByType[ContentType.game], 43);
      expect(s.hoursByType.containsKey(ContentType.book), isFalse);
      expect(s.totalHours, closeTo(303 / 60 + 43, 1e-9));
      expect(s.pagesRead, 1463);
      expect(s.unknownLengthCount, 0);
    });

    test('süresi/sayfası bilinmeyen kayıt toplama katılmaz, ayrıca sayılır',
        () {
      final lib = [
        _done(_item('Süresiz film', ContentType.film), at: DateTime(2026, 1, 1)),
        _done(_item('Sıfır', ContentType.game, length: 0),
            at: DateTime(2026, 1, 2)),
        _done(_item('Sayfasız', ContentType.book), at: DateTime(2026, 1, 3)),
        _done(_item('Kısa', ContentType.film, length: 90),
            at: DateTime(2026, 1, 4)),
      ];
      final s = WrappedService.compute(lib, year: 2026);
      expect(s.totalCompleted, 4);
      expect(s.unknownLengthCount, 3);
      expect(s.totalHours, 1.5);
      expect(s.pagesRead, 0);
    });

    test('hoursFor: film dk→saat, oyun saat, kitap ve boş süre null', () {
      LibraryEntry e(ContentItem i) => _done(i, at: DateTime(2026, 1, 1));
      expect(WrappedService.hoursFor(e(inception)), closeTo(148 / 60, 1e-9));
      expect(WrappedService.hoursFor(e(witcher)), 43);
      expect(WrappedService.hoursFor(e(miserables)), isNull);
      expect(WrappedService.hoursFor(e(_item('x', ContentType.film))), isNull);
    });

    test('yalnızca tamamlananların süresi sayılır', () {
      final s = WrappedService.compute(library(), year: 2026);
      // Devam eden Elden Ring (60 saat) toplama girmez.
      expect(s.hoursByType[ContentType.game], 43);
    });
  });

  group('Boş yıl ve rozet', () {
    test('boş yıl: sıfırlar, null alanlar, boş durum', () {
      final s = WrappedService.compute(library(), year: 2024, badgeCount: 2);
      expect(s.isEmpty, isTrue);
      expect(s.hasEnoughData, isFalse);
      expect(s.totalCompleted, 0);
      expect(s.byType.values.every((v) => v == 0), isTrue);
      expect(s.topGenre, isNull);
      expect(s.topRated, isNull);
      expect(s.busiestMonth, isNull);
      expect(s.busiestMonthName, isNull);
      expect(s.monthly, List.filled(12, 0));
      expect(s.totalHours, 0);
      expect(s.pagesRead, 0);
      expect(s.badgeCount, 2);
    });

    test('boş kütüphane', () {
      final s = WrappedService.compute(const [], year: 2026);
      expect(s.isEmpty, isTrue);
      expect(s.badgeCount, 0);
    });

    test('rozet sayısı rozet servisinden aynen geçer', () {
      expect(
          WrappedService.compute(library(), year: 2026, badgeCount: 5)
              .badgeCount,
          5);
    });

    test('3 tamamlanan sınırı: 2 yetmez, 3 yeter', () {
      final two = [
        _done(inception, at: DateTime(2026, 1, 1)),
        _done(dune, at: DateTime(2026, 1, 2)),
      ];
      expect(WrappedService.compute(two, year: 2026).hasEnoughData, isFalse);
      final three = [...two, _done(hades, at: DateTime(2026, 1, 3))];
      expect(WrappedService.compute(three, year: 2026).hasEnoughData, isTrue);
    });
  });

  group('RAWG kaynak notu', () {
    test('oyun tamamlandıysa kartta RAWG notu gösterilir', () {
      expect(WrappedService.compute(library(), year: 2026).showsGameSource,
          isTrue);
      expect(WrappedSummary.gameSourceNote, contains('RAWG'));
    });

    test('oyun yoksa not gösterilmez', () {
      final lib = [_done(inception, at: DateTime(2026, 1, 1), rating: 8)];
      expect(WrappedService.compute(lib, year: 2026).showsGameSource, isFalse);
    });
  });

  group('WrappedSummary.sample (Emir\'in ekranı için)', () {
    test('tutarlı örnek veri', () {
      final s = WrappedSummary.sample();
      expect(s.hasEnoughData, isTrue);
      expect(s.byType.values.fold<int>(0, (a, b) => a + b), s.totalCompleted);
      expect(s.monthly.fold<int>(0, (a, b) => a + b), s.totalCompleted);
      expect(s.monthly[s.busiestMonth! - 1], s.busiestMonthCount);
      expect(s.hoursByType.values.fold<double>(0, (a, b) => a + b),
          s.totalHours);
      expect(s.topRated?.userRating, 10);
    });
  });
}
