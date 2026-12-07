import 'package:flutter_test/flutter_test.dart';

import 'package:arsiv_app/core/config/genre_map.dart';
import 'package:arsiv_app/core/text_normalizer.dart';

void main() {
  group('normalize', () {
    test('büyük/küçük harf ve Türkçe İ / ı', () {
      expect(normalize('Sefiller'), 'sefiller');
      expect(normalize('SEFİLLER'), 'sefiller');
      expect(normalize('ISIK'), 'isik');
      expect(normalize('Işık'), 'isik');
      expect(normalize('ışık'), normalize('IŞIK'));
    });

    test('Türkçe ve diğer aksanlı harfler sadeleşir', () {
      expect(normalize('Çalıkuşu'), 'calikusu');
      expect(normalize('Öğretmen Üzgün'), 'ogretmen uzgun');
      expect(normalize('Kâğıt'), 'kagit');
      expect(normalize('Les Misérables'), 'les miserables');
      expect(normalize('Pokémon'), 'pokemon');
      expect(normalize('Straße'), 'strasse');
      // Ayrık yazılmış aksan işareti ("e" + birleşik ´).
      expect(normalize('Pokémon'), 'pokemon');
    });

    test('kesme işareti silinir, diğer noktalama boşluk olur', () {
      expect(normalize("Ender's Game"), 'enders game');
      expect(normalize('Türkiye’de'), 'turkiyede');
      expect(
        normalize('Harry Potter: Felsefe Taşı!'),
        'harry potter felsefe tasi',
      );
      expect(normalize('Bilim-kurgu'), 'bilim kurgu');
      expect(normalize('"Dune" (1965)'), 'dune 1965');
      expect(normalize('Star Wars — Episode IV'), 'star wars episode iv');
    });

    test('boşluklar sadeleşir, rakam ve Latin dışı harfler korunur', () {
      expect(normalize('  Yüzüklerin   Efendisi \n'), 'yuzuklerin efendisi');
      expect(normalize('1984'), '1984');
      expect(normalize('Final Fantasy VII'), 'final fantasy vii');
      expect(normalize('ナルト'), 'ナルト');
      expect(normalize('Война и мир'), 'война и мир');
    });

    test('boş ya da yalnızca noktalama boş metin döner', () {
      expect(normalize(''), '');
      expect(normalize('   '), '');
      expect(normalize('?!.,'), '');
    });

    test('aynı metni iki kez normalize etmek sonucu değiştirmez', () {
      for (final text in ['Çalıkuşu', "Ender's Game", 'SEFİLLER', 'Kâğıt']) {
        expect(normalize(normalize(text)), normalize(text));
      }
    });
  });

  group('normalizedContains', () {
    test('Türkçe karakterden bağımsız arar', () {
      expect(normalizedContains('Sefiller', 'sefil'), isTrue);
      expect(normalizedContains('Çalıkuşu', 'calik'), isTrue);
      expect(normalizedContains('Les Misérables', 'MISER'), isTrue);
      expect(normalizedContains('Dune', 'çöl'), isFalse);
      expect(normalizedContains('Dune', ''), isTrue);
    });
  });

  group('GenreMap ortak normalize ile eşleşir', () {
    test('noktalama ve Türkçe karakter farkına rağmen tür bulunur', () {
      expect(GenreMap.match('Bilim-Kurgu')?.label, 'Bilim kurgu');
      expect(GenreMap.match('GERİLİM')?.label, 'Gerilim');
      expect(GenreMap.match('gerilim')?.label, 'Gerilim');
      expect(GenreMap.match('Sci-Fi')?.label, 'Bilim kurgu');
      expect(GenreMap.match('Komedi!')?.label, 'Komedi');
    });
  });
}
