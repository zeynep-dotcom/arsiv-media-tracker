import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:arsiv_app/models/guide_section.dart';
import 'package:arsiv_app/services/guide_repository.dart';

import '../tool/build_guide_index.dart';

void main() {
  const markdown = '''
# ARŞİV Kullanım Kılavuzu

Bu giriş metni indekse girmez.

# 4 Koleksiyonlar

## 4.1 Koleksiyon oluşturmak
<!-- sayfa: 8 -->
Örnek sorular: Koleksiyon nasıl oluşturulur? | Yeni liste nasıl açarım?

**Kütüphanem** ekranında [Koleksiyonlar](#4) sekmesine geç.
İkinci satır aynı paragrafta.

![Koleksiyonlar sekmesi](img/koleksiyonlar.png)

Ad 1 ile 40 karakter arasında olmalı.

## 4.3. Koleksiyon nasıl silinir
**Örnek sorular:**
- Koleksiyon nasıl silinir?
- Listemi nasıl silerim?

Sağ üstteki menüden `Koleksiyonu sil`'i seç.

# 5 Notlar ve yıllık hedef

## 5.1 Not yazmak
Not metni.
''';

  group('buildGuideIndex', () {
    final result = buildGuideIndex(markdown, source: 'docs/k.md');
    final sections = result.index.sections;

    test('numaralı alt başlıkları bölüm yapar, üst bölüm adını taşır', () {
      expect(result.ok, isTrue);
      expect(sections.map((s) => s.number), ['4.1', '4.3', '5.1']);
      expect(sections.map((s) => s.id), ['b4-1', 'b4-3', 'b5-1']);
      expect(sections[0].title, 'Koleksiyon oluşturmak');
      expect(sections[1].title, 'Koleksiyon nasıl silinir');
      expect(sections[0].chapter, 'Koleksiyonlar');
      expect(sections[2].chapter, 'Notlar ve yıllık hedef');
      expect(result.index.source, 'docs/k.md');
    });

    test('örnek sorular tek satırda ya da madde olarak okunur', () {
      expect(sections[0].questions,
          ['Koleksiyon nasıl oluşturulur?', 'Yeni liste nasıl açarım?']);
      expect(sections[1].questions,
          ['Koleksiyon nasıl silinir?', 'Listemi nasıl silerim?']);
    });

    test('metin temizlenir: resim, yorum, kalın yazı ve bağlantı gider', () {
      expect(
        sections[0].text,
        'Kütüphanem ekranında Koleksiyonlar sekmesine geç.\n'
        'İkinci satır aynı paragrafta.\n\n'
        'Ad 1 ile 40 karakter arasında olmalı.',
      );
      expect(sections[1].text, "Sağ üstteki menüden Koleksiyonu sil'i seç.");
    });

    test('sayfa işareti okunur; yoksa 0', () {
      expect(sections[0].page, 8);
      expect(sections[1].page, 0);
    });

    test('sayfa listesi işaretlerin önüne geçer', () {
      final r = buildGuideIndex(markdown, pages: {'4.1': 10, '4.3': 11, '9.9': 1});
      expect(r.index.sections.map((s) => s.page), [10, 11, 0]);
      expect(r.warnings, contains(contains('9.9')));
    });

    test('örnek sorusu olmayan bölüm için uyarı', () {
      expect(result.warnings, contains(contains('5.1: örnek soru yok')));
    });

    test('120 kelimeden uzun bölüm için uyarı', () {
      final long = '## 1.1 Uzun\nÖrnek sorular: a? | b?\n\n${'kelime ' * 130}';
      final r = buildGuideIndex(long);
      expect(r.ok, isTrue);
      expect(r.warnings, contains(contains('130 kelime')));
    });

    test('aynı numara iki kez: hata', () {
      final r = buildGuideIndex('## 1.1 A\nmetin\n## 1.1 B\nmetin');
      expect(r.ok, isFalse);
      expect(r.errors.single, contains('1.1'));
    });

    test('hiç numaralı bölüm yoksa: hata', () {
      final r = buildGuideIndex('# Başlık\nmetin');
      expect(r.ok, isFalse);
    });
  });

  group('GuideSection', () {
    const section = GuideSection(
      id: 'b4-3',
      number: '4.3',
      title: 'Koleksiyon nasıl silinir',
      chapter: 'Koleksiyonlar',
      page: 9,
      text: 'Metin',
      questions: ['Koleksiyon nasıl silinir?'],
    );

    test('JSON gidip gelir', () {
      final copy = GuideSection.fromJson(section.toJson());
      expect(copy.toJson(), section.toJson());
    });

    test('kaynak etiketi: sayfa biliniyorsa gösterilir', () {
      expect(section.sourceLabel, 'Kılavuz · Bölüm 4.3 · s. 9');
      final noPage = GuideSection.fromJson({...section.toJson(), 'page': 0});
      expect(noPage.hasPage, isFalse);
      expect(noPage.sourceLabel, 'Kılavuz · Bölüm 4.3');
    });

    test('eksik alanlar varsayılana döner, kimlik numaradan üretilir', () {
      final s = GuideSection.fromJson({'number': '2.1'});
      expect(s.id, 'b2-1');
      expect(s.page, 0);
      expect(s.questions, isEmpty);
    });

    test('GuideIndex.byId ve encode/parse', () {
      const index = GuideIndex(sections: [section], source: 'x.md');
      final copy = GuideIndex.parse(index.encode());
      expect(copy.byId('b4-3')?.title, 'Koleksiyon nasıl silinir');
      expect(copy.byId('yok'), isNull);
      expect(copy.source, 'x.md');
    });
  });

  group('uygulamadaki indeks', () {
    test('assets/guide/guide_index.json güncel: örnek kılavuzdan yeniden '
        'üretilince aynısı çıkar', () {
      // Windows'ta git satır sonlarını \r\n yapabilir; karşılaştırmada yok say.
      String lf(String s) => s.replaceAll('\r\n', '\n');
      final indexText = lf(File('assets/guide/guide_index.json').readAsStringSync());
      final current = GuideIndex.parse(indexText);
      final rebuilt = buildGuideIndex(
        File(current.source).readAsStringSync(),
        source: current.source,
      );
      expect(rebuilt.ok, isTrue);
      expect(lf(rebuilt.index.encode()), indexText);
    });

    testWidgets('GuideRepository indeksi assets’ten internetsiz okur',
        (tester) async {
      GuideRepository.clearCache();
      final index = await tester.runAsync(GuideRepository.load);
      expect(index!.sections.length, greaterThanOrEqualTo(5));
      for (final s in index.sections) {
        expect(s.id, isNotEmpty);
        expect(s.title, isNotEmpty);
        expect(s.text, isNotEmpty);
        expect(s.questions.length, greaterThanOrEqualTo(2));
      }
      expect(index.byId('b4-3')?.title, 'Koleksiyon nasıl silinir');
    });
  });
}
