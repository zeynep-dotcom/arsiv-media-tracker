import 'package:flutter_test/flutter_test.dart';

import 'package:arsiv_app/services/guide_repository.dart';
import 'package:arsiv_app/services/guide_search_service.dart';

void main() {
  // Testte asset (guide_index.json) okuyabilmek için.
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(GuideRepository.clearCache);

  group('GuideSearchService arayüzü', () {
    final service = GuideSearchService();

    test('boş ya da çok kısa soruda "kılavuzda yok" döner', () async {
      expect((await service.search('')).found, isFalse);
      expect((await service.search(' a ')).found, isFalse);
      expect(GuideSearchService.notFoundMessage, 'Bu konu kılavuzda yok');
    });

    test('gerçek indeksten bölüm, kaynak etiketi ve 2 ilgili bölüm döner',
        () async {
      final answer = await service.search('Koleksiyon nasıl silinir?');

      expect(answer.found, isTrue);
      expect(answer.hits.length, lessThanOrEqualTo(GuideSearchService.maxResults));
      expect(answer.best!.id, 'b4-3');
      expect(answer.best!.text, isNotEmpty);
      expect(answer.best!.sourceLabel, startsWith('Kılavuz · Bölüm 4.3'));
      expect(answer.related, hasLength(2));
    });

    test('sonuçlar puana göre büyükten küçüğe sıralı', () async {
      final scores =
          (await service.search('koleksiyon')).hits.map((h) => h.score).toList();
      final sorted = [...scores]..sort((a, b) => b.compareTo(a));
      expect(scores, sorted);
    });
  });
}
