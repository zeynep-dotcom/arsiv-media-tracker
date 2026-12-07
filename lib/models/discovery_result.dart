import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/models/discovery_request.dart';

/// [RecommendationService.recommendFrom] cevabının durumu. Sonuç ekranı
/// her durumu ayrı mesajla gösterir.
enum DiscoveryStatus {
  /// En az bir öneri var.
  success,

  /// Kaynağın türleri ortak tür tablosunda (GenreMap) karşılık bulmadı;
  /// hedef alanda arama yapılamadı.
  genreNotFound,

  /// Arama yapıldı ama kaynakla doğrulanmış ortak türü olan, kütüphanede
  /// bulunmayan aday çıkmadı.
  noMatch,

  /// Hedef alanın servisi hiçbir türde cevap veremedi; "Tekrar dene"
  /// aynı isteği yeniler.
  serviceError,
}

/// Önerilen bir içerik ve neden önerildiğinin kanıtı.
class DiscoveryMatch {
  const DiscoveryMatch({
    required this.item,
    required this.matchedGenres,
    required this.score,
  });

  /// Önerilen içerik (hedef alandan).
  final ContentItem item;

  /// Kaynakla ortak türler, GenreMap etiketleriyle ("Savaş"), kaynaktaki
  /// sırayla. Boş olamaz: her tür adayın kendi verisinde bulunur.
  final List<String> matchedGenres;

  /// 0-1 arası sıralama puanı: %70 tür uyumu + %30 API puanı.
  final double score;
}

/// "Bu içerikten keşfet" cevabı (Hafta 7 · Ahmet).
class DiscoveryResult {
  const DiscoveryResult({
    required this.request,
    required this.status,
    this.matches = const [],
    this.sourceGenres = const [],
    this.errorMessage,
  });

  /// Bu cevabın ait olduğu istek. Kullanıcı bu arada kaynağı ya da hedefi
  /// değiştirdiyse (`result.request != güncelİstek`) sonuç gösterilmez.
  final DiscoveryRequest request;

  final DiscoveryStatus status;

  /// En fazla 6 öneri, iyiden kötüye. [status] success değilse boş.
  final List<DiscoveryMatch> matches;

  /// Kaynağın ortak tür tablosundaki türleri (aramada kullanılanlar).
  final List<String> sourceGenres;

  /// [DiscoveryStatus.serviceError] için servisin hata mesajı.
  final String? errorMessage;

  ContentItem get source => request.sourceItem;
  ContentType get target => request.targetType;

  /// Sonuç ekranı başlığı: "Cephe Yolculuğu filminden kitap önerileri".
  String get headline =>
      '${source.title} ${_fromWord(source.type)} '
      '${target.label.toLowerCase()} önerileri';

  /// Kaynak ve hedef kısaca: "Film → Kitap".
  String get route => '${source.type.label} → ${target.label}';

  /// "Neden önerildi?" metni, gerçek kaynak adı ve doğrulanmış ortak türle:
  /// "Seçtiğin “Cephe Yolculuğu” filmiyle ortak Savaş temasında."
  String explanationFor(DiscoveryMatch match) {
    final genres = match.matchedGenres;
    final joined = genres.length == 1
        ? genres.first
        : '${genres.sublist(0, genres.length - 1).join(', ')} ve '
              '${genres.last}';
    final theme = genres.length == 1 ? 'temasında' : 'temalarında';
    return 'Seçtiğin “${source.title}” ${_withWord(source.type)} '
        'ortak $joined $theme.';
  }

  // ContentType'a dizi eklense de çalışsın diye switch yerine tablo.
  static const _from = {
    ContentType.film: 'filminden',
    ContentType.book: 'kitabından',
    ContentType.game: 'oyunundan',
  };
  static const _with = {
    ContentType.film: 'filmiyle',
    ContentType.book: 'kitabıyla',
    ContentType.game: 'oyunuyla',
  };

  static String _fromWord(ContentType type) => _from[type] ?? 'içeriğinden';

  static String _withWord(ContentType type) => _with[type] ?? 'içeriğiyle';
}
