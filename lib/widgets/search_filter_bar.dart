import 'package:flutter/material.dart';

import 'package:arsiv_app/core/theme/app_theme.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/models/search_filter.dart';

/// Ara ekranının filtre çubuğu (Enes, Hafta 5).
///
/// - "Filtreler" düğmesi: yıl aralığı, en düşük puan ve sıralama paneli.
/// - Tür çipleri: Tümü / Filmler / Diziler / Kitaplar / Oyunlar.
///   [ContentType.values]'tan üretilir; dizi türü (ContentType.tv) eklenince
///   "Diziler" çipi kendiliğinden görünür.
/// - Seçili filtrelerin özet çipleri ve "Temizle" butonu.
///
/// Filtre mantığı [SearchFilter]'dadır; bu widget yalnızca onu değiştirir.
class SearchFilterBar extends StatelessWidget {
  const SearchFilterBar({
    super.key,
    required this.filter,
    required this.onChanged,
  });

  final SearchFilter filter;
  final ValueChanged<SearchFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final types = <ContentType?>[null, ...ContentType.values];
    final count = filter.activeCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 36,
          child: Row(
            children: [
              // Tür çipleri kayar; "Filtreler" düğmesi sağda sabit kalır.
              Expanded(
                child: ListView.separated(
                  key: const Key('search-type-chips'),
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.only(left: 16, right: 8),
                  itemCount: types.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) {
                    final type = types[i];
                    return _TypeChip(
                      label: type?.plural ?? 'Tümü',
                      selected: filter.type == type,
                      onSelected: () => onChanged(type == null
                          ? filter.copyWith(clearType: true)
                          : filter.copyWith(type: type)),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 4, right: 12),
                child: _FilterButton(
                  count: count,
                  onPressed: () => _openSheet(context),
                ),
              ),
            ],
          ),
        ),
        if (count > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (filter.yearLabel != null)
                        _SummaryChip(
                          icon: Icons.calendar_today_outlined,
                          label: filter.yearLabel!,
                          onDeleted: () => onChanged(filter.copyWith(
                              clearMinYear: true, clearMaxYear: true)),
                        ),
                      if (filter.ratingLabel != null)
                        _SummaryChip(
                          icon: Icons.star_outline,
                          label: filter.ratingLabel!.replaceFirst('★ ', ''),
                          onDeleted: () =>
                              onChanged(filter.copyWith(minRating: 0)),
                        ),
                      if (filter.hasCustomSort)
                        _SummaryChip(
                          icon: Icons.sort,
                          label: '${filter.sort.label} sırası',
                          onDeleted: () => onChanged(
                              filter.copyWith(sort: SearchSort.popularity)),
                        ),
                    ],
                  ),
                ),
                TextButton(
                  key: const Key('search-filter-clear'),
                  onPressed: () => onChanged(filter.cleared()),
                  style: TextButton.styleFrom(foregroundColor: AppColors.red),
                  child: const Text('Temizle'),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _openSheet(BuildContext context) async {
    final result = await showModalBottomSheet<SearchFilter>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => SearchFilterSheet(initial: filter),
    );
    if (result != null && result != filter) onChanged(result);
  }
}

/// Alt panel: yıl aralığı, en düşük puan, sıralama. "Uygula" ile seçimi
/// döndürür; kapatılırsa hiçbir şey değişmez.
class SearchFilterSheet extends StatefulWidget {
  const SearchFilterSheet({super.key, required this.initial});

  final SearchFilter initial;

  @override
  State<SearchFilterSheet> createState() => _SearchFilterSheetState();
}

class _SearchFilterSheetState extends State<SearchFilterSheet> {
  late SearchFilter _draft = widget.initial;

  static int get _first => SearchFilter.firstYear;
  static int get _last => SearchFilter.lastYear;

  RangeValues get _years => RangeValues(
        (_draft.minYear ?? _first).clamp(_first, _last).toDouble(),
        (_draft.maxYear ?? _last).clamp(_first, _last).toDouble(),
      );

  void _setYears(RangeValues v) {
    final start = v.start.round();
    final end = v.end.round();
    setState(() {
      // Kaydırıcı uçtaysa o yönde sınır yok sayılır.
      _draft = _draft.copyWith(
        minYear: start > _first ? start : null,
        clearMinYear: start <= _first,
        maxYear: end < _last ? end : null,
        clearMaxYear: end >= _last,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final years = _years;
    const sectionStyle = TextStyle(fontSize: 15, fontWeight: FontWeight.w700);
    const hintStyle = TextStyle(fontSize: 12, color: AppColors.textSecondary);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.divider,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text('Filtreler',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 20),

            // Yıl aralığı
            Row(
              children: [
                const Text('Yıl aralığı', style: sectionStyle),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _draft.yearLabel ?? 'Tüm yıllar',
                    key: const Key('filter-year-label'),
                    textAlign: TextAlign.end,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            RangeSlider(
              key: const Key('filter-year-slider'),
              values: years,
              min: _first.toDouble(),
              max: _last.toDouble(),
              divisions: _last - _first,
              labels: RangeLabels(
                  '${years.start.round()}', '${years.end.round()}'),
              activeColor: AppColors.red,
              inactiveColor: AppColors.divider,
              onChanged: _setYears,
            ),
            const Text('Yılı bilinmeyen içerikler aralık seçilince gizlenir.',
                style: hintStyle),
            const SizedBox(height: 20),

            // En düşük puan
            Row(
              children: [
                const Text('En düşük puan', style: sectionStyle),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _draft.ratingLabel ?? 'Hepsi',
                    key: const Key('filter-rating-label'),
                    textAlign: TextAlign.end,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            Slider(
              key: const Key('filter-rating-slider'),
              value: _draft.minRating.clamp(0, SearchFilter.maxRating),
              max: SearchFilter.maxRating,
              divisions: (SearchFilter.maxRating * 2).round(),
              label: _draft.ratingLabel ?? 'Hepsi',
              activeColor: AppColors.gold,
              inactiveColor: AppColors.divider,
              onChanged: (v) =>
                  setState(() => _draft = _draft.copyWith(minRating: v)),
            ),
            const Text(
                '10 üzerinden. Puan seçilince puanı olmayan içerikler gizlenir.',
                style: hintStyle),
            const SizedBox(height: 20),

            // Sıralama
            const Text('Sırala', style: sectionStyle),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<SearchSort>(
                showSelectedIcon: false,
                segments: [
                  for (final s in SearchSort.values)
                    ButtonSegment(value: s, label: Text(s.label)),
                ],
                selected: {_draft.sort},
                onSelectionChanged: (set) =>
                    setState(() => _draft = _draft.copyWith(sort: set.first)),
                style: SegmentedButton.styleFrom(
                  selectedBackgroundColor: AppColors.red,
                  selectedForegroundColor: Colors.white,
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: AppColors.divider),
                ),
              ),
            ),
            const SizedBox(height: 24),

            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const Key('filter-sheet-clear'),
                    onPressed: _draft.activeCount == 0
                        ? null
                        : () => setState(() => _draft = _draft.cleared()),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: AppColors.divider),
                      minimumSize: const Size.fromHeight(46),
                    ),
                    child: const Text('Temizle'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    key: const Key('filter-sheet-apply'),
                    onPressed: () => Navigator.of(context).pop(_draft),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.red,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(46),
                    ),
                    child: const Text('Uygula'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Filtreler yüzünden hiç sonuç kalmadığında gösterilir.
class FilteredEmptyMessage extends StatelessWidget {
  const FilteredEmptyMessage({super.key, required this.onClear});

  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.filter_alt_off_outlined,
                size: 40, color: AppColors.textSecondary),
            const SizedBox(height: 12),
            const Text(
              'Bu filtrelerle sonuç yok',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            const Text(
              'Yıl aralığını genişletmeyi ya da puanı düşürmeyi dene.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: onClear,
              icon: const Icon(Icons.clear_all),
              label: const Text('Filtreleri temizle'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: AppColors.divider),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterButton extends StatelessWidget {
  const _FilterButton({required this.count, required this.onPressed});

  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final active = count > 0;
    // Küçük, sabit düğme: seçili filtre sayısını rozet olarak gösterir.
    return Badge(
      isLabelVisible: active,
      label: Text('$count'),
      backgroundColor: AppColors.red,
      child: IconButton.filled(
        key: const Key('search-filter-button'),
        tooltip: active ? 'Filtreler ($count seçili)' : 'Filtreler',
        onPressed: onPressed,
        icon: const Icon(Icons.tune, size: 18),
        style: IconButton.styleFrom(
          fixedSize: const Size(36, 36),
          minimumSize: const Size(36, 36),
          padding: EdgeInsets.zero,
          // Dokunma alanı düğmenin kendisi kadar: yanındaki tür çipini örtmez.
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          backgroundColor: active ? AppColors.gold : AppColors.card,
          foregroundColor: active ? Colors.black : Colors.white,
          side: BorderSide(color: active ? AppColors.gold : AppColors.divider),
        ),
      ),
    );
  }
}

class _TypeChip extends StatelessWidget {
  const _TypeChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => onSelected(),
      labelStyle: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: selected ? Colors.black : Colors.white,
      ),
      selectedColor: Colors.white,
      backgroundColor: AppColors.background,
      side: BorderSide(color: selected ? Colors.white : AppColors.divider),
      shape: const StadiumBorder(),
    );
  }
}

class _SummaryChip extends StatelessWidget {
  const _SummaryChip({
    required this.icon,
    required this.label,
    required this.onDeleted,
  });

  final IconData icon;
  final String label;
  final VoidCallback onDeleted;

  @override
  Widget build(BuildContext context) {
    return InputChip(
      avatar: Icon(icon, size: 14, color: AppColors.gold),
      label: Text(label),
      labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      onDeleted: onDeleted,
      deleteIcon: const Icon(Icons.close, size: 16),
      deleteButtonTooltipMessage: 'Kaldır',
      deleteIconColor: AppColors.textSecondary,
      backgroundColor: AppColors.card,
      side: const BorderSide(color: AppColors.divider),
      visualDensity: VisualDensity.compact,
      shape: const StadiumBorder(),
    );
  }
}
