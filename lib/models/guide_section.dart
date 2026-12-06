import 'dart:convert';

/// Kullanım kılavuzunun bir alt bölümü (Kılavuz asistanı · Hafta 6).
///
/// Kılavuz indeksi `assets/guide/guide_index.json` dosyasında tutulur ve
/// `tool/build_guide_index.dart` ile `docs/kullanim_kilavuzu.md`
/// dosyasından üretilir. Asistan (GuideSearchService) bu bölümler içinde
/// arar; Kılavuz ekranı bölüm listesini buradan çizer.
///
/// Bu dosya Flutter'a bağlı değildir; aynı sınıfı hem uygulama hem de
/// indeksi üreten komut satırı aracı kullanır.
class GuideSection {
  const GuideSection({
    required this.id,
    required this.number,
    required this.title,
    required this.chapter,
    required this.page,
    required this.text,
    required this.questions,
  });

  /// Değişmeyen kimlik: bölüm numarasından üretilir ("4.3" → "b4-3").
  /// "Kılavuzda aç" bu kimlikle bölüme gider.
  final String id;

  /// Bölüm numarası, ekranda görünen hâliyle: "4.3".
  final String number;

  /// Alt bölümün başlığı: "Koleksiyon nasıl silinir".
  final String title;

  /// Üst bölümün adı: "Koleksiyonlar". Kılavuz ekranı gruplamak için kullanır.
  final String chapter;

  /// Kılavuz PDF'indeki sayfa numarası. 0: henüz bilinmiyor (PDF üretilmedi).
  final int page;

  /// Bölümün düz metni; asistan cevap olarak bunu olduğu gibi gösterir.
  /// Paragraflar boş satırla ayrılır, Markdown işaretleri temizlenmiştir.
  final String text;

  /// Kullanıcıların bu bölüm için sorabileceği örnek sorular (2–3 tane).
  /// Arama bunları başlık gibi yüksek ağırlıkla puanlar.
  final List<String> questions;

  /// Sayfa biliniyor mu? Bilinmiyorsa etikette sayfa gösterilmez.
  bool get hasPage => page > 0;

  /// Cevap balonundaki kaynak etiketi: "Kılavuz · Bölüm 4.3 · s. 9".
  String get sourceLabel => [
        'Kılavuz',
        'Bölüm $number',
        if (hasPage) 's. $page',
      ].join(' · ');

  /// "4.3" → "b4-3".
  static String idFor(String number) => 'b${number.replaceAll('.', '-')}';

  Map<String, dynamic> toJson() => {
        'id': id,
        'number': number,
        'title': title,
        'chapter': chapter,
        'page': page,
        'text': text,
        'questions': questions,
      };

  factory GuideSection.fromJson(Map<String, dynamic> json) {
    final number = json['number'] as String? ?? '';
    return GuideSection(
      id: json['id'] as String? ?? idFor(number),
      number: number,
      title: json['title'] as String? ?? '',
      chapter: json['chapter'] as String? ?? '',
      page: (json['page'] as num?)?.toInt() ?? 0,
      text: json['text'] as String? ?? '',
      questions: [
        for (final q in json['questions'] as List? ?? const [])
          if (q is String && q.trim().isNotEmpty) q.trim(),
      ],
    );
  }
}

/// `guide_index.json` dosyasının tamamı.
///
/// Biçim:
/// ```json
/// {
///   "version": 1,
///   "source": "docs/kullanim_kilavuzu.md",
///   "sections": [ { "id": "b4-3", "number": "4.3", ... } ]
/// }
/// ```
class GuideIndex {
  const GuideIndex({required this.sections, this.source = ''});

  /// İndeks biçiminin sürümü; alanlar değişirse artırılır.
  static const version = 1;

  /// Kılavuz sırasıyla bütün alt bölümler.
  final List<GuideSection> sections;

  /// İndeksin üretildiği Markdown dosyası.
  final String source;

  /// [id] kimlikli bölüm; yoksa null.
  GuideSection? byId(String id) {
    for (final s in sections) {
      if (s.id == id) return s;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
        'version': version,
        'source': source,
        'sections': [for (final s in sections) s.toJson()],
      };

  factory GuideIndex.fromJson(Map<String, dynamic> json) => GuideIndex(
        source: json['source'] as String? ?? '',
        sections: [
          for (final s in json['sections'] as List? ?? const [])
            if (s is Map) GuideSection.fromJson(Map<String, dynamic>.from(s)),
        ],
      );

  /// JSON metninden okur (asset ya da dosya içeriği).
  factory GuideIndex.parse(String jsonText) =>
      GuideIndex.fromJson(jsonDecode(jsonText) as Map<String, dynamic>);

  /// Dosyaya yazılacak, okunaklı JSON.
  String encode() => '${const JsonEncoder.withIndent('  ').convert(toJson())}\n';
}
