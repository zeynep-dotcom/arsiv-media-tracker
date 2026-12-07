import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:arsiv_app/models/guide_section.dart';

/// Kılavuz indeksini uygulamanın içinden (assets) okur.
///
/// İndeks `tool/build_guide_index.dart` ile üretilip uygulamaya gömülür;
/// okumak için internet gerekmez. Dosya bir kez okunur, sonra bellekten
/// verilir. Kılavuz asistanı (GuideSearchService) ve Kılavuz ekranı bölümleri
/// buradan alır.
class GuideRepository {
  GuideRepository._();

  static const assetPath = 'assets/guide/guide_index.json';

  static Future<GuideIndex>? _cache;

  /// İndeksi yükler. Testte farklı bir [bundle] verilebilir.
  static Future<GuideIndex> load({AssetBundle? bundle}) {
    if (bundle != null) return _read(bundle);
    return _cache ??= _read(rootBundle);
  }

  static Future<GuideIndex> _read(AssetBundle bundle) async =>
      GuideIndex.parse(await bundle.loadString(assetPath));

  /// Testler için önbelleği boşaltır.
  @visibleForTesting
  static void clearCache() => _cache = null;
}
