import 'package:flutter_test/flutter_test.dart';

import 'package:arsiv_app/models/achievement.dart';
import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/models/library_entry.dart';
import 'package:arsiv_app/services/achievement_service.dart';

ContentItem _item(String id, ContentType type) => ContentItem(
      id: id,
      type: type,
      title: id,
      year: 2026,
      rating: 0,
      genres: const [],
      description: '',
      meta: '',
      artColors: const [],
    );

LibraryEntry _done(String id, ContentType type, {DateTime? at}) => LibraryEntry(
      item: _item(id, type),
      status: LibraryStatus.done,
      completedAt: at ?? DateTime(2026, 12, 1),
    );

/// [n] tane tamamlanmış [type] içeriği.
List<LibraryEntry> _many(int n, ContentType type, {DateTime? at}) => [
      for (var i = 0; i < n; i++) _done('${type.name}_$i', type, at: at),
    ];

Achievement _get(List<Achievement> list, String id) =>
    list.firstWhere((a) => a.id == id);

void main() {
  group('AchievementService', () {
    test('11 rozet var, kimlikler benzersiz; boş kütüphanede hepsi kilitli', () {
      final list = AchievementService.compute(library: const []);
      expect(list, hasLength(11));
      expect(list.map((a) => a.id).toSet(), hasLength(11));
      expect(list.every((a) => !a.unlocked && a.progress == 0), isTrue);
      expect(AchievementService.unlockedCount(list), 0);
    });

    test('İlk Adım: yalnızca tamamlanan içerik sayılır', () {
      final planned = LibraryEntry(item: _item('p', ContentType.film));
      expect(
        _get(AchievementService.compute(library: [planned]), 'ilk-adim')
            .unlocked,
        isFalse,
      );
      expect(
        _get(
          AchievementService.compute(
              library: [planned, _done('f', ContentType.film)]),
          'ilk-adim',
        ).unlocked,
        isTrue,
      );
    });

    test('Kitap Kurdu: ilerleme birimle görünür, 10 kitapta açılır', () {
      final seven = _get(
        AchievementService.compute(library: _many(7, ContentType.book)),
        'kitap-kurdu',
      );
      expect(seven.unlocked, isFalse);
      expect(seven.progressLabel, '7 / 10 kitap');
      expect(seven.ratio, closeTo(0.7, 0.001));

      final twelve = _get(
        AchievementService.compute(library: _many(12, ContentType.book)),
        'kitap-kurdu',
      );
      expect(twelve.unlocked, isTrue);
      expect(twelve.progressLabel, '10 / 10 kitap'); // hedefi aşmaz
      expect(twelve.ratio, 1);
    });

    test('Kitap Kurdu filmleri ve oyunları saymaz', () {
      final list = AchievementService.compute(library: [
        ..._many(10, ContentType.film),
        ..._many(10, ContentType.game),
      ]);
      expect(_get(list, 'kitap-kurdu').progress, 0);
      expect(_get(list, 'oyuncu-ruhu').unlocked, isTrue);
    });

    test('Üç Dünyanın Gezgini her alandan en az bir tamamlama ister', () {
      final two = AchievementService.compute(library: [
        _done('f', ContentType.film),
        _done('b', ContentType.book),
      ]);
      expect(_get(two, 'uc-dunyanin-gezgini').progressLabel, '2 / 3 alan');

      final three = AchievementService.compute(library: [
        _done('f', ContentType.film),
        _done('b', ContentType.book),
        _done('g', ContentType.game),
      ]);
      expect(_get(three, 'uc-dunyanin-gezgini').unlocked, isTrue);
    });

    test('Eleştirmen ve Tutkun her durumdaki kayıtları sayar', () {
      final library = [
        for (var i = 0; i < 20; i++)
          LibraryEntry(
            item: _item('r$i', ContentType.film),
            userRating: 7,
            favorite: i < 5,
          ),
      ];
      final list = AchievementService.compute(library: library);
      expect(_get(list, 'elestirmen').unlocked, isTrue);
      expect(_get(list, 'tutkun').unlocked, isTrue);
      expect(_get(list, 'ilk-adim').unlocked, isFalse); // hiçbiri bitmedi
    });

    test('Maraton aynı ayda 5 tamamlama ister; tarihsiz kayıt sayılmaz', () {
      final split = AchievementService.compute(library: [
        ..._many(4, ContentType.film, at: DateTime(2026, 11, 10)),
        ..._many(4, ContentType.book, at: DateTime(2026, 12, 2)),
        LibraryEntry(
          item: _item('x', ContentType.game),
          status: LibraryStatus.done, // completedAt yok
        ),
      ]);
      expect(_get(split, 'maraton').progress, 4);
      expect(_get(split, 'maraton').unlocked, isFalse);

      final sameMonth = AchievementService.compute(
        library: _many(5, ContentType.game, at: DateTime(2026, 12, 5)),
      );
      expect(_get(sameMonth, 'maraton').unlocked, isTrue);
    });

    test('Koleksiyoncu ve Hedef Avcısı verilen sayılardan hesaplanır', () {
      final list = AchievementService.compute(
        library: const [],
        collectionCount: 3,
        goalsReached: 1,
      );
      expect(_get(list, 'koleksiyoncu').unlocked, isTrue);
      expect(_get(list, 'hedef-avcisi').unlocked, isTrue);
      expect(AchievementService.unlockedCount(list), 2);
    });

    test('Arşivci kütüphanedeki tüm içerikleri sayar', () {
      final list = AchievementService.compute(library: [
        for (var i = 0; i < 50; i++) LibraryEntry(item: _item('a$i', ContentType.book)),
      ]);
      expect(_get(list, 'arsivci').unlocked, isTrue);
    });
  });
}