import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/models/library_entry.dart';
import 'package:arsiv_app/services/sample_data.dart';

/// "2026 Özetim" hikâye kartlarının verisi (Hafta 8 · Enes).
///
/// Hesabı [WrappedService] yapar; Emir'in ekranı (wrapped_screen.dart)
/// yalnızca bu alanları çizer. Ortak sözleşmedeki alanlar: [year],
/// [totalCompleted], [byType], [topGenre], [topRated], [busiestMonth],
/// [totalHours], [badgeCount]. Diğerleri kartlarda ek bilgi içindir.
class WrappedSummary {
  const WrappedSummary({
    required this.year,
    required this.totalCompleted,
    required this.byType,
    required this.topGenre,
    required this.topGenreCount,
    required this.topRated,
    required this.busiestMonth,
    required this.busiestMonthCount,
    required this.monthly,
    required this.totalHours,
    required this.hoursByType,
    required this.pagesRead,
    required this.unknownLengthCount,
    required this.badgeCount,
  });

  /// Özetin yılı (ör. 2026).
  final int year;

  /// Yıl içinde tamamlanan içerik sayısı.
  final int totalCompleted;

  /// Alanlara göre tamamlanan sayısı. Uygulamadaki her içerik türü bulunur
  /// (tamamlanan yoksa 0).
  final Map<ContentType, int> byType;

  /// Tamamlananlarda en sık geçen tür ("Bilim kurgu"); tür yoksa null.
  final String? topGenre;

  /// [topGenre] kaç tamamlanan içerikte geçti.
  final int topGenreCount;

  /// Yıl içinde tamamlanan, kullanıcının en yüksek puan verdiği kayıt;
  /// hiç puan verilmediyse null.
  final LibraryEntry? topRated;

  /// En çok içerik tamamlanan ay (1-12); tamamlanan yoksa null.
  final int? busiestMonth;

  /// [busiestMonth] ayında tamamlanan sayısı.
  final int busiestMonthCount;

  /// Ocak'tan Aralık'a her ay tamamlanan sayısı (12 eleman).
  final List<int> monthly;

  /// Film, dizi ve oyunların toplam süresi (saat). Kitaplar süreye
  /// çevrilmez, [pagesRead] olarak ayrı verilir.
  final double totalHours;

  /// [totalHours]'ın alanlara göre dağılımı; yalnızca süresi bilinen
  /// alanlar bulunur.
  final Map<ContentType, double> hoursByType;

  /// Tamamlanan kitapların toplam sayfa sayısı.
  final int pagesRead;

  /// Süresi/sayfası bilinmediği için toplama katılmayan tamamlanan sayısı.
  final int unknownLengthCount;

  /// Yıl sonunda açılmış rozet sayısı (Abdulkadir'in AchievementService'i).
  final int badgeCount;

  /// Özet kartlarının gösterilmesi için gereken en az tamamlanan sayısı.
  /// Altında ekran "Özetin için birkaç içerik daha tamamla" gösterir.
  static const minCompleted = 3;

  /// Oyun süreleri RAWG'ın oyuncu ortalamasıdır; oyun içeren kartta
  /// gösterilecek kaynak notu.
  static const gameSourceNote =
      'Oyun süreleri ve puanları RAWG (rawg.io) kaynaklıdır.';

  bool get isEmpty => totalCompleted == 0;

  /// Kartları göstermeye yetecek kadar veri var mı?
  bool get hasEnoughData => totalCompleted >= minCompleted;

  /// Yıl içinde en az bir oyun tamamlandıysa ya da en iyi içerik bir
  /// oyunsa true: kartlarda RAWG kaynak notu görünmeli.
  bool get showsGameSource =>
      (byType[ContentType.game] ?? 0) > 0 ||
      topRated?.item.type == ContentType.game;

  /// "Mart" gibi Türkçe ay adı; ay yoksa null.
  String? get busiestMonthName =>
      busiestMonth == null ? null : monthNames[busiestMonth! - 1];

  static const monthNames = [
    'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran',
    'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık',
  ];

  /// Hiç tamamlanan olmayan yılın özeti.
  factory WrappedSummary.empty(int year, {int badgeCount = 0}) =>
      WrappedSummary(
        year: year,
        totalCompleted: 0,
        byType: {for (final t in ContentType.values) t: 0},
        topGenre: null,
        topGenreCount: 0,
        topRated: null,
        busiestMonth: null,
        busiestMonthCount: 0,
        monthly: List<int>.filled(12, 0),
        totalHours: 0,
        hoursByType: const {},
        pagesRead: 0,
        unknownLengthCount: 0,
        badgeCount: badgeCount,
      );

  /// Emir'in ekranı ve widget testleri için sabit örnek özet (gerçek
  /// hesaplanmış değil). Gerçek veriyle [WrappedService.compute] kullanılır.
  factory WrappedSummary.sample() {
    final ContentItem best = SampleData.films.first;
    return WrappedSummary(
      year: 2026,
      totalCompleted: 42,
      byType: {
        for (final t in ContentType.values)
          t: switch (t.name) { 'film' => 24, 'book' => 11, 'game' => 7, _ => 0 },
      },
      topGenre: 'Bilim kurgu',
      topGenreCount: 14,
      topRated: LibraryEntry(
        item: best,
        status: LibraryStatus.done,
        userRating: 10,
        addedAt: DateTime(2026, 2, 1),
        completedAt: DateTime(2026, 2, 14),
      ),
      busiestMonth: 8,
      busiestMonthCount: 9,
      monthly: const [2, 3, 4, 2, 3, 5, 4, 9, 3, 2, 3, 2],
      totalHours: 186.5,
      hoursByType: {ContentType.film: 48.5, ContentType.game: 138},
      pagesRead: 3420,
      unknownLengthCount: 1,
      badgeCount: 6,
    );
  }
}
