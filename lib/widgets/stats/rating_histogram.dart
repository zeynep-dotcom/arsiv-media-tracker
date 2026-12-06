import 'package:flutter/material.dart';

import 'package:arsiv_app/core/theme/app_theme.dart';
import 'package:arsiv_app/services/stats_service.dart';

/// İstatistik · Puan dağılımı (Hafta 6 · Enes).
///
/// Kullanıcının verdiği 1–10 puanların kaçar kez verildiğini çubuklarla,
/// üstte de ortalama puanı gösterir. Sayılar [StatsService]'ten gelir
/// ([LibraryStats.ratingCounts], [LibraryStats.averageRating]); kart
/// yalnızca çizer. Seçilen döneme göre hesaplanmış istatistiği verince
/// dönem seçicisiyle birlikte değişir.
class RatingHistogram extends StatelessWidget {
  const RatingHistogram({super.key, required this.stats});

  final LibraryStats stats;

  @override
  Widget build(BuildContext context) {
    final counts = stats.ratingCounts;
    final rated = stats.ratedCount;
    final average = stats.averageRating;

    if (rated == 0 || average == null) {
      return const Text(
        'Bu dönemde puan verdiğin içerik yok. Bitirdiğin bir içeriğin '
        'Detay ekranında 1–10 arası puan ver; dağılım burada oluşur.',
        key: Key('rating-histogram-empty'),
        style: TextStyle(color: AppColors.textSecondary, height: 1.5),
      );
    }

    final maxCount = counts.reduce((a, b) => a > b ? a : b);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            const Icon(Icons.star_rounded, color: AppColors.gold, size: 28),
            const SizedBox(width: 4),
            Text(
              formatAverage(average),
              key: const Key('rating-average'),
              style: const TextStyle(
                  fontSize: 28, fontWeight: FontWeight.w800, height: 1),
            ),
            const SizedBox(width: 6),
            // Dar ekranda ya da büyük yazıda alt satıra geçer, taşmaz.
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Wrap(
                  spacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  children: [
                    const Text('/ 10 ortalama',
                        style: TextStyle(color: AppColors.textSecondary)),
                    Text(
                      '$rated puan',
                      key: const Key('rating-count'),
                      style: const TextStyle(
                          color: AppColors.textSecondary, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 130,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < counts.length; i++)
                Expanded(
                  child: _Bar(
                    score: i + 1,
                    count: counts[i],
                    fraction: maxCount == 0 ? 0 : counts[i] / maxCount,
                    highlight: counts[i] == maxCount && maxCount > 0,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// "7.8", tam sayıysa "8" (virgül yerine nokta; uygulamadaki puan
  /// rozetleriyle aynı biçim).
  static String formatAverage(double value) {
    final rounded = (value * 10).round() / 10;
    return rounded == rounded.roundToDouble()
        ? rounded.toStringAsFixed(0)
        : rounded.toStringAsFixed(1);
  }
}

/// Tek puanın çubuğu: üstte kaç kez verildiği, altta puan.
class _Bar extends StatelessWidget {
  const _Bar({
    required this.score,
    required this.count,
    required this.fraction,
    required this.highlight,
  });

  final int score;
  final int count;
  final double fraction;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$score puan: $count kez',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              count > 0 ? '$count' : '',
              style: const TextStyle(
                  fontSize: 10, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 4),
            Flexible(
              child: FractionallySizedBox(
                heightFactor: count == 0 ? 0.03 : fraction.clamp(0.06, 1.0),
                child: Container(
                  decoration: BoxDecoration(
                    color: count == 0
                        ? AppColors.divider
                        : highlight
                            ? AppColors.gold
                            : AppColors.gold.withValues(alpha: 0.45),
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(4)),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '$score',
              style: TextStyle(
                fontSize: 11,
                fontWeight: highlight ? FontWeight.w800 : FontWeight.w500,
                color: highlight ? Colors.white : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
