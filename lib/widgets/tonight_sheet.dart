import 'package:flutter/material.dart';

import 'package:arsiv_app/core/config/genre_map.dart';
import 'package:arsiv_app/core/theme/app_theme.dart';
import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/services/app_services.dart';
import 'package:arsiv_app/services/library_store.dart';
import 'package:arsiv_app/services/tmdb_service.dart';
import 'package:arsiv_app/services/user_preferences.dart';
import 'package:arsiv_app/widgets/content_card.dart';
import 'package:arsiv_app/widgets/poster_art.dart';

/// "Bu akşam ne izlesem?" alan seçimi.
enum TonightMediaKind {
  film('Film'),
  tv('Dizi');

  const TonightMediaKind(this.label);
  final String label;
}

/// "Bu akşam ne izlesem?" süre seçimi.
enum TonightDuration {
  upTo90("90 dk'ya kadar", 90),
  upTo120('2 saate kadar', 120),
  any('Fark etmez', null);

  const TonightDuration(this.label, this.maxMinutes);
  final String label;
  final int? maxMinutes;
}

/// Saf Dart eleme ve başlangıç türü yardımcıları (Hafta 8 · Ali Kağan).
class TonightPicker {
  const TonightPicker._();

  static const int batchSize = 3;

  /// Kullanıcının tür tercihlerinden (`favoriteGenres`) ilk geçerli [Genre]'ı
  /// ön seçili tür olarak döndürür; yoksa null ("Tümü").
  static Genre? initialGenre(Iterable<String> favoriteGenres) {
    for (final raw in favoriteGenres) {
      final matched = GenreMap.match(raw);
      if (matched != null) return matched;
    }
    return null;
  }

  /// Adaylardan kütüphanede bulunanları, gizlenenleri (`hiddenIds`), daha önce
  /// gösterilenleri (`shownIds`) ve tekrarları eler.
  static List<ContentItem> filterEligible(
    Iterable<ContentItem> candidates, {
    Set<String> libraryIds = const {},
    Set<String> hiddenIds = const {},
    Set<String> shownIds = const {},
  }) {
    final seen = <String>{};
    final result = <ContentItem>[];
    for (final item in candidates) {
      if (libraryIds.contains(item.id)) continue;
      if (hiddenIds.contains(item.id)) continue;
      if (shownIds.contains(item.id)) continue;
      if (seen.add(item.id)) result.add(item);
    }
    return result;
  }
}

/// Keşfet ekranından "Bu akşam ne izlesem?" alt panelini açar.
Future<void> showTonightSheet(
  BuildContext context, {
  TmdbService? service,
  Set<String> hiddenIds = const {},
  Set<String> Function()? hiddenIdsProvider,
  List<String>? favoriteGenres,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.background,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.88,
      child: TonightSheet(
        service: service,
        hiddenIds: hiddenIds,
        hiddenIdsProvider: hiddenIdsProvider,
        favoriteGenres: favoriteGenres,
      ),
    ),
  );
}

/// Keşfet ekranındaki "Bu akşam ne izlesem?" düğmesi (Hafta 8 · Ali Kağan).
class TonightTriggerButton extends StatelessWidget {
  const TonightTriggerButton({
    super.key,
    this.service,
    this.hiddenIds = const {},
    this.hiddenIdsProvider,
  });

  final TmdbService? service;
  final Set<String> hiddenIds;
  final Set<String> Function()? hiddenIdsProvider;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: const Key('tonight-trigger-button'),
        borderRadius: BorderRadius.circular(14),
        onTap: () => showTonightSheet(
          context,
          service: service,
          hiddenIds: hiddenIds,
          hiddenIdsProvider: hiddenIdsProvider,
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.divider),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.red.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.auto_awesome,
                  color: AppColors.red,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Bu akşam ne izlesem?',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Sürene ve ruh haline göre 3 hızlı öneri',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Bu akşam ne izlesem?" alttan açılan paneli (Hafta 8 · Ali Kağan).
///
/// Süre (`90 dk'ya kadar` / `2 saate kadar` / `Fark etmez`), alan (`Film` /
/// `Dizi`) ve tür (tercihlerden ön seçili) filtreleriyle TMDB'den 3 öneri
/// getirir; kütüphanedeki ve gizlenen içerikleri eler.
class TonightSheet extends StatefulWidget {
  const TonightSheet({
    super.key,
    this.service,
    this.hiddenIds = const {},
    this.hiddenIdsProvider,
    this.favoriteGenres,
  });

  /// Testlerde sahte [TmdbService] vermek için; yoksa [AppServices.films]
  /// bir [TmdbService] ise o kullanılır.
  final TmdbService? service;

  /// Gizlenen öneri kimlikleri (Ahmet/Akif'in `DismissedStore`'u bağlanabilir).
  final Set<String> hiddenIds;

  /// Güncel gizlenen kimlikleri dinamik okumak için isteğe bağlı sağlayıcı.
  final Set<String> Function()? hiddenIdsProvider;

  /// Testlerde ön seçili tür tercihi vermek için; yoksa [UserPreferences].
  final List<String>? favoriteGenres;

  @override
  State<TonightSheet> createState() => _TonightSheetState();
}

class _TonightSheetState extends State<TonightSheet> {
  TonightMediaKind _kind = TonightMediaKind.film;
  TonightDuration _duration = TonightDuration.upTo90;
  Genre? _genre;

  final List<ContentItem> _pool = [];
  final Set<String> _shownIds = {};
  final Map<String, List<TonightWatchProvider>> _providers = {};

  List<ContentItem> _visible = const [];
  int _page = 0;
  bool _hasMore = true;
  bool _loading = true;
  bool _exhausted = false;
  String? _error;
  int _requestId = 0;

  TmdbService? get _tmdb {
    if (widget.service != null) return widget.service;
    final current = AppServices.films;
    return current is TmdbService ? current : null;
  }

  Set<String> get _libraryIds =>
      {for (final e in LibraryStore.instance.entries) e.item.id};

  Set<String> get _hiddenIds => {
        ...widget.hiddenIds,
        ...?widget.hiddenIdsProvider?.call(),
      };

  @override
  void initState() {
    super.initState();
    final prefs =
        widget.favoriteGenres ?? UserPreferences.instance.favoriteGenres;
    _genre = TonightPicker.initialGenre(prefs);
    LibraryStore.instance.addListener(_onLibraryChanged);
    _reload();
  }

  @override
  void dispose() {
    LibraryStore.instance.removeListener(_onLibraryChanged);
    super.dispose();
  }

  void _onLibraryChanged() {
    if (!mounted) return;
    final libIds = _libraryIds;
    if (_visible.any((i) => libIds.contains(i.id))) {
      setState(() {
        _visible = _visible.where((i) => !libIds.contains(i.id)).toList();
      });
    }
  }

  Future<void> _reload() async {
    final id = ++_requestId;
    setState(() {
      _pool.clear();
      _shownIds.clear();
      _visible = const [];
      _page = 0;
      _hasMore = true;
      _loading = true;
      _exhausted = false;
      _error = null;
    });
    await _loadNextBatch(id);
  }

  Future<void> _showMore() async {
    final id = ++_requestId;
    for (final item in _visible) {
      _shownIds.add(item.id);
    }
    setState(() {
      _loading = true;
      _exhausted = false;
      _error = null;
    });
    await _loadNextBatch(id);
  }

  Future<void> _loadNextBatch(int requestId) async {
    final tmdb = _tmdb;
    if (tmdb == null) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _loading = false;
        _error = 'TMDB servisi kullanılamıyor.';
      });
      return;
    }

    try {
      var eligible = _currentEligible();
      // En fazla 2 sayfa çekerek 3 uygun aday toplamaya çalış.
      var fetches = 0;
      while (eligible.length < TonightPicker.batchSize &&
          _hasMore &&
          fetches < 2) {
        fetches++;
        final nextPage = _page + 1;
        final fetched = await tmdb.discoverTonight(
          tv: _kind == TonightMediaKind.tv,
          genre: _genre,
          maxRuntimeMinutes: _duration.maxMinutes,
          page: nextPage,
        );
        if (!mounted || requestId != _requestId) return;
        _page = nextPage;
        if (fetched.isEmpty) {
          _hasMore = false;
        } else {
          _pool.addAll(fetched);
        }
        eligible = _currentEligible();
      }

      if (!mounted || requestId != _requestId) return;
      final nextBatch = eligible.take(TonightPicker.batchSize).toList();
      setState(() {
        _visible = nextBatch;
        _loading = false;
        _exhausted = nextBatch.isEmpty && _shownIds.isNotEmpty;
      });
      _loadProvidersFor(nextBatch, tmdb, requestId);
    } catch (e) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  List<ContentItem> _currentEligible() => TonightPicker.filterEligible(
        _pool,
        libraryIds: _libraryIds,
        hiddenIds: _hiddenIds,
        shownIds: _shownIds,
      );

  Future<void> _loadProvidersFor(
    List<ContentItem> items,
    TmdbService tmdb,
    int requestId,
  ) async {
    final pending = items.where((i) => !_providers.containsKey(i.id)).toList();
    if (pending.isEmpty) return;
    final pairs = await Future.wait(
      pending.map((item) async {
        try {
          final list = await tmdb.getTonightWatchProviders(item);
          return MapEntry(item.id, list);
        } catch (_) {
          return MapEntry(item.id, const <TonightWatchProvider>[]);
        }
      }),
    );
    if (!mounted || requestId != _requestId) return;
    setState(() {
      for (final entry in pairs) {
        _providers[entry.key] = entry.value;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Bu akşam ne izlesem?',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close),
                tooltip: 'Kapat',
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Alan',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: [
                  for (final kind in TonightMediaKind.values)
                    _FilterChip(
                      label: kind.label,
                      selected: _kind == kind,
                      onSelected: () {
                        if (_kind == kind) return;
                        setState(() => _kind = kind);
                        _reload();
                      },
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                _kind == TonightMediaKind.tv ? 'Bölüm süresi' : 'Süre',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final duration in TonightDuration.values)
                    _FilterChip(
                      label: duration.label,
                      selected: _duration == duration,
                      onSelected: () {
                        if (_duration == duration) return;
                        setState(() => _duration = duration);
                        _reload();
                      },
                    ),
                ],
              ),
              const SizedBox(height: 10),
              const Text(
                'Tür',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 6),
            ],
          ),
        ),
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _FilterChip(
                  label: 'Tümü',
                  selected: _genre == null,
                  onSelected: () {
                    if (_genre == null) return;
                    setState(() => _genre = null);
                    _reload();
                  },
                ),
              ),
              for (final genre in GenreMap.all)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _FilterChip(
                    label: genre.label,
                    selected: _genre?.tmdbId == genre.tmdbId,
                    onSelected: () {
                      if (_genre?.tmdbId == genre.tmdbId) return;
                      setState(() => _genre = genre);
                      _reload();
                    },
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Divider(height: 1),
        Expanded(child: _buildResults()),
      ],
    );
  }

  Widget _buildResults() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.red),
      );
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Öneriler yüklenemedi.\n$_error',
                key: const Key('tonight-error'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _reload,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Tekrar dene'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.red,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_visible.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _exhausted
                    ? 'Bu filtrelerde gösterilecek başka öneri kalmadı.'
                    : 'Bu filtrelerle uygun yeni öneri bulunamadı.\n'
                        'Süreyi "Fark etmez" yapabilir ya da farklı bir tür '
                        'seçebilirsin.',
                key: const Key('tonight-empty'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  height: 1.5,
                ),
              ),
              if (_exhausted) ...[
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: _reload,
                  child: const Text('Başa dön'),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        for (final item in _visible) ...[
          _TonightCard(
            item: item,
            providers: _providers[item.id] ?? const [],
          ),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 4),
        SizedBox(
          width: double.infinity,
          height: 44,
          child: OutlinedButton.icon(
            key: const Key('tonight-show-more'),
            onPressed: _showMore,
            icon: const Icon(Icons.shuffle, size: 18),
            label: const Text('Başka göster'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              backgroundColor: AppColors.card,
              side: const BorderSide(color: AppColors.divider),
              textStyle: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TonightCard extends StatelessWidget {
  const _TonightCard({required this.item, required this.providers});

  final ContentItem item;
  final List<TonightWatchProvider> providers;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => openDetail(context, item),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 60,
                height: 86,
                child: PosterArt(item: item, borderRadius: 8),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (item.shortInfo.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        item.shortInfo,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                    if (item.genres.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        item.genres.join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                    if (providers.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final p in providers.take(3))
                            _ProviderBadge(provider: p),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.chevron_right,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProviderBadge extends StatelessWidget {
  const _ProviderBadge({required this.provider});

  final TonightWatchProvider provider;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.cardHigh,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (provider.logoUrl != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Image.network(
                provider.logoUrl!,
                width: 16,
                height: 16,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const Icon(
                  Icons.tv,
                  size: 14,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            const SizedBox(width: 4),
          ] else ...[
            const Icon(Icons.tv, size: 14, color: AppColors.textSecondary),
            const SizedBox(width: 4),
          ],
          Text(
            provider.name,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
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
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: selected ? Colors.black : Colors.white,
      ),
      selectedColor: Colors.white,
      backgroundColor: AppColors.background,
      side: BorderSide(color: selected ? Colors.white : AppColors.divider),
      shape: const StadiumBorder(),
      visualDensity: VisualDensity.compact,
    );
  }
}
