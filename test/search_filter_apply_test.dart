import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/models/search_filter.dart';

ContentItem item(String id, ContentType type, {int year = 2020, double rating = 7}) =>
    ContentItem(
      id: id,
      type: type,
      title: id,
      year: year,
      rating: rating,
      genres: const [],
      description: '',
      meta: '',
      artColors: const [Color(0xFF000000), Color(0xFFFFFFFF)],
    );

List<String> ids(List<ContentItem> items) => [for (final i in items) i.id];

void main() {
  // API'den gelen sırayla: önce filmler, sonra kitaplar, sonra oyunlar.
  final f1 = item('f1', ContentType.film, year: 2008, rating: 7.7);
  final f2 = item('f2', ContentType.film, year: 2024, rating: 6.4);
  final b1 = item('b1', ContentType.book, year: 1862, rating: 9.0);
  final b2 = item('b2', ContentType.book, year: 0, rating: 0); // yıl/puan yok
  final g1 = item('g1', ContentType.game, year: 2015, rating: 9.3);
  final g2 = item('g2', ContentType.game, year: 2013, rating: 8.9);
  final all = [f1, f2, b1, b2, g1, g2];

  group('SearchFilter.apply', () {
    test('varsayılan filtre her şeyi popülerlik sırasıyla döndürür', () {
      // Her kaynağın 1. sonucu, sonra 2. sonucu (sırayla karışık).
      expect(ids(const SearchFilter().apply(all)),
          ['f1', 'b1', 'g1', 'f2', 'b2', 'g2']);
    });

    test('tek türde popülerlik API sırasını korur', () {
      expect(ids(const SearchFilter().apply([g2, g1])), ['g2', 'g1']);
    });

    test('verilen listeyi değiştirmez', () {
      final copy = [...all];
      const SearchFilter(sort: SearchSort.rating).apply(copy);
      expect(copy, all);
    });

    test('tür filtresi yalnızca o türü bırakır', () {
      expect(ids(const SearchFilter(type: ContentType.game).apply(all)),
          ['g1', 'g2']);
    });

    test('yıl aralığı uçları dahil süzer, yılı bilinmeyeni gizler', () {
      const filter = SearchFilter(minYear: 2008, maxYear: 2015);
      expect(ids(filter.apply(all)), ['f1', 'g1', 'g2']);
    });

    test('yalnızca alt sınır ya da yalnızca üst sınır çalışır', () {
      expect(ids(const SearchFilter(minYear: 2014).apply(all)), ['f2', 'g1']);
      expect(ids(const SearchFilter(maxYear: 1900).apply(all)), ['b1']);
    });

    test('en düşük puan süzer, puanı olmayanı gizler', () {
      const filter = SearchFilter(minRating: 8.9);
      expect(ids(filter.apply(all)), ['b1', 'g1', 'g2']);
    });

    test('puana göre sıralama yüksekten düşüğe', () {
      const filter = SearchFilter(sort: SearchSort.rating);
      expect(ids(filter.apply(all)), ['g1', 'b1', 'g2', 'f1', 'f2', 'b2']);
    });

    test('yıla göre sıralama yeniden eskiye, yılı bilinmeyen sonda', () {
      const filter = SearchFilter(sort: SearchSort.year);
      expect(ids(filter.apply(all)), ['f2', 'g1', 'g2', 'f1', 'b1', 'b2']);
    });

    test('filtreler ve sıralama birlikte çalışır', () {
      const filter = SearchFilter(
        minYear: 2000,
        minRating: 7,
        sort: SearchSort.year,
      );
      expect(ids(filter.apply(all)), ['g1', 'g2', 'f1']);
    });

    test('hiçbir şey uymazsa boş liste', () {
      const filter = SearchFilter(minYear: 2025, minRating: 9);
      expect(filter.apply(all), isEmpty);
    });

    test('eşit puanda API sırası korunur', () {
      final a = item('a', ContentType.film, rating: 8);
      final b = item('b', ContentType.film, rating: 8);
      expect(ids(const SearchFilter(sort: SearchSort.rating).apply([a, b])),
          ['a', 'b']);
    });
  });

  group('SearchFilter durumu', () {
    test('activeCount ve isActive', () {
      expect(const SearchFilter().activeCount, 0);
      expect(const SearchFilter().isActive, isFalse);
      expect(const SearchFilter(type: ContentType.film).isActive, isTrue);
      expect(const SearchFilter(type: ContentType.film).activeCount, 0);
      expect(
        const SearchFilter(minYear: 2000, minRating: 5, sort: SearchSort.year)
            .activeCount,
        3,
      );
    });

    test('cleared türü korur, gerisini sıfırlar', () {
      const filter = SearchFilter(
        type: ContentType.book,
        minYear: 2000,
        maxYear: 2010,
        minRating: 6,
        sort: SearchSort.rating,
      );
      expect(filter.cleared(), const SearchFilter(type: ContentType.book));
    });

    test('copyWith sınırları ve türü kaldırabilir', () {
      const filter = SearchFilter(type: ContentType.film, minYear: 2000, maxYear: 2010);
      final changed = filter.copyWith(clearType: true, clearMinYear: true);
      expect(changed.type, isNull);
      expect(changed.minYear, isNull);
      expect(changed.maxYear, 2010);
    });

    test('etiketler', () {
      expect(const SearchFilter().yearLabel, isNull);
      expect(const SearchFilter(minYear: 2010, maxYear: 2020).yearLabel,
          '2010–2020');
      expect(const SearchFilter(minYear: 2010).yearLabel, '2010 ve sonrası');
      expect(const SearchFilter(maxYear: 1999).yearLabel, '1999 ve öncesi');
      expect(const SearchFilter(minYear: 2015, maxYear: 2015).yearLabel, '2015');
      expect(const SearchFilter().ratingLabel, isNull);
      expect(const SearchFilter(minRating: 7).ratingLabel, '★ 7+');
      expect(const SearchFilter(minRating: 7.5).ratingLabel, '★ 7.5+');
    });
  });
}
