import 'package:flutter/material.dart';

import 'package:arsiv_app/core/theme/app_theme.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/models/library_entry.dart';

/// Bir platformda kaç oyun olduğu.
class PlatformCount {
  const PlatformCount(this.name, this.count);

  final String name;
  final int count;

  @override
  bool operator ==(Object other) =>
      other is PlatformCount && other.name == name && other.count == count;

  @override
  int get hashCode => Object.hash(name, count);

  @override
  String toString() => 'PlatformCount($name, $count)';
}

/// Oyun kartının hesapları (Hafta 6 · Enes). Saf Dart, ekrandan bağımsız
/// test edilir.
///
/// Oynama saati, RAWG'ın oyun için verdiği ortalama oynama süresinden
/// ([ContentItem.length], saat) hesaplanır:
/// - Tamamlandı: sürenin tamamı.
/// - Devam ediyor / Yarım kaldı: süre × ilerleme (0–1).
/// - İzlenecek (henüz başlanmamış): sayılmaz.
///
/// Süresi RAWG'da olmayan, ama oynanmış oyunlar toplama katılmaz;
/// [unknownLengthCount] ile kartta belirtilir. Platformlar, kayıttaki
/// platform bilgisinden (`meta`: "PC · PlayStation") okunur; bir oyun
/// birden çok platformda sayılabilir.
class GamingStats {
  const GamingStats({
    required this.gameCount,
    required this.doneCount,
    required this.totalHours,
    required this.unknownLengthCount,
    required this.platforms,
  });

  factory GamingStats.from(Iterable<LibraryEntry> entries) {
    var gameCount = 0;
    var doneCount = 0;
    var totalHours = 0.0;
    var unknown = 0;
    final platformCounts = <String, int>{};

    for (final e in entries) {
      if (e.item.type != ContentType.game) continue;
      gameCount++;
      if (e.status == LibraryStatus.done) doneCount++;

      final hours = hoursFor(e);
      if (hours == null) {
        unknown++;
      } else {
        totalHours += hours;
      }

      for (final name in platformsOf(e.item.meta)) {
        platformCounts[name] = (platformCounts[name] ?? 0) + 1;
      }
    }

    final platforms = [
      for (final p in platformCounts.entries) PlatformCount(p.key, p.value),
    ]..sort((a, b) => b.count != a.count
        ? b.count.compareTo(a.count)
        : a.name.compareTo(b.name));

    return GamingStats(
      gameCount: gameCount,
      doneCount: doneCount,
      totalHours: totalHours,
      unknownLengthCount: unknown,
      platforms: platforms,
    );
  }

  /// Dönemdeki oyun kaydı sayısı.
  final int gameCount;

  /// Bunların kaçı tamamlandı.
  final int doneCount;

  /// Toplam oynama saati.
  final double totalHours;

  /// Oynanmış ama süresi bilinmeyen oyun sayısı (toplama katılmadı).
  final int unknownLengthCount;

  /// Platformlar; çok oyunludan aza, eşitlikte ada göre.
  final List<PlatformCount> platforms;

  bool get isEmpty => gameCount == 0;

  /// Bir oyun kaydının oynama saati. İzlenecek ise 0; oynanmış ama süresi
  /// bilinmiyorsa null.
  static double? hoursFor(LibraryEntry entry) {
    if (entry.status == LibraryStatus.planned) return 0;
    final length = entry.item.length;
    if (length == null || length <= 0) return null;
    return switch (entry.status) {
      LibraryStatus.done => length.toDouble(),
      _ => length * entry.progress.clamp(0.0, 1.0),
    };
  }

  /// "PC · PlayStation · Xbox" → ["PC", "PlayStation", "Xbox"]. RAWG'ın
  /// uzun adları kısaltılır ("Apple Macintosh" → "macOS"); tekrarlar atılır.
  static List<String> platformsOf(String meta) {
    final result = <String>[];
    for (final raw in meta.split('·')) {
      final name = _aliases[raw.trim()] ?? raw.trim();
      if (name.isNotEmpty && !result.contains(name)) result.add(name);
    }
    return result;
  }

  static const _aliases = {
    'Apple Macintosh': 'macOS',
    'Web': 'Tarayıcı',
  };

  /// İlk [count] platform; kalanlar "Diğer" olarak toplanır.
  List<PlatformCount> topPlatforms([int count = 5]) {
    final rest = platforms.skip(count).fold<int>(0, (s, p) => s + p.count);
    return [
      ...platforms.take(count),
      if (rest > 0) PlatformCount('Diğer', rest),
    ];
  }

  /// "42 saat", "7.5 saat", "0 saat". 10 saatten azsa yarım saatler görünür.
  static String formatHours(double hours) {
    if (hours >= 10) return '${hours.round()} saat';
    final rounded = (hours * 2).round() / 2;
    return rounded == rounded.roundToDouble()
        ? '${rounded.toStringAsFixed(0)} saat'
        : '${rounded.toStringAsFixed(1)} saat';
  }
}

/// İstatistik · Oyun kartı (Hafta 6 · Enes): toplam oynama saati ve
/// platform dağılımı. [entries] seçilen dönemin kayıtlarıdır
/// ([LibraryStats.entries]); kart oyunları kendisi ayıklar.
class GamingCard extends StatelessWidget {
  const GamingCard({super.key, required this.entries});

  final List<LibraryEntry> entries;

  /// RAWG kullanım koşulları gereği kaynak gösterimi (Keşfet'in altındaki
  /// metinle aynı kaynak).
  static const attribution =
      'Oynama süreleri (oyuncu ortalaması) ve platformlar RAWG (rawg.io) '
      'kaynaklıdır.';

  @override
  Widget build(BuildContext context) {
    final stats = GamingStats.from(entries);

    if (stats.isEmpty) {
      return const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Bu dönemde kütüphanende oyun yok. Ara ekranında "Oyunlar"ı '
            'seçip bir oyun ekleyebilirsin.',
            key: Key('gaming-card-empty'),
            style: TextStyle(color: AppColors.textSecondary, height: 1.5),
          ),
          SizedBox(height: 12),
          _Attribution(),
        ],
      );
    }

    final top = stats.topPlatforms();
    final maxCount = top.isEmpty
        ? 0
        : top.map((p) => p.count).reduce((a, b) => a > b ? a : b);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            const Icon(Icons.sports_esports_rounded,
                color: AppColors.game, size: 28),
            const SizedBox(width: 6),
            Text(
              GamingStats.formatHours(stats.totalHours),
              key: const Key('gaming-total-hours'),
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
                    const Text('oynandı',
                        style: TextStyle(color: AppColors.textSecondary)),
                    Text(
                      '${stats.gameCount} oyun · ${stats.doneCount} bitti',
                      key: const Key('gaming-game-count'),
                      style: const TextStyle(
                          color: AppColors.textSecondary, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (stats.unknownLengthCount > 0) ...[
          const SizedBox(height: 6),
          Text(
            '${stats.unknownLengthCount} oyunun süresi RAWG\'da yok, '
            'toplama katılmadı.',
            key: const Key('gaming-unknown-length'),
            style:
                const TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
        ],
        const SizedBox(height: 16),
        const Text('Platformlar',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        if (top.isEmpty)
          const Text('Platform bilgisi yok.',
              style: TextStyle(color: AppColors.textSecondary))
        else
          for (final p in top)
            _PlatformRow(
              platform: p,
              fraction: maxCount == 0 ? 0 : p.count / maxCount,
            ),
        const SizedBox(height: 12),
        const _Attribution(),
      ],
    );
  }
}

class _PlatformRow extends StatelessWidget {
  const _PlatformRow({required this.platform, required this.fraction});

  final PlatformCount platform;
  final double fraction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 92,
            child: Text(
              platform.name,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Stack(
                children: [
                  Container(height: 10, color: AppColors.divider),
                  FractionallySizedBox(
                    widthFactor: fraction.clamp(0.04, 1.0),
                    child: Container(height: 10, color: AppColors.game),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(
            width: 52,
            child: Text(
              '${platform.count} oyun',
              textAlign: TextAlign.end,
              style: const TextStyle(
                  fontSize: 12, color: AppColors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

class _Attribution extends StatelessWidget {
  const _Attribution();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        Icon(Icons.info_outline, size: 13, color: AppColors.textSecondary),
        SizedBox(width: 6),
        Expanded(
          child: Text(
            GamingCard.attribution,
            key: Key('gaming-rawg-attribution'),
            style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
          ),
        ),
      ],
    );
  }
}
