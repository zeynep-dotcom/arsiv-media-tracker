import 'dart:math' as math;

import 'package:arsiv_app/core/text_normalizer.dart';
import 'package:arsiv_app/models/guide_section.dart';
import 'package:arsiv_app/services/guide_repository.dart';

/// Arama sonucundaki bir bölüm ve puanı.
class GuideHit {
  const GuideHit(this.section, this.score);
  final GuideSection section;
  final double score;
}

/// Asistanın cevabı. [found] false ise "Bu konu kılavuzda yok" gösterilir.
class GuideAnswer {
  const GuideAnswer(this.hits);
  const GuideAnswer.notFound() : hits = const [];

  /// En iyi en fazla 3 bölüm, puana göre sıralı.
  final List<GuideHit> hits;

  bool get found => hits.isNotEmpty;

  /// Cevap balonunda gösterilecek bölüm.
  GuideSection? get best => found ? hits.first.section : null;

  /// Cevabın altındaki "ilgili bölüm" çipleri (en fazla 2).
  List<GuideSection> get related =>
      hits.skip(1).take(2).map((h) => h.section).toList();
}

/// Kılavuz arama servisi (Abdulkadir): soruya en uygun kılavuz bölümlerini
/// BM25 ile bulur. Tamamen telefonda ve internetsiz çalışır; bölümleri
/// Akif'in GuideRepository'sinden alır.
///
/// 1. Soru ve bölümler Ahmet'in [normalize] fonksiyonuyla sadeleştirilir.
/// 2. "nasıl, ne, neden" gibi soru ve bağlaç kelimeleri atılır.
/// 3. Türkçe ekler için her kelimenin ilk 5 harfi kullanılır
///    ("koleksiyonu", "koleksiyonlar" → "kolek").
/// 4. Başlık ×3, örnek sorular ×2, metin ×1 ağırlıkla BM25 puanı hesaplanır.
/// 5. En iyi puan [minScore]'un altındaysa "Bu konu kılavuzda yok" döner.
class GuideSearchService {
  GuideSearchService({
    Future<GuideIndex> Function()? loadIndex,
    this.minScore = defaultMinScore,
  }) : _loadIndex = loadIndex ?? GuideRepository.load;

  static final instance = GuideSearchService();

  static const notFoundMessage = 'Bu konu kılavuzda yok';
  static const maxResults = 3;

  /// Bu puanın altındaki en iyi sonuç "kılavuzda yok" sayılır. Zeynep'in
  /// 30 soruluk test setiyle ayarlanır.
  static const defaultMinScore = 1.0;

  static const titleWeight = 3.0;
  static const questionWeight = 2.0;
  static const textWeight = 1.0;

  final double minScore;
  final Future<GuideIndex> Function() _loadIndex;
  Future<_Bm25Index>? _index;

  Future<GuideAnswer> search(String question) async {
    final terms = tokenize(question).toSet();
    if (terms.isEmpty) return const GuideAnswer.notFound();

    // İndeks bir kez hazırlanır; sonraki sorular bellekten cevaplanır.
    final index = await (_index ??= _loadIndex().then(_Bm25Index.new));
    final hits = index.rank(terms)..removeWhere((h) => h.score <= 0);
    if (hits.isEmpty || hits.first.score < minScore) {
      return const GuideAnswer.notFound();
    }
    return GuideAnswer(hits.take(maxResults).toList());
  }

  /// Metni aranabilir kelime köklerine çevirir.
  /// "Koleksiyon nasıl silinir?" → ["kolek", "silin"]
  static List<String> tokenize(String text) => [
        for (final word in normalize(text).split(' '))
          if (word.length >= 2 && !stopWords.contains(word)) _stem(word),
      ];

  static String _stem(String word) =>
      word.length > 5 ? word.substring(0, 5) : word;

  /// Puanlamaya katılmayan soru ve bağlaç kelimeleri (normalize edilmiş).
  static const stopWords = {
    'nasil', 'ne', 'neden', 'niye', 'nicin', 'nerede', 'nereden', 'nereye',
    'hangi', 'kac', 'kim', 'mi', 'mu', 'misin', 'miyim', 'midir', 'mudur',
    'ben', 'benim', 'beni', 'bana', 'sen', 'bir', 'bu', 'su', 'o', 've',
    'ile', 'de', 'da', 'icin', 'gibi', 'ya', 'veya', 'ama', 'ki', 'daha',
    'cok', 'en', 'olur', 'olarak', 'sey', 'yapabilirim', 'yapilir',
    'yaparim', 'ederim', 'edilir', 'istiyorum', 'acaba', 'lutfen',
  };
}

/// Bölümlerin kelime sıklıkları ve BM25 hesabı.
class _Bm25Index {
  _Bm25Index(GuideIndex guide) {
    for (final section in guide.sections) {
      final tf = <String, double>{};
      void add(String text, double weight) {
        for (final term in GuideSearchService.tokenize(text)) {
          tf[term] = (tf[term] ?? 0) + weight;
        }
      }

      add(section.title, GuideSearchService.titleWeight);
      for (final q in section.questions) {
        add(q, GuideSearchService.questionWeight);
      }
      add(section.text, GuideSearchService.textWeight);
           final strong = {
        ...GuideSearchService.tokenize(section.title),
        for (final q in section.questions) ...GuideSearchService.tokenize(q),
      };
      _docs.add(
          _Doc(section, tf, tf.values.fold(0.0, (a, b) => a + b), strong));
      for (final term in tf.keys) {
        _df[term] = (_df[term] ?? 0) + 1;
      }
    }
    _avgLength = _docs.isEmpty
        ? 1
        : _docs.fold(0.0, (sum, d) => sum + d.length) / _docs.length;
  }

  static const _k1 = 1.2;
  static const _b = 0.75;
  static const _textOnlyFactor = 0.5;

  final _docs = <_Doc>[];
  final _df = <String, int>{};
  late final double _avgLength;

  /// Bütün bölümleri puanlar, büyükten küçüğe sıralar.
  List<GuideHit> rank(Set<String> terms) {
    final n = _docs.length;
    final hits = <GuideHit>[];
    for (final doc in _docs) {
      var score = 0.0;
      final norm = 1 - _b + _b * doc.length / _avgLength;
      for (final term in terms) {
        final tf = doc.tf[term];
        if (tf == null) continue;
        final df = _df[term]!;
        final idf = math.log(1 + (n - df + 0.5) / (df + 0.5));
        score += idf * tf * (_k1 + 1) / (tf + _k1 * norm);
      }
       // Yalnızca metinde geçen eşleşme zayıftır ("değişir" ≠ "değiştirmek").
      if (score > 0 && !terms.any(doc.strongTerms.contains)) {
        score *= _textOnlyFactor;
      }
      hits.add(GuideHit(doc.section, score));
    }
    hits.sort((a, b) => b.score.compareTo(a.score));
    return hits;
  }
}
class _Doc {
  const _Doc(this.section, this.tf, this.length, this.strongTerms);
  final GuideSection section;
  final Map<String, double> tf;
  final double length;

  /// Başlıkta ya da örnek sorularda geçen kelimeler.
  final Set<String> strongTerms;
}