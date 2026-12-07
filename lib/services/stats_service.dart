import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/models/library_entry.dart';

/// İstatistik ekranının dönem seçicisi: "Bu ay / Bu yıl / Tümü".
enum StatsPeriod {
  thisMonth('Bu ay'),
  thisYear('Bu yıl'),
  all('Tümü');

  const StatsPeriod(this.label);
  final String label;

  /// [date], [now] anına göre bu dönemin içinde mi?
  bool contains(DateTime date, DateTime now) => switch (this) {
        StatsPeriod.thisMonth =>
          date.year == now.year && date.month == now.month,
        StatsPeriod.thisYear => date.year == now.year,
        StatsPeriod.all => true,
      };
}

/// Bir içerik türündeki kayıt sayısı ve bunların kaçının bittiği.
class TypeStats {
  const TypeStats({required this.total, required this.done});

  final int total;
  final int done;
}

/// Bir türün (Dram, Bilim kurgu…) kaç kayıtta geçtiği.
class GenreCount {
  const GenreCount(this.name, this.count);

  final String name;
  final int count;
}

/// Bir ayda tamamlanan kayıt sayısı (aylık grafik için).
class MonthCount {
  const MonthCount({required this.year, required this.month, required this.count});

  final int year;
  final int month; // 1-12
  final int count;
}

/// Seçilen döneme göre hesaplanmış istatistikler.
class LibraryStats {
  const LibraryStats({
    required this.period,
    required this.entries,
    required this.byType,
    required this.monthly,
    required this.genres,
    required this.ratingCounts,
  });

  final StatsPeriod period;

  /// Dönemin içindeki kayıtlar. Kartlar (izleme saati, oyun kartı) kendi
  /// hesaplarını bu liste üzerinden yapar.
  final List<LibraryEntry> entries;

  /// Her içerik türü için toplam ve biten sayısı. Bütün türler bulunur.
  final Map<ContentType, TypeStats> byType;

  /// Aylık tamamlanan; eski aydan yeni aya sıralı.
  final List<MonthCount> monthly;

  /// Türlerin kaç kayıtta geçtiği; çoktan aza sıralı.
  final List<GenreCount> genres;

  /// Puan dağılımı: [ratingCounts][0] → 1 puan, … [9] → 10 puan.
  final List<int> ratingCounts;

  bool get isEmpty => entries.isEmpty;

  /// Dönemde biten kayıt sayısı.
  int get doneCount =>
      byType.values.fold(0, (sum, t) => sum + t.done);

  /// Puan verilmiş kayıt sayısı.
  int get ratedCount => ratingCounts.fold(0, (sum, c) => sum + c);

  /// Ortalama kullanıcı puanı (1–10); hiç puan yoksa null.
  double? get averageRating {
    final rated = ratedCount;
    if (rated == 0) return null;
    var sum = 0;
    for (var i = 0; i < ratingCounts.length; i++) {
      sum += (i + 1) * ratingCounts[i];
    }
    return sum / rated;
  }

  /// Aylık grafikte hiç tamamlanan yoksa true.
  bool get monthlyIsEmpty => monthly.every((m) => m.count == 0);

  /// Halka grafik için ilk [count] tür, kalanlar "Diğer" olarak toplanır.
  List<GenreCount> topGenres([int count = 4]) {
    final rest = genres.skip(count).fold<int>(0, (s, g) => s + g.count);
    return [
      ...genres.take(count),
      if (rest > 0) GenreCount('Diğer', rest),
    ];
  }
}

/// İstatistik hesapları (Hafta 6 · Akif).
///
/// Önceden İstatistik ekranının içinde yapılan hesaplar burada toplanır;
/// ekran ve kartlar yalnızca sonucu çizer. Firestore'a ek okuma yapılmaz,
/// her şey LibraryStore'daki kayıtlardan telefonda hesaplanır.
///
/// Bir kaydın dönemi, tamamlandıysa tamamlanma tarihine, değilse
/// kütüphaneye eklenme tarihine göre belirlenir ([dateOf]).
class StatsService {
  const StatsService._();

  /// Aylık grafik "Tümü" seçiliyken kaç ay geriye gider.
  static const recentMonths = 6;

  /// Kaydın dönem hesabında kullanılan tarihi.
  static DateTime dateOf(LibraryEntry entry) =>
      entry.completedAt ?? entry.addedAt;

  /// [entries] kayıtlarından [period] dönemi için istatistik üretir.
  /// [now] testlerde sabit bir an vermek içindir.
  static LibraryStats compute(
    Iterable<LibraryEntry> entries, {
    StatsPeriod period = StatsPeriod.all,
    DateTime? now,
  }) {
    final at = now ?? DateTime.now();
    final inPeriod = [
      for (final e in entries)
        if (period.contains(dateOf(e), at)) e,
    ];

    final byType = {
      for (final type in ContentType.values)
        type: TypeStats(
          total: inPeriod.where((e) => e.item.type == type).length,
          done: inPeriod
              .where((e) =>
                  e.item.type == type && e.status == LibraryStatus.done)
              .length,
        ),
    };

    final monthly = [
      for (final m in monthsFor(period, at))
        MonthCount(
          year: m.year,
          month: m.month,
          count: entries
              .where((e) =>
                  e.completedAt != null &&
                  e.completedAt!.year == m.year &&
                  e.completedAt!.month == m.month)
              .length,
        ),
    ];

    final genreCounts = <String, int>{};
    for (final e in inPeriod) {
      for (final g in e.item.genres) {
        genreCounts[g] = (genreCounts[g] ?? 0) + 1;
      }
    }
    final genres = [
      for (final g in genreCounts.entries) GenreCount(g.key, g.value),
    ]..sort((a, b) => b.count != a.count
        ? b.count.compareTo(a.count)
        : a.name.compareTo(b.name));

    final ratingCounts = List<int>.filled(10, 0);
    for (final e in inPeriod) {
      final r = e.userRating;
      if (r != null && r >= 1 && r <= 10) ratingCounts[r - 1]++;
    }

    return LibraryStats(
      period: period,
      entries: inPeriod,
      byType: byType,
      monthly: monthly,
      genres: genres,
      ratingCounts: ratingCounts,
    );
  }

  /// Aylık grafikte gösterilecek aylar, eskiden yeniye:
  /// - Bu ay: yalnızca bu ay.
  /// - Bu yıl: Ocak'tan bu aya kadar.
  /// - Tümü: son [recentMonths] ay.
  static List<DateTime> monthsFor(StatsPeriod period, DateTime now) =>
      switch (period) {
        StatsPeriod.thisMonth => [DateTime(now.year, now.month)],
        StatsPeriod.thisYear => [
            for (var m = 1; m <= now.month; m++) DateTime(now.year, m),
          ],
        StatsPeriod.all => [
            for (var i = recentMonths - 1; i >= 0; i--)
              DateTime(now.year, now.month - i),
          ],
      };
}
