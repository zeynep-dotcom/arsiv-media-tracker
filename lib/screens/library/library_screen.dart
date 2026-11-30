import 'package:flutter/material.dart';

import 'package:arsiv_app/core/theme/app_theme.dart';
import 'package:arsiv_app/models/library_entry.dart';
import 'package:arsiv_app/screens/library/collections_tab.dart';
import 'package:arsiv_app/services/library_store.dart';
import 'package:arsiv_app/widgets/library_entry_tile.dart';
import 'package:arsiv_app/widgets/library_search_bar.dart';

/// 03 · Kütüphanem: Filmler, Kitaplar, Oyunlar, Favoriler sekmeleri.
/// Sekmelerin altındaki arama çubuğuyla ada / yazara göre aranır, çiplerle
/// duruma göre filtrelenir ve sıralanır.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  /// null = Tümü
  LibraryStatus? _status;
  LibrarySort _sort = LibrarySort.recent;

  /// Arama metni burada tutulur; Koleksiyonlar sekmesine geçip dönünce
  /// arama çubuğu yeniden çizilse de yazılan kaybolmaz.
  final _searchController = TextEditingController();

  String get _query => _searchController.text;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<LibraryEntry> _apply(List<LibraryEntry> entries) =>
      LibraryStore.filterAndSort(entries,
          status: _status, sort: _sort, query: _query);

  @override
  Widget build(BuildContext context) {
    final store = LibraryStore.instance;
    return DefaultTabController(
      length: 5,
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(
                'Kütüphanem',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
              ),
            ),
            const TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              indicatorColor: AppColors.red,
              labelColor: Colors.white,
              unselectedLabelColor: AppColors.textSecondary,
              dividerColor: Colors.transparent,
              labelStyle: TextStyle(fontWeight: FontWeight.w700),
              tabs: [
                // Sekmeler türe göre ayırır; durum (izlenecek, devam eden…)
                // alttaki çiplerle seçilir.
                Tab(text: 'Filmler'),
                Tab(text: 'Kitaplar'),
                Tab(text: 'Oyunlar'),
                Tab(text: 'Favoriler'),
                Tab(text: 'Koleksiyonlar'),
              ],
            ),
            const SizedBox(height: 10),
            _HideOnCollectionsTab(
              child: Column(
                children: [
                  LibrarySearchBar(
                    controller: _searchController,
                    onChanged: (_) => setState(() {}),
                  ),
                  _ChipRow<LibraryStatus?>(
                    options: const [
                      null,
                      LibraryStatus.planned,
                      LibraryStatus.inProgress,
                      LibraryStatus.done,
                      LibraryStatus.dropped,
                    ],
                    selected: _status,
                    labelOf: (s) => switch (s) {
                      null => 'Tümü',
                      LibraryStatus.planned => 'Planlandı',
                      LibraryStatus.inProgress => 'Devam ediyor',
                      LibraryStatus.done => 'Tamamlandı',
                      LibraryStatus.dropped => 'Yarım kaldı',
                    },
                    onChanged: (s) => setState(() => _status = s),
                  ),
                  const SizedBox(height: 8),
                  _ChipRow<LibrarySort>(
                    leading: const Icon(Icons.sort,
                        size: 18, color: AppColors.textSecondary),
                    options: LibrarySort.values,
                    selected: _sort,
                    labelOf: (s) => s.label,
                    onChanged: (s) => setState(() => _sort = s),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: store,
                builder: (context, _) => TabBarView(
                  children: [
                    _EntryList(
                        entries: _apply(store.watchList()), query: _query),
                    _EntryList(
                        entries: _apply(store.readList()), query: _query),
                    _EntryList(
                        entries: _apply(store.playList()), query: _query),
                    _EntryList(
                        entries: _apply(store.favorites()), query: _query),
                    const CollectionsTab(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Durum ve sıralama çipleri içerik listelerine aittir, koleksiyonlara değil.
class _HideOnCollectionsTab extends StatelessWidget {
  const _HideOnCollectionsTab({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final controller = DefaultTabController.of(context);
    return AnimatedBuilder(
      animation: controller,
      child: child,
      builder: (_, content) => controller.index == 4
          ? const SizedBox.shrink()
          : content!,
    );
  }
}

/// Yatay kaydırmalı tek seçimli çip satırı (Keşfet'teki tür çipleriyle
/// aynı görünüm).
class _ChipRow<T> extends StatelessWidget {
  const _ChipRow({
    required this.options,
    required this.selected,
    required this.labelOf,
    required this.onChanged,
    this.leading,
  });

  final List<T> options;
  final T selected;
  final String Function(T) labelOf;
  final ValueChanged<T> onChanged;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 34,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          if (leading != null)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Center(child: leading),
            ),
          for (final option in options)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(labelOf(option)),
                selected: option == selected,
                showCheckmark: false,
                onSelected: (_) => onChanged(option),
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: option == selected ? Colors.black : Colors.white,
                ),
                selectedColor: Colors.white,
                backgroundColor: AppColors.background,
                side: BorderSide(
                  color: option == selected
                      ? Colors.white
                      : AppColors.divider,
                ),
                shape: const StadiumBorder(),
                visualDensity: VisualDensity.compact,
              ),
            ),
        ],
      ),
    );
  }
}

class _EntryList extends StatelessWidget {
  const _EntryList({required this.entries, this.query = ''});

  final List<LibraryEntry> entries;

  /// Arama yapılıyorsa boş liste "liste boş" değil "bulunamadı" demektir.
  final String query;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            query.trim().isEmpty
                ? 'Bu liste boş.\nKeşfet ekranından içerik ekleyebilirsin.'
                : 'Kütüphanende bu adla içerik yok.',
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: AppColors.textSecondary, height: 1.5),
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      itemCount: entries.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, i) => LibraryEntryTile(entry: entries[i]),
    );
  }
}
