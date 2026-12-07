import 'package:flutter/material.dart';

import 'package:arsiv_app/core/theme/app_theme.dart';
import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/models/library_entry.dart';

/// İzleme süresi kartının hesapları (Hafta 6 · Ali Kağan). Saf Dart,
/// ekrandan bağımsız test edilir.
///
/// Yalnızca tamamlanan (`LibraryStatus.done`) film ve diziler sayılır:
/// - Film (`ContentType.film`): [ContentItem.length] dakika cinsindendir.
/// - Dizi (`type.name == 'tv'`): [ContentItem.length] toplam bölüm sayısıdır;
///   her bölüm varsayılan olarak [defaultEpisodeMinutes] (45 dk) kabul edilir.
///
/// Süresi bilinmeyen (`length == null` ya da `<= 0`) içerikler toplama
/// katılmaz ve [unknownLengthCount] ile kartta belirtilir.
class WatchTimeStats {
  const WatchTimeStats({
    required this.filmDoneCount,
    required this.tvDoneCount,
    required this.filmMinutes,
    required this.tvMinutes,
    required this.unknownLengthCount,
  });

  /// Dizi bölüm sayısı verildiğinde kullanılan ortalama bölüm süresi (dakika).
  static const int defaultEpisodeMinutes = 45;

  /// [entries] seçilen dönemin kayıtlarıdır ([LibraryStats.entries]).
  factory WatchTimeStats.from(
    Iterable<LibraryEntry> entries, {
    int episodeMinutes = defaultEpisodeMinutes,
  }) {
    var filmDone = 0;
    var tvDone = 0;
    var filmMinutes = 0;
    var tvMinutes = 0;
    var unknown = 0;

    for (final e in entries) {
      if (e.status != LibraryStatus.done) continue;
      final film = isFilm(e.item);
      final tv = isTv(e.item);
      if (!film && !tv) continue;

      if (film) {
        filmDone++;
      } else {
        tvDone++;
      }

      final minutes = minutesFor(e, episodeMinutes: episodeMinutes);
      if (minutes == null) {
        unknown++;
      } else if (film) {
        filmMinutes += minutes;
      } else {
        tvMinutes += minutes;
      }
    }

    return WatchTimeStats(
      filmDoneCount: filmDone,
      tvDoneCount: tvDone,
      filmMinutes: filmMinutes,
      tvMinutes: tvMinutes,
      unknownLengthCount: unknown,
    );
  }

  /// Dönemde tamamlanan film sayısı.
  final int filmDoneCount;

  /// Dönemde tamamlanan dizi sayısı.
  final int tvDoneCount;

  /// Süresi bilinen tamamlanan filmlerin toplam dakikası.
  final int filmMinutes;

  /// Süresi bilinen tamamlanan dizilerin toplam dakikası.
  final int tvMinutes;

  /// Tamamlanmış ama süresi bilinmeyen film/dizi sayısı (toplama katılmadı).
  final int unknownLengthCount;

  int get doneCount => filmDoneCount + tvDoneCount;

  int get totalMinutes => filmMinutes + tvMinutes;

  double get totalHours => totalMinutes / 60.0;

  double get filmHours => filmMinutes / 60.0;

  double get tvHours => tvMinutes / 60.0;

  bool get isEmpty => doneCount == 0;

  static bool isFilm(ContentItem item) => item.type == ContentType.film;

  /// Dizi desteği (`ContentType.tv`) ayrı PR'da eklendiği için enum adına
  /// bakılır; `ContentType.tv` birleşince otomatik olarak dizileri de kapsar.
  static bool isTv(ContentItem item) => item.type.name == 'tv';

  /// Bir kaydın izleme süresini dakika olarak döndürür. Tamamlanmamış ya da
  /// film/dizi değilse 0; tamamlanmış ama süresi bilinmiyorsa null.
  static int? minutesFor(
    LibraryEntry entry, {
    int episodeMinutes = defaultEpisodeMinutes,
  }) {
    if (entry.status != LibraryStatus.done) return 0;
    final film = isFilm(entry.item);
    final tv = isTv(entry.item);
    if (!film && !tv) return 0;
    return minutesForDuration(
      isTv: tv,
      length: entry.item.length,
      episodeMinutes: episodeMinutes,
    );
  }

  /// Film için dakika, dizi için `bölüm × episodeMinutes` hesabı.
  /// Uzunluk yoksa ya da 0 ve altındaysa null döner.
  static int? minutesForDuration({
    required bool isTv,
    required int? length,
    int episodeMinutes = defaultEpisodeMinutes,
  }) {
    if (length == null || length <= 0) return null;
    return isTv ? length * episodeMinutes : length;
  }

  /// "14 saat", "2.5 saat", "0 saat". 10 saatten azsa yarım saatler görünür;
  /// sıfırdan büyük ama 0.5 saatten kısa süreler "0.2 saat" gibi gösterilir.
  static String formatHours(double hours) {
    if (hours <= 0) return '0 saat';
    if (hours >= 10) return '${hours.round()} saat';
    if (hours < 0.5) {
      final tenths = (hours * 10).round() / 10;
      return '${(tenths < 0.1 ? 0.1 : tenths).toStringAsFixed(1)} saat';
    }
    final rounded = (hours * 2).round() / 2;
    return rounded == rounded.roundToDouble()
        ? '${rounded.toStringAsFixed(0)} saat'
        : '${rounded.toStringAsFixed(1)} saat';
  }
}

/// İstatistik · İzleme süresi kartı (Hafta 6 · Ali Kağan): tamamlanan film ve
/// dizilerin toplam süresini saat olarak gösterir. [entries] seçilen dönemin
/// kayıtlarıdır ([LibraryStats.entries]).
class WatchTimeCard extends StatelessWidget {
  const WatchTimeCard({super.key, required this.entries});

  final List<LibraryEntry> entries;

  @override
  Widget build(BuildContext context) {
    final stats = WatchTimeStats.from(entries);

    if (stats.isEmpty) {
      return const Text(
        'Bu dönemde tamamlanan film ya da dizi yok. Bir film veya diziyi '
        '"Bitti" olarak işaretlediğinde toplam izleme süren burada görünür.',
        key: Key('watch-time-empty'),
        style: TextStyle(color: AppColors.textSecondary, height: 1.5),
      );
    }

    final parts = <String>[
      if (stats.filmDoneCount > 0) '${stats.filmDoneCount} film',
      if (stats.tvDoneCount > 0) '${stats.tvDoneCount} dizi',
    ];
    final showBreakdown = stats.filmDoneCount > 0 && stats.tvDoneCount > 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            const Icon(
              Icons.movie_rounded,
              color: AppColors.red,
              size: 28,
            ),
            const SizedBox(width: 6),
            Text(
              WatchTimeStats.formatHours(stats.totalHours),
              key: const Key('watch-time-total-hours'),
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                height: 1,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Wrap(
                  spacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  children: [
                    const Text(
                      'izlendi',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                    Text(
                      parts.join(' · '),
                      key: const Key('watch-time-count'),
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (showBreakdown && stats.totalMinutes > 0) ...[
          const SizedBox(height: 14),
          _BreakdownRow(
            label: 'Filmler',
            hours: WatchTimeStats.formatHours(stats.filmHours),
            fraction: stats.filmMinutes / stats.totalMinutes,
            color: AppColors.red,
          ),
          _BreakdownRow(
            label: 'Diziler',
            hours: WatchTimeStats.formatHours(stats.tvHours),
            fraction: stats.tvMinutes / stats.totalMinutes,
            color: AppColors.orange,
          ),
        ],
        if (stats.unknownLengthCount > 0) ...[
          const SizedBox(height: 8),
          Text(
            '${stats.unknownLengthCount} içeriğin süresi bilinmediği için '
            'toplama katılmadı.',
            key: const Key('watch-time-unknown-length'),
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
            ),
          ),
        ],
      ],
    );
  }
}

class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({
    required this.label,
    required this.hours,
    required this.fraction,
    required this.color,
  });

  final String label;
  final String hours;
  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 64,
            child: Text(label, style: const TextStyle(fontSize: 12)),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Stack(
                children: [
                  Container(height: 10, color: AppColors.divider),
                  if (fraction > 0)
                    FractionallySizedBox(
                      widthFactor: fraction.clamp(0.04, 1.0),
                      child: Container(height: 10, color: color),
                    ),
                ],
              ),
            ),
          ),
          SizedBox(
            width: 64,
            child: Text(
              hours,
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
