import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/models/library_entry.dart';
import 'package:arsiv_app/models/wrapped_summary.dart';
import 'package:arsiv_app/services/stats_service.dart';

/// "2026 Özetim" hesapları (Hafta 8 · Enes). Saf Dart; Firestore'a ek okuma
/// yapmaz, LibraryStore'daki kayıtlardan telefonda hesaplar.
///
/// Kurallar (testleri: test/wrapped_service_test.dart):
///
/// - **Yıl:** Bir kayıt, durumu "Tamamlandı" ise ve tamamlanma tarihi o
///   yıldaysa sayılır. Tarih, İstatistik ile aynı kuralla
///   [StatsService.dateOf] üzerinden bulunur (tamamlanma tarihi yoksa
///   eklenme tarihi). Yıl süzgeci [StatsPeriod.thisYear] ile yapılır.
/// - **En sevilen tür:** Tamamlananlarda en sık geçen tür. Eşitlikte
///   İstatistik ekranıyla aynı sıra kullanılır: ada göre alfabetik ilk tür.
///   İçerik alanı adları ("Film", "Kitap", "Oyun") tür sayılmaz; bunlar
///   türü bilinmeyen kayıtların yer tutucusudur.
/// - **En iyi içerik:** En yüksek kullanıcı puanı. Eşitlikte daha yeni
///   tamamlanan, o da eşitse başlığa göre alfabetik ilk. Puan verilmemiş
///   kayıt aday olmaz; hiç puan yoksa null.
/// - **En yoğun ay:** En çok tamamlanan ay. Eşitlikte yıl içinde önce gelen
///   ay. Tamamlanan yoksa null.
/// - **Süre:** Yalnızca tamamlananlar. Film: süre (dk) / 60. Oyun: RAWG
///   ortalama oynama süresi (saat). Dizi: bölüm sayısı × 45 dk (İstatistik
///   izleme süresi kartıyla aynı varsayım). Kitap süreye çevrilmez, sayfa
///   olarak toplanır. Süresi/sayfası bilinmeyen (boş ya da 0) kayıt toplama
///   katılmaz ve [WrappedSummary.unknownLengthCount] içinde sayılır.
/// - **Rozet:** Sayıyı rozet servisi verir ([badgeCount]); bu servis rozet
///   hesaplamaz.
class WrappedService {
  const WrappedService._();

  /// Dizi bölümü için varsayılan süre (dk); İstatistik izleme süresi
  /// kartıyla aynı.
  static const defaultEpisodeMinutes = 45;

  /// [entries] içinden [year] yılının özetini hesaplar.
  static WrappedSummary compute(
    Iterable<LibraryEntry> entries, {
    required int year,
    int badgeCount = 0,
  }) {
    final yearEnd = DateTime(year, 12, 31, 23, 59, 59);
    final done = [
      for (final e in entries)
        if (e.status == LibraryStatus.done) e,
    ];
    // İstatistik ile aynı yıl süzgeci ve sayımlar.
    final stats = StatsService.compute(
      done,
      period: StatsPeriod.thisYear,
      now: yearEnd,
    );
    final completed = stats.entries;
    if (completed.isEmpty) {
      return WrappedSummary.empty(year, badgeCount: badgeCount);
    }

    final byType = {
      for (final t in ContentType.values) t: stats.byType[t]?.done ?? 0,
    };

    final typeLabels = {for (final t in ContentType.values) t.label};
    final genres =
        stats.genres.where((g) => !typeLabels.contains(g.name)).toList();

    // StatsService aylık grafiği tamamlanma tarihine bakar; tarihi olmayan
    // eski kayıtlar için eklenme tarihine düşülür (yıl süzgeciyle aynı).
    final monthly = List<int>.filled(12, 0);
    for (final e in completed) {
      monthly[StatsService.dateOf(e).month - 1]++;
    }
    var busiest = 0;
    for (var m = 1; m < 12; m++) {
      if (monthly[m] > monthly[busiest]) busiest = m;
    }

    final hoursByType = <ContentType, double>{};
    var pages = 0;
    var unknown = 0;
    for (final e in completed) {
      final type = e.item.type;
      final length = e.item.length;
      if (length == null || length <= 0) {
        unknown++;
        continue;
      }
      if (type == ContentType.book) {
        pages += length;
        continue;
      }
      final hours = hoursFor(e);
      if (hours == null) {
        unknown++;
        continue;
      }
      hoursByType[type] = (hoursByType[type] ?? 0) + hours;
    }
    final totalHours = hoursByType.values.fold<double>(0, (s, h) => s + h);

    return WrappedSummary(
      year: year,
      totalCompleted: completed.length,
      byType: byType,
      topGenre: genres.isEmpty ? null : genres.first.name,
      topGenreCount: genres.isEmpty ? 0 : genres.first.count,
      topRated: topRatedOf(completed),
      busiestMonth: busiest + 1,
      busiestMonthCount: monthly[busiest],
      monthly: monthly,
      totalHours: totalHours,
      hoursByType: hoursByType,
      pagesRead: pages,
      unknownLengthCount: unknown,
      badgeCount: badgeCount,
    );
  }

  /// Tamamlanan bir kaydın süresi (saat). Kitap ya da süresi bilinmeyen
  /// kayıt için null.
  ///
  /// Dizi türü (`ContentType.tv`) dizi desteği birleşince eklenir; burada adı
  /// üzerinden tanınır ki o birleşmede bu dosya değişmeden derlensin.
  static double? hoursFor(
    LibraryEntry entry, {
    int episodeMinutes = defaultEpisodeMinutes,
  }) {
    final length = entry.item.length;
    if (length == null || length <= 0) return null;
    final type = entry.item.type;
    if (type == ContentType.film) return length / 60;
    if (type == ContentType.game) return length.toDouble();
    if (type.name == 'tv') return length * episodeMinutes / 60;
    return null;
  }

  /// En yüksek puanlı kayıt; eşitlikte daha yeni tamamlanan, sonra başlık.
  static LibraryEntry? topRatedOf(Iterable<LibraryEntry> entries) {
    LibraryEntry? best;
    for (final e in entries) {
      final r = e.userRating;
      if (r == null || r < 1) continue;
      if (best == null || _beats(e, best)) best = e;
    }
    return best;
  }

  static bool _beats(LibraryEntry a, LibraryEntry b) {
    final ra = a.userRating!, rb = b.userRating!;
    if (ra != rb) return ra > rb;
    final da = StatsService.dateOf(a), db = StatsService.dateOf(b);
    if (da != db) return da.isAfter(db);
    return a.item.title.compareTo(b.item.title) < 0;
  }

  /// Kütüphanede içerik tamamlanmış yıllar, yeniden eskiye. Ekran yıl
  /// seçicisini bununla doldurur.
  static List<int> availableYears(Iterable<LibraryEntry> entries) {
    final years = {
      for (final e in entries)
        if (e.status == LibraryStatus.done) StatsService.dateOf(e).year,
    }.toList()
      ..sort((a, b) => b.compareTo(a));
    return years;
  }
}
