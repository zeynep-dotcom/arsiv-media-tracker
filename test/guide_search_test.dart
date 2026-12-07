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
    
    test('soru kelimeleri atılır, ekler kırpılır', () {
      expect(GuideSearchService.tokenize('Koleksiyon nasıl silinir?'),
          ['kolek', 'silin']);
      expect(GuideSearchService.tokenize('KOLEKSİYONLARI'), ['kolek']);
    });

    test('farklı sorular doğru bölümü ilk sırada bulur', () async {
      Future<String?> top(String q) async =>
          (await service.search(q)).best?.id;
      expect(await top('Barkod okutarak kitap bulabilir miyim?'), 'b2-3');
      expect(await top('Sevdiğim türleri nasıl seçerim?'), 'b1-3');
      expect(await top('Yeni koleksiyon oluşturmak istiyorum'), 'b4-1');
      expect(await top('Listeme film eklemek'), 'b4-2');
    });

    test('kılavuzda olmayan konuda "kılavuzda yok" döner', () async {
      expect((await service.search('Şifremi nasıl değiştiririm?')).found,
          isFalse);
    });

    test('cevap 1 saniyenin çok altında gelir', () async {
      await service.search('koleksiyon'); // indeks bir kez hazırlansın
      final watch = Stopwatch()..start();
      for (var i = 0; i < 100; i++) {
        await service.search('Koleksiyon nasıl silinir?');
      }
      watch.stop();
      expect(watch.elapsedMilliseconds / 100, lessThan(50));
    });
  });
}
