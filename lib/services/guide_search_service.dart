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
/// bulur. Tamamen telefonda ve internetsiz çalışır; bölümleri Akif'in
/// GuideRepository'sinden alır.
///
/// ŞİMDİLİK SABİT SIRALAMA: Emir sohbet ekranını bu arayüze göre yazabilsin
/// diye gerçek bölümler sabit sırayla döner. BM25 puanlaması eklenince
/// yalnızca [search]'in içi değişecek; imza ve GuideAnswer aynı kalacak.
class GuideSearchService {
  GuideSearchService({Future<GuideIndex> Function()? loadIndex})
      : _loadIndex = loadIndex ?? GuideRepository.load;

  static final instance = GuideSearchService();

  static const notFoundMessage = 'Bu konu kılavuzda yok';
  static const maxResults = 3;

  final Future<GuideIndex> Function() _loadIndex;

  Future<GuideAnswer> search(String question) async {
    if (question.trim().length < 2) return const GuideAnswer.notFound();
    final index = await _loadIndex();

    // GEÇİCİ: örnek cevap "Koleksiyon nasıl silinir" ve iki ilgili bölüm.
    var picked = [
      for (final id in const ['b4-3', 'b4-1', 'b4-2']) ?index.byId(id),
    ];
    if (picked.isEmpty) picked = index.sections.take(maxResults).toList();

    var score = 9.0;
    return GuideAnswer([
      for (final s in picked) GuideHit(s, score /= 2),
    ]);
  }
}