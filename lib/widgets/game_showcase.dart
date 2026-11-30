import 'package:flutter/material.dart';

import 'package:arsiv_app/core/theme/app_theme.dart';
import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/services/app_services.dart';
import 'package:arsiv_app/services/rawg_service.dart';
import 'package:arsiv_app/widgets/content_row.dart';

/// Oyun vitrini (Enes, Hafta 4): oyun Detay ekranında platform çipleri,
/// ekran görüntüsü galerisi ve "Aynı seriden" satırı.
///
/// Detay ekranına yalnızca tek satırla eklenir; tüm mantık bu dosyadadır.
/// Galeri ve seri RAWG'dan gelir; örnek veride ya da servis RAWG değilse
/// (testler) yalnızca platform çipleri görünür. Boş kalan bölüm hiç
/// gösterilmez.
class GameShowcase extends StatefulWidget {
  const GameShowcase({super.key, required this.item, this.service});

  /// Detay ekranındaki oyun. Detay yüklenince platform listesi tamamlanır.
  final ContentItem item;

  /// Verilmezse [AppServices.games] RAWG servisi ise o kullanılır.
  final RawgService? service;

  @override
  State<GameShowcase> createState() => _GameShowcaseState();
}

class _GameShowcaseState extends State<GameShowcase> {
  Future<List<String>>? _screenshots;
  Future<List<ContentItem>>? _series;

  RawgService? get _service {
    final given = widget.service;
    if (given != null) return given;
    final games = AppServices.games;
    return games is RawgService ? games : null;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant GameShowcase oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Detay gelince aynı oyun yeniden verilir; istekleri tekrarlama.
    if (oldWidget.item.id != widget.item.id) _load();
  }

  void _load() {
    final service = _service;
    if (service == null) {
      _screenshots = null;
      _series = null;
      return;
    }
    _screenshots = _safe(service.getScreenshots(widget.item), 'galeri');
    _series = _safe(service.getGameSeries(widget.item), 'seri');
  }

  /// Hata olursa bölüm sessizce gizlenir; Detay ekranının geri kalanı
  /// etkilenmez.
  Future<List<T>> _safe<T>(Future<List<T>> future, String what) =>
      future.catchError((Object e) {
        debugPrint('[Oyun vitrini] ${widget.item.id} $what alınamadı · $e');
        return <T>[];
      });

  @override
  Widget build(BuildContext context) {
    final platforms = platformsOf(widget.item);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (platforms.isNotEmpty) PlatformChips(platforms: platforms),
        FutureBuilder<List<String>>(
          future: _screenshots,
          builder: (context, snapshot) {
            final urls = snapshot.data;
            if (urls == null || urls.isEmpty) return const SizedBox.shrink();
            return ScreenshotGallery(urls: urls);
          },
        ),
        FutureBuilder<List<ContentItem>>(
          future: _series,
          builder: (context, snapshot) {
            final games = snapshot.data;
            if (games == null || games.isEmpty) return const SizedBox.shrink();
            return ContentRow(
              key: const Key('same-series-row'),
              title: 'Aynı seriden',
              items: games,
            );
          },
        ),
      ],
    );
  }

  /// Platformlar [ContentItem.meta] alanında "PC · PlayStation" biçiminde
  /// durur (RAWG listesi, RAWG detayı ve örnek veri aynı biçimi kullanır).
  static List<String> platformsOf(ContentItem item) => item.meta
      .split('·')
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty)
      .toSet()
      .toList();
}

/// "Platformlar" başlığı ve altında çipler: PC, PlayStation, Switch…
class PlatformChips extends StatelessWidget {
  const PlatformChips({super.key, required this.platforms});

  final List<String> platforms;

  static IconData iconFor(String platform) {
    final p = platform.toLowerCase();
    if (p.contains('pc') || p.contains('windows')) return Icons.computer;
    if (p.contains('playstation') ||
        p.contains('xbox') ||
        p.contains('switch') ||
        p.contains('nintendo')) {
      return Icons.sports_esports;
    }
    if (p.contains('ios') || p.contains('android')) return Icons.smartphone;
    if (p.contains('mac') || p.contains('linux')) return Icons.laptop;
    if (p.contains('tarayıcı') || p.contains('web')) return Icons.language;
    return Icons.videogame_asset;
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Platformlar',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in platforms)
                Chip(
                  avatar: Icon(iconFor(p), size: 16, color: AppColors.game),
                  label: Text(p),
                  labelStyle: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600),
                  backgroundColor: AppColors.card,
                  side: const BorderSide(color: AppColors.divider),
                  visualDensity: VisualDensity.compact,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Yatay ekran görüntüsü galerisi; dokununca tam ekran açılır.
class ScreenshotGallery extends StatelessWidget {
  const ScreenshotGallery({super.key, required this.urls});

  final List<String> urls;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
          child: Text(
            'Ekran görüntüleri (${urls.length})',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
        SizedBox(
          height: 150,
          child: ListView.separated(
            key: const Key('screenshot-gallery'),
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: urls.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, i) => GestureDetector(
              onTap: () => _open(context, i),
              child: Hero(
                tag: urls[i],
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: _NetworkShot(url: urls[i], fit: BoxFit.cover),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _open(BuildContext context, int index) {
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: Colors.black,
        pageBuilder: (_, _, _) =>
            ScreenshotViewer(urls: urls, initialIndex: index),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }
}

/// Tam ekran görüntüleyici: kaydırarak geçiş, iki parmakla yakınlaştırma,
/// "3 / 8" sayacı ve kapatma butonu.
class ScreenshotViewer extends StatefulWidget {
  const ScreenshotViewer({
    super.key,
    required this.urls,
    this.initialIndex = 0,
  });

  final List<String> urls;
  final int initialIndex;

  @override
  State<ScreenshotViewer> createState() => _ScreenshotViewerState();
}

class _ScreenshotViewerState extends State<ScreenshotViewer> {
  late final PageController _controller =
      PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          PageView.builder(
            controller: _controller,
            itemCount: widget.urls.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (_, i) => InteractiveViewer(
              maxScale: 4,
              child: Center(
                child: Hero(
                  tag: widget.urls[i],
                  child: _NetworkShot(url: widget.urls[i], fit: BoxFit.contain),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  IconButton.filled(
                    tooltip: 'Kapat',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.15),
                      foregroundColor: Colors.white,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${_index + 1} / ${widget.urls.length}',
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NetworkShot extends StatelessWidget {
  const _NetworkShot({required this.url, required this.fit});

  final String url;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    return Image.network(
      url,
      fit: fit,
      loadingBuilder: (context, child, progress) => progress == null
          ? child
          : const ColoredBox(color: AppColors.cardHigh),
      errorBuilder: (_, _, _) => const ColoredBox(
        color: AppColors.cardHigh,
        child: Center(
          child: Icon(Icons.broken_image_outlined,
              color: AppColors.textSecondary),
        ),
      ),
    );
  }
}
