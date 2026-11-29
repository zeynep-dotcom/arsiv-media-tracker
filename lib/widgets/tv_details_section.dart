import 'package:flutter/material.dart';

import 'package:arsiv_app/core/theme/app_theme.dart';
import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/services/app_services.dart';
import 'package:arsiv_app/services/library_store.dart';
import 'package:arsiv_app/services/tmdb_service.dart';
import 'package:arsiv_app/widgets/film_extras_section.dart';

/// Dizi detay ekranındaki sezon sayısı, bölüm sayısı, türler, kütüphane bölüm
/// ilerlemesi ("12 / 24 bölüm") ve Türkiye izleme platformları bölümü (Ali Kağan).
///
/// Yalnızca [ContentType.tv] için çalışır; Türkiye'de izleme platformu yoksa
/// platform bölümü hiç görünmez.
class TvDetailsSection extends StatefulWidget {
  const TvDetailsSection({
    super.key,
    required this.item,
    this.service,
    this.showOverview = true,
  });

  final ContentItem item;

  /// Testlerde özel [TmdbService] verilebilir; yoksa [AppServices.tv] veya
  /// [AppServices.films] bir [TmdbService] ise o kullanılır.
  final TmdbService? service;

  /// Tek başına test edilirken dizinin Türkçe özetini de gösterir;
  /// [DetailScreen] içinde üstte özet zaten yazıldığı için `false` verilir.
  final bool showOverview;

  @override
  State<TvDetailsSection> createState() => _TvDetailsSectionState();
}

class _TvDetailsSectionState extends State<TvDetailsSection> {
  late ContentItem _item = widget.item;
  List<WatchProvider> _providers = const [];

  TmdbService? get _tmdb {
    if (widget.service != null) return widget.service;
    final tv = AppServices.tv;
    if (tv is TmdbService) return tv;
    final films = AppServices.films;
    return films is TmdbService ? films : null;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant TvDetailsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item != widget.item) {
      _item = widget.item;
    }
    if (oldWidget.item.id != widget.item.id) {
      _load();
    }
  }

  static String? _seasonLabel(ContentItem item) {
    final meta = item.meta.trim();
    if (meta.toLowerCase().contains('sezon')) return meta;
    return null;
  }

  Future<void> _load() async {
    if (widget.item.type != ContentType.tv) return;
    final tmdb = _tmdb;
    if (tmdb == null) return;

    final needsDetails =
        _seasonLabel(_item) == null && (_item.length == null || _item.length! <= 0);

    final results = await Future.wait<Object?>([
      tmdb.getWatchProviders(widget.item).catchError((Object e) {
        debugPrint('[TMDB] dizi platformları alınamadı · $e');
        return const <WatchProvider>[];
      }),
      if (needsDetails)
        tmdb.getDetails(widget.item).catchError((Object e) {
          debugPrint('[TMDB] dizi detayı alınamadı · $e');
          return _item;
        }),
    ]);

    if (!mounted) return;
    setState(() {
      _providers = results[0] as List<WatchProvider>;
      if (needsDetails && results.length > 1 && results[1] is ContentItem) {
        _item = results[1] as ContentItem;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.item.type != ContentType.tv) {
      return const SizedBox.shrink();
    }

    final seasonText = _seasonLabel(_item);
    final episodeText = _item.lengthLabel;
    final genres = _item.genres;
    final overview = _item.description.trim();

    return ListenableBuilder(
      listenable: LibraryStore.instance,
      builder: (context, _) {
        final entry = LibraryStore.instance.entryFor(_item);
        final hasUnitProgress =
            entry != null && _item.length != null && _item.length! > 0;
        final progressText =
            hasUnitProgress ? _item.progressLabel(entry.progress) : null;

        final hasMetaCard = seasonText != null ||
            episodeText != null ||
            genres.isNotEmpty ||
            progressText != null ||
            (widget.showOverview && overview.isNotEmpty);

        if (!hasMetaCard && _providers.isEmpty) {
          return const SizedBox.shrink();
        }

        return Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (hasMetaCard)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.divider),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (seasonText != null || episodeText != null)
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            if (seasonText != null)
                              _InfoPill(
                                icon: Icons.layers_outlined,
                                text: seasonText,
                              ),
                            if (episodeText != null)
                              _InfoPill(
                                icon: Icons.playlist_play,
                                text: episodeText,
                              ),
                            if (progressText != null)
                              _InfoPill(
                                icon: Icons.check_circle_outline,
                                text: progressText,
                              ),
                          ],
                        )
                      else if (progressText != null)
                        _InfoPill(
                          icon: Icons.check_circle_outline,
                          text: progressText,
                        ),
                      if (genres.isNotEmpty) ...[
                        if (seasonText != null ||
                            episodeText != null ||
                            progressText != null)
                          const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            for (final genre in genres)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.cardHigh,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  genre,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textSecondary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                      if (widget.showOverview && overview.isNotEmpty) ...[
                        if (seasonText != null ||
                            episodeText != null ||
                            genres.isNotEmpty)
                          const SizedBox(height: 10),
                        Text(
                          overview,
                          style: const TextStyle(height: 1.5, fontSize: 14),
                        ),
                      ],
                    ],
                  ),
                ),
              if (hasMetaCard && _providers.isNotEmpty)
                const SizedBox(height: 16),
              if (_providers.isNotEmpty)
                WatchProvidersSection(providers: _providers),
            ],
          ),
        );
      },
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: AppColors.orange),
          const SizedBox(width: 6),
          Text(
            text,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
