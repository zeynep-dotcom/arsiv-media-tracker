import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/models/library_entry.dart';
import 'package:arsiv_app/services/library_store.dart';
import 'package:arsiv_app/services/sample_data.dart';

void main() {
  final store = LibraryStore.instance;
  final film = SampleData.films.first;
  final book = SampleData.books.first;

  late FakeFirebaseFirestore firestore;

  setUp(() {
    store.stop();
    firestore = FakeFirebaseFirestore();
  });
  tearDown(store.stop);

  Future<void> startFor(String uid) =>
      store.start(uid, firestore.collection('users/$uid/library'));

  /// Firestore'a yazma arka planda biter; kısa bir bekleme yeterli.
  Future<Map<String, dynamic>?> docData(String path) async {
    await Future<void>.delayed(Duration.zero);
    return (await firestore.doc(path).get()).data();
  }

  group('LibraryEntry.toMap / fromMap', () {
    test('tüm alanlar korunur', () {
      const item = ContentItem(
        id: 'rawg_42',
        type: ContentType.game,
        title: 'Örnek Oyun',
        year: 2024,
        rating: 8.5,
        genres: ['Aksiyon', 'RPG'],
        description: 'Açıklama',
        meta: 'PC, PS5',
        imageUrl: 'https://ornek.com/kapak.jpg',
        artColors: [Color(0xFF112233), Color(0x80AABBCC)],
      );
      final entry = LibraryEntry(
        item: item,
        status: LibraryStatus.done,
        progress: 1,
        favorite: true,
        userRating: 9,
        addedAt: DateTime(2026, 10, 1, 12),
        completedAt: DateTime(2026, 10, 20, 18, 30),
      );

      final copy = LibraryEntry.fromMap(entry.toMap());

      expect(copy.item.id, 'rawg_42');
      expect(copy.item.type, ContentType.game);
      expect(copy.item.title, 'Örnek Oyun');
      expect(copy.item.genres, ['Aksiyon', 'RPG']);
      expect(copy.item.imageUrl, 'https://ornek.com/kapak.jpg');
      expect(copy.item.backdropUrl, isNull);
      expect(copy.item.artColors, item.artColors);
      expect(copy.status, LibraryStatus.done);
      expect(copy.progress, 1);
      expect(copy.favorite, isTrue);
      expect(copy.userRating, 9);
      expect(copy.addedAt, entry.addedAt);
      expect(copy.completedAt, entry.completedAt);
    });

    test('eksik alanlar varsayılana döner', () {
      final copy = LibraryEntry.fromMap({
        'item': {'id': 'gb_1', 'type': 'book'},
      });
      expect(copy.item.title, '');
      expect(copy.status, LibraryStatus.planned);
      expect(copy.progress, 0);
      expect(copy.userRating, isNull);
      expect(copy.completedAt, isNull);
    });
  });

  group('ContentItem detay alanları', () {
    test('copyWith yalnızca verilen alanları değiştirir', () {
      final detailed = film.copyWith(creator: 'Christopher Nolan', length: 148);
      expect(detailed.id, film.id);
      expect(detailed.title, film.title);
      expect(detailed.description, film.description);
      expect(detailed.creator, 'Christopher Nolan');
      expect(detailed.length, 148);
      expect(detailed.creatorLabel, 'Yönetmen');
      expect(detailed.lengthLabel, '148 dk');
    });

    test('kitapta sayfa, oyunda saat; değer yoksa etiket null', () {
      expect(book.copyWith(length: 412).lengthLabel, '412 sayfa');
      expect(book.creatorLabel, 'Yazar');
      expect(SampleData.games.first.copyWith(length: 25).lengthLabel,
          '25 saat');
      expect(book.lengthLabel, isNull);
    });

    test('detay alanları toMap / fromMap ile korunur', () {
      final copy = ContentItem.fromMap(
          film.copyWith(creator: 'Yönetmen Adı', length: 120).toMap());
      expect(copy.creator, 'Yönetmen Adı');
      expect(copy.length, 120);
    });
  });

  group('LibraryStore.filterAndSort', () {
    LibraryEntry entry(String title,
            {LibraryStatus status = LibraryStatus.planned,
            int? userRating,
            required DateTime addedAt}) =>
        LibraryEntry(
          item: film.copyWith(id: 'id_$title', title: title),
          status: status,
          userRating: userRating,
          addedAt: addedAt,
        );

    final a = entry('Zeta',
        status: LibraryStatus.done, userRating: 7, addedAt: DateTime(2026, 1));
    final b = entry('alfa',
        status: LibraryStatus.inProgress, addedAt: DateTime(2026, 3));
    final c = entry('Beta',
        status: LibraryStatus.done, userRating: 9, addedAt: DateTime(2026, 2));
    final all = [a, b, c];

    List<String> titles(List<LibraryEntry> list) =>
        list.map((e) => e.item.title).toList();

    test('varsayılan: tümü, en son eklenen başta', () {
      expect(titles(LibraryStore.filterAndSort(all)), ['alfa', 'Beta', 'Zeta']);
    });

    test('duruma göre filtreler', () {
      expect(
        titles(LibraryStore.filterAndSort(all, status: LibraryStatus.done)),
        ['Beta', 'Zeta'],
      );
      expect(
        LibraryStore.filterAndSort(all, status: LibraryStatus.dropped),
        isEmpty,
      );
    });

    test('puana göre: yüksek puan başta, puansız sonda', () {
      expect(
        titles(LibraryStore.filterAndSort(all, sort: LibrarySort.rating)),
        ['Beta', 'Zeta', 'alfa'],
      );
    });

    test('isme göre: büyük/küçük harf fark etmeden A-Z', () {
      expect(
        titles(LibraryStore.filterAndSort(all, sort: LibrarySort.name)),
        ['alfa', 'Beta', 'Zeta'],
      );
    });

    test('filtre ve sıralama birlikte, orijinal liste değişmez', () {
      final result = LibraryStore.filterAndSort(all,
          status: LibraryStatus.done, sort: LibrarySort.name);
      expect(titles(result), ['Beta', 'Zeta']);
      expect(titles(all), ['Zeta', 'alfa', 'Beta']);
    });
  });

  group('Kütüphanem araması (filterAndSort query)', () {
    LibraryEntry entry(String title,
            {String? creator,
            LibraryStatus status = LibraryStatus.planned,
            required DateTime addedAt}) =>
        LibraryEntry(
          item: book.copyWith(id: 'ara_$title', title: title, creator: creator),
          status: status,
          addedAt: addedAt,
        );

    final kurk = entry('Kürk Mantolu Madonna',
        creator: 'Sabahattin Ali',
        status: LibraryStatus.inProgress,
        addedAt: DateTime(2026, 3));
    final icimizdeki = entry('İçimizdeki Şeytan',
        creator: 'Sabahattin Ali',
        status: LibraryStatus.done,
        addedAt: DateTime(2026, 2));
    final dune = entry('Dune',
        creator: 'Frank Herbert', addedAt: DateTime(2026, 1));
    final yazarsiz = entry('Sefiller', addedAt: DateTime(2025, 12));
    final all = [kurk, icimizdeki, dune, yazarsiz];

    List<String> titles(List<LibraryEntry> list) =>
        list.map((e) => e.item.title).toList();

    test('boş ya da yalnızca boşluk olan arama hepsini döndürür', () {
      expect(LibraryStore.filterAndSort(all, query: ''), hasLength(4));
      expect(LibraryStore.filterAndSort(all, query: '   '), hasLength(4));
    });

    test('ada göre, büyük/küçük harf ve Türkçe karakterden bağımsız', () {
      expect(titles(LibraryStore.filterAndSort(all, query: 'kurk')),
          ['Kürk Mantolu Madonna']);
      expect(titles(LibraryStore.filterAndSort(all, query: 'İÇİMİZDEKİ')),
          ['İçimizdeki Şeytan']);
      expect(titles(LibraryStore.filterAndSort(all, query: 'icimizdeki seytan')),
          ['İçimizdeki Şeytan']);
      expect(titles(LibraryStore.filterAndSort(all, query: 'sefıller')),
          ['Sefiller']);
    });

    test('yazar / yönetmen adına göre de bulur', () {
      expect(titles(LibraryStore.filterAndSort(all, query: 'sabahattin')),
          ['Kürk Mantolu Madonna', 'İçimizdeki Şeytan']);
      expect(titles(LibraryStore.filterAndSort(all, query: 'herbert')),
          ['Dune']);
    });

    test('eşleşme yoksa boş liste', () {
      expect(LibraryStore.filterAndSort(all, query: 'interstellar'), isEmpty);
    });

    test('durum çipi ve sıralamayla birlikte çalışır', () {
      expect(
        titles(LibraryStore.filterAndSort(all,
            query: 'sabahattin', status: LibraryStatus.done)),
        ['İçimizdeki Şeytan'],
      );
      expect(
        titles(LibraryStore.filterAndSort(all,
            query: 'a', sort: LibrarySort.name)),
        ['Dune', 'İçimizdeki Şeytan', 'Kürk Mantolu Madonna'],
      );
    });

    test('searchKey metni sadeleştirir', () {
      expect(LibraryStore.searchKey('  KÜRK   Mantolu '), 'kurk mantolu');
      expect(LibraryStore.searchKey('ISPARTA'), 'isparta');
      expect(LibraryStore.searchKey('Çağrı Öğüt'), 'cagri ogut');
    });
  });

  group('LibraryStore Firestore eşitlemesi', () {
    test('eklenen içerik users/{uid}/library/{itemId} belgesine yazılır',
        () async {
      await startFor('u1');
      store.add(film);

      final data = await docData('users/u1/library/${film.id}');
      expect(data?['item']['title'], film.title);
      expect(data?['status'], 'planned');
    });

    test('durum, puan ve favori güncellemeleri yazılır', () async {
      await startFor('u1');
      store.setStatus(film, LibraryStatus.done);
      store.rate(film, 8);
      store.toggleFavorite(film);

      final data = await docData('users/u1/library/${film.id}');
      expect(data?['status'], 'done');
      expect(data?['progress'], 1);
      expect(data?['completedAt'], isA<int>());
      expect(data?['userRating'], 8);
      expect(data?['favorite'], isTrue);
    });

    test('ilerleme yazılır, planlanmış içerik "Devam ediyor" olur', () async {
      await startFor('u1');
      store.add(film);
      store.setProgress(film, 0.45);

      final data = await docData('users/u1/library/${film.id}');
      expect(data?['progress'], 0.45);
      expect(data?['status'], 'inProgress');
      expect(data?['completedAt'], isNull);
    });

    test('%100 ilerleme "Bitti" yapar, geri çekince "Devam ediyor"a döner',
        () async {
      await startFor('u1');
      store.setProgress(film, 1);

      var data = await docData('users/u1/library/${film.id}');
      expect(data?['status'], 'done');
      expect(data?['completedAt'], isA<int>());

      store.setProgress(film, 0.8);
      data = await docData('users/u1/library/${film.id}');
      expect(data?['status'], 'inProgress');
      expect(data?['completedAt'], isNull);
    });

    test('ilerleme 0-1 aralığına sıkıştırılır, "Yarım" durumu korunur',
        () async {
      await startFor('u1');
      store.setStatus(film, LibraryStatus.dropped);
      store.setProgress(film, -0.2);
      expect(store.entryFor(film)?.progress, 0);
      expect(store.entryFor(film)?.status, LibraryStatus.dropped);

      store.setProgress(film, 1.7);
      expect(store.entryFor(film)?.progress, 1);
    });

    test('kaldırılan içerik silinir', () async {
      await startFor('u1');
      store.add(film);
      await docData('users/u1/library/${film.id}');

      store.remove(film);
      expect(await docData('users/u1/library/${film.id}'), isNull);
    });

    test('oturum açılınca kayıtlı kütüphane yüklenir', () async {
      await firestore
          .doc('users/u1/library/${book.id}')
          .set(LibraryEntry(item: book, favorite: true).toMap());

      await startFor('u1');

      expect(store.contains(book), isTrue);
      expect(store.entryFor(book)?.favorite, isTrue);
    });

    test('bozuk belge atlanır, diğerleri yüklenir', () async {
      await firestore.doc('users/u1/library/bozuk').set({'item': 'yanlis'});
      await firestore
          .doc('users/u1/library/${book.id}')
          .set(LibraryEntry(item: book).toMap());

      await startFor('u1');

      expect(store.entries.map((e) => e.item.id), [book.id]);
    });

    test('çıkışta liste boşalır, başka kullanıcı kendi listesini görür',
        () async {
      await startFor('u1');
      store.add(film);
      await docData('users/u1/library/${film.id}');

      store.stop();
      expect(store.entries, isEmpty);

      await startFor('u2');
      expect(store.entries, isEmpty);

      store.add(book);
      await docData('users/u2/library/${book.id}');
      expect(
        (await firestore.collection('users/u1/library').get()).docs.length,
        1,
      );
    });

    test('oturum yokken yalnızca bellekte tutar', () async {
      store.add(film);
      expect(store.contains(film), isTrue);
      expect(
        (await firestore.collectionGroup('library').get()).docs,
        isEmpty,
      );
    });
  });
}
