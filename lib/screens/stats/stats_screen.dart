import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:arsiv_app/core/theme/app_theme.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/services/library_store.dart';
import 'package:arsiv_app/services/stats_service.dart';
import 'package:arsiv_app/widgets/section_card.dart';
import 'package:arsiv_app/widgets/stats/watch_time_card.dart';

/// 04 · İstatistik: kullanıcının kütüphanesinden hesaplanır.
/// Hesapların hepsi [StatsService]'te; bu ekran yalnızca sonucu çizer.
class StatsScreen extends StatefulWidget {
  const StatsScreen({
    super.key,
    this.initialPeriod = StatsPeriod.all,
    this.now,
  });

  final StatsPeriod initialPeriod;

  /// Testlerde sabit bir tarih vermek için; boşsa `DateTime.now()` kullanılır.
  final DateTime? now;

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  late StatsPeriod _period = widget.initialPeriod;

  static const _monthNames = [
    'Oca', 'Şub', 'Mar', 'Nis', 'May', 'Haz',
    'Tem', 'Ağu', 'Eyl', 'Eki', 'Kas', 'Ara',
  ];

  static const _genreColors = [
    AppColors.red,
    AppColors.book,
    AppColors.game,
    AppColors.orange,
    AppColors.teal,
  ];

  String _subtitle(int totalLibraryCount, LibraryStats stats) {
    if (totalLibraryCount == 0) return 'Kütüphanen boş';
    if (stats.isEmpty) return '${_period.label} · bu dönemde kayıt yok';
    if (_period == StatsPeriod.all) {
      final year = (widget.now ?? DateTime.now()).year;
      return '$year · kütüphanendeki ${stats.entries.length} içerik';
    }
    return '${_period.label} · ${stats.entries.length} içerik';
  }

  @override
  Widget build(BuildContext context) {
    final store = LibraryStore.instance;
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final entries = store.entries;
          final stats = StatsService.compute(
            entries,
            period: _period,
            now: widget.now,
          );
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              const Text(
                'İstatistiklerim',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
              ),
              Text(
                _subtitle(entries.length, stats),
                key: const Key('stats-subtitle'),
                style: const TextStyle(
                    color: AppColors.textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 14),
              // Hafta 6 · Ali Kağan: "Bu ay / Bu yıl / Tümü" dönem seçici.
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<StatsPeriod>(
                  key: const Key('stats-period-selector'),
                  showSelectedIcon: false,
                  segments: [
                    for (final period in StatsPeriod.values)
                      ButtonSegment<StatsPeriod>(
                        value: period,
                        label: Text(period.label),
                      ),
                  ],
                  selected: {_period},
                  onSelectionChanged: (selection) =>
                      setState(() => _period = selection.first),
                  style: SegmentedButton.styleFrom(
                    selectedBackgroundColor: AppColors.red,
                    selectedForegroundColor: Colors.white,
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: AppColors.divider),
                    textStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  for (final type in ContentType.values) ...[
                    if (type != ContentType.film) const SizedBox(width: 10),
                    Expanded(
                      child: _StatTile(
                        value: stats.byType[type]!.total,
                        done: stats.byType[type]!.done,
                        label: type.label,
                        color: AppColors.forType(type),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              if (entries.isEmpty)
                const SectionCard(
                  title: 'Henüz veri yok',
                  child: Text(
                    'Keşfet ya da Ara ekranından bir içeriğin detayına gir ve '
                    '"Kütüphaneme Ekle" de. Durumunu "Bitti" yaptığında '
                    'aylık grafik ve favori türler burada oluşur.',
                    style:
                        TextStyle(color: AppColors.textSecondary, height: 1.5),
                  ),
                )
              else ...[
                if (stats.isEmpty) ...[
                  SectionCard(
                    title: 'Bu dönemde veri yok',
                    child: Text(
                      '${_period.label} döneminde tamamlanan ya da eklenen '
                      'içerik bulunmuyor. Diğer dönemleri seçerek geçmiş '
                      'kayıtlarını görebilirsin.',
                      key: const Key('stats-period-empty'),
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        height: 1.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                SectionCard(
                  title: 'Aylık tamamlanan',
                  child: _monthlyChart(stats),
                ),
                const SizedBox(height: 12),
                SectionCard(
                  title: 'Favori türler',
                  child: _genreChart(stats),
                ),
                // Hafta 6 · Ali Kağan: film ve dizi izleme süresi kartı.
                const SizedBox(height: 12),
                SectionCard(
                  title: 'İzleme süresi',
                  child: WatchTimeCard(entries: stats.entries),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  /// Aylara göre tamamlanan içerik sayısı (dönem "Tümü": son 6 ay).
  Widget _monthlyChart(LibraryStats stats) {
    if (stats.monthlyIsEmpty) {
      final text = _period == StatsPeriod.all
          ? 'Henüz tamamlanan içerik yok. Detay ekranında durumu "Bitti" yap.'
          : '${_period.label} döneminde tamamlanan içerik yok. Detay '
              'ekranında durumu "Bitti" yap.';
      return Text(
        text,
        key: const Key('monthly-chart-empty'),
        style: const TextStyle(color: AppColors.textSecondary, height: 1.5),
      );
    }
    return SizedBox(
      height: 170,
      child: _BarChart(
        labels: [for (final m in stats.monthly) _monthNames[m.month - 1]],
        values: [for (final m in stats.monthly) m.count],
      ),
    );
  }

  /// Kütüphanedeki içeriklerin türlerine göre dağılımı (ilk 4 + Diğer).
  Widget _genreChart(LibraryStats stats) {
    if (stats.genres.isEmpty) {
      return Text(
        _period == StatsPeriod.all
            ? 'Tür bilgisi yok.'
            : '${_period.label} döneminde tür bilgisi yok.',
        key: const Key('genre-chart-empty'),
        style: const TextStyle(color: AppColors.textSecondary),
      );
    }
    final top = stats.topGenres(4);
    final total = top.fold<int>(0, (s, g) => s + g.count);
    final genres = <_Genre>[
      for (var i = 0; i < top.length; i++)
        _Genre(top[i].name, top[i].count, _genreColors[i]),
    ];

    return Row(
      children: [
        SizedBox(
          width: 130,
          height: 130,
          child: CustomPaint(painter: _DonutPainter(genres)),
        ),
        const SizedBox(width: 20),
        Expanded(
          child: Column(
            children: [
              for (final g in genres)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                            color: g.color, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(g.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13)),
                      ),
                      Text(
                        '%${(g.count * 100 / total).round()}',
                        style: const TextStyle(
                            fontSize: 13, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Genre {
  const _Genre(this.name, this.count, this.color);
  final String name;
  final int count;
  final Color color;
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.value,
    required this.done,
    required this.label,
    required this.color,
  });

  final int value;
  final int done;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$value',
            style: TextStyle(
                fontSize: 30, fontWeight: FontWeight.w900, color: color),
          ),
          Text(label, style: const TextStyle(fontSize: 12)),
          Text(
            '$done bitti',
            style:
                const TextStyle(fontSize: 11, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _BarChart extends StatelessWidget {
  const _BarChart({required this.labels, required this.values});

  final List<String> labels;
  final List<int> values;

  @override
  Widget build(BuildContext context) {
    final maxValue = math.max(1, values.reduce(math.max));
    final hPad = values.length > 6 ? 2.0 : 6.0;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < values.length; i++)
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: hPad),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    '${values[i]}',
                    style: TextStyle(
                      fontSize: 10,
                      color: i == values.length - 1
                          ? Colors.white
                          : AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Flexible(
                    child: FractionallySizedBox(
                      heightFactor: math.max(0.02, values[i] / maxValue),
                      child: Container(
                        decoration: BoxDecoration(
                          color: i == values.length - 1
                              ? AppColors.red
                              : AppColors.redDark,
                          borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      labels[i],
                      maxLines: 1,
                      style: const TextStyle(
                          fontSize: 10, color: AppColors.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.genres);

  final List<_Genre> genres;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.shortestSide * 0.18;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: size.shortestSide / 2 - stroke / 2,
    );
    final total = genres.fold<int>(0, (sum, g) => sum + g.count);
    if (total == 0) return;
    final gap = genres.length > 1 ? 0.03 : 0.0;
    var start = -math.pi / 2;
    for (final g in genres) {
      final sweep = 2 * math.pi * g.count / total;
      canvas.drawArc(
        rect,
        start + gap,
        sweep - 2 * gap,
        false,
        Paint()
          ..color = g.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) => true;
}
