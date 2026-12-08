// Firestore'un okuma hatasını ve önbellek cevabını taklit etmek için
// koleksiyon ve anlık görüntü sınıfları testte elle yazıldı.
// ignore_for_file: subtype_of_sealed_class

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/models/library_entry.dart';
import 'package:arsiv_app/services/discovery_sources.dart';
import 'package:arsiv_app/services/library_store.dart';

ContentItem _item(String id, ContentType type, String title) => ContentItem(
  id: id,
  type: type,
  title: title,
  year: 2024,
  rating: 8,
  genres: const ['Savaş', 'Dram'],
  description: '',
  meta: '',
  imageUrl: 'https://ornek.com/$id.jpg',
  artColors: const [Color(0xFF112233), Color(0xFF445566)],
);

void main() {
  final library = LibraryStore.instance;
  late FakeFirebaseFirestore firestore;
  late DiscoverySources sources;

  final cephe = _item('tmdb_1', ContentType.film, 'Cephe Yolculuğu');
  final mektuplar = _item('gb_1', ContentType.book, 'Siperdeki Mektuplar');
  final planli = _item('rawg_1', ContentType.game, 'Planlanan Oyun');
  final yarim = _item('tmdb_2', ContentType.film, 'Yarım Kalan Film');
  final bHesabi = _item('rawg_2', ContentType.game, 'B Hesabının Oyunu');

  setUp(() {
    library.stop();
    firestore = FakeFirebaseFirestore();
    sources = DiscoverySources(library: library);
  });

  tearDown(() {
    sources.dispose();
    library.stop();
  });

  CollectionReference<Map<String, dynamic>> libraryOf(String uid) =>
      firestore.collection('users/$uid/library');

  Future<void> seed(
    String uid,
    ContentItem item,
    LibraryStatus status, {
    DateTime? completedAt,
  }) => libraryOf(uid)
      .doc(item.id)
      .set(
        LibraryEntry(
          item: item,
          status: status,
          progress: status == LibraryStatus.done ? 1 : 0,
          addedAt: DateTime(2026, 11, 1),
          completedAt: completedAt,
        ).toMap(),
      );

  /// A hesabı: iki tamamlanmış (film ve kitap), bir planlanmış, bir yarım.
  Future<void> seedAccountA() async {
    await seed(
      'A',
      cephe,
      LibraryStatus.done,
      completedAt: DateTime(2026, 11, 10),
    );
    await seed(
      'A',
      mektuplar,
      LibraryStatus.done,
      completedAt: DateTime(2026, 11, 20),
    );
    await seed('A', planli, LibraryStatus.planned);
    await seed('A', yarim, LibraryStatus.dropped);
  }

  /// Firestore'a yazma arka planda biter; kısa bir bekleme yeterli.
  Future<void> settle() => Future<void>.delayed(Duration.zero);

  group('dört veri durumu', () {
    test('ilk liste gelmeden "yükleniyor"; boş yazısı erken çıkmaz', () async {
      await seedAccountA();
      expect(sources.status, SourcesStatus.loading, reason: 'oturum yok');

      final firstLoad = library.start('A', libraryOf('A'));
      expect(sources.status, SourcesStatus.loading);
      expect(sources.completedSources, isEmpty);

      await firstLoad;
      expect(sources.status, SourcesStatus.ready);
      expect(sources.completedSources, hasLength(2));
    });

    test('tamamlanmış kaydı olmayan hesap "boş"', () async {
      await seed('A', planli, LibraryStatus.planned);
      await seed('A', yarim, LibraryStatus.inProgress);
      await library.start('A', libraryOf('A'));

      expect(sources.status, SourcesStatus.empty);
      expect(sources.completedSources, isEmpty);
    });

    test('hiç kaydı olmayan yeni hesap da "boş"', () async {
      await library.start('A', libraryOf('A'));
      expect(sources.status, SourcesStatus.empty);
    });

    test('okuma hatası "hata"; tekrar deneyince liste gelir', () async {
      await seedAccountA();
      var failing = true;
      final collection = _FlakyCollection(libraryOf('A'), () => failing);

      await library.start('A', collection);
      expect(sources.status, SourcesStatus.error);
      expect(sources.completedSources, isEmpty);

      failing = false;
      await sources.retry();
      expect(sources.status, SourcesStatus.ready);
      expect(sources.completedSources, hasLength(2));
    });

    test(
      'önbellekten gelen boş liste "boş" sayılmaz, sunucu beklenir',
      () async {
        await seedAccountA();
        final server = await libraryOf('A').get();
        final collection = _ControlledCollection();

        final firstLoad = library.start('A', collection);
        collection.emit(_CachedEmptySnapshot());
        await settle();
        expect(sources.status, SourcesStatus.loading);

        collection.emit(server);
        await firstLoad;
        expect(sources.status, SourcesStatus.ready);
        expect(sources.completedSources, hasLength(2));
        await collection.close();
      },
    );

    testWidgets('sunucu cevap vermezse bir süre sonra "boş" olur', (
      tester,
    ) async {
      final collection = _ControlledCollection();
      unawaited(library.start('A', collection));
      collection.emit(_CachedEmptySnapshot());
      await tester.pump();
      expect(sources.status, SourcesStatus.loading);

      await tester.pump(LibraryStore.serverWait);
      expect(sources.status, SourcesStatus.empty);
      library.stop();
      await collection.close();
    });
  });

  group('kaynak listesi', () {
    test('yalnızca Tamamlandı kayıtlar, en son tamamlanan başta', () async {
      await seedAccountA();
      await library.start('A', libraryOf('A'));

      expect(sources.completedSources.map((i) => i.id), ['gb_1', 'tmdb_1']);
      final first = sources.completedSources.first;
      expect(first.title, 'Siperdeki Mektuplar');
      expect(first.type, ContentType.book);
      expect(first.imageUrl, 'https://ornek.com/gb_1.jpg');
      expect(first.genres, ['Savaş', 'Dram']);
    });

    test('yalnızca film, kitap ve oyun kaynak olabilir', () {
      expect(DiscoverySources.supportedTypes, {
        ContentType.film,
        ContentType.book,
        ContentType.game,
      });
    });

    test('Tamamlandı yapılan içerik listeye anında girer', () async {
      await seedAccountA();
      await library.start('A', libraryOf('A'));

      library.setStatus(planli, LibraryStatus.done);
      expect(sources.completedSources.first.id, 'rawg_1');
      expect(sources.completedSources, hasLength(3));
    });
  });

  group('seçim', () {
    setUp(() async {
      await seedAccountA();
      await library.start('A', libraryOf('A'));
    });

    test('tamamlanmış kaynak seçilir; diğerleri seçilemez', () {
      expect(sources.canStartRequest, isFalse);

      expect(sources.select(planli), isFalse);
      expect(sources.select(bHesabi), isFalse, reason: 'kütüphanede yok');
      expect(sources.selected, isNull);

      expect(sources.select(cephe), isTrue);
      expect(sources.selected?.id, 'tmdb_1');
      expect(sources.canStartRequest, isTrue);
    });

    test('Tamamlandı durumundan çıkarılınca seçim düşer', () {
      sources.select(cephe);

      library.setStatus(cephe, LibraryStatus.inProgress);

      expect(sources.selected, isNull);
      expect(sources.selectionLoss, SelectionLoss.notCompleted);
      expect(sources.canStartRequest, isFalse);
      expect(sources.completedSources.map((i) => i.id), ['gb_1']);
    });

    test('kütüphaneden silinince seçim düşer', () {
      sources.select(mektuplar);

      library.remove(mektuplar);

      expect(sources.selected, isNull);
      expect(sources.selectionLoss, SelectionLoss.removed);
      expect(sources.canStartRequest, isFalse);
    });

    test('başka bir kaynağın değişmesi seçimi bozmaz', () {
      sources.select(cephe);

      library.remove(mektuplar);

      expect(sources.selected?.id, 'tmdb_1');
      expect(sources.selectionLoss, isNull);
      expect(sources.canStartRequest, isTrue);
    });

    test('yeni seçim düşme nedenini sıfırlar', () {
      sources.select(cephe);
      library.remove(cephe);
      expect(sources.selectionLoss, SelectionLoss.removed);

      sources.select(mektuplar);
      expect(sources.selectionLoss, isNull);

      sources.clearSelection();
      expect(sources.selected, isNull);
      expect(sources.selectionLoss, isNull);
    });
  });

  group('hesap geçişi (A → B)', () {
    setUp(() async {
      await seedAccountA();
      await seed('B', bHesabi, LibraryStatus.done);
    });

    Future<void> expectBOnly() async {
      expect(sources.ownerUid, 'B');
      expect(sources.completedSources.map((i) => i.id), ['rawg_2']);
      expect(sources.selected, isNull);
      expect(sources.selectionLoss, SelectionLoss.accountChanged);
      expect(sources.isValidSource(cephe), isFalse);
      expect(sources.isCurrentAccount('A'), isFalse);
      expect(sources.isCurrentAccount('B'), isTrue);

      // A'nın kayıtları B'ye yazılmadı, A'nın kendi kayıtları duruyor.
      await settle();
      final bDocs = await libraryOf('B').get();
      expect(bDocs.docs.map((d) => d.id), ['rawg_2']);
      final aDocs = await libraryOf('A').get();
      expect(aDocs.docs, hasLength(4));
    }

    test('çıkış yapınca A\'nın kaynakları ve seçimi temizlenir', () async {
      await library.start('A', libraryOf('A'));
      sources.select(cephe);
      expect(sources.isCurrentAccount('A'), isTrue);

      library.stop(); // AuthGate: çıkış
      expect(sources.status, SourcesStatus.loading);
      expect(sources.completedSources, isEmpty);
      expect(sources.selected, isNull);
      expect(sources.ownerUid, isNull);
      expect(sources.selectionLoss, SelectionLoss.accountChanged);

      await library.start('B', libraryOf('B')); // AuthGate: B girişi
      await expectBOnly();
    });

    test('doğrudan B\'ye geçişte de A görünmez', () async {
      await library.start('A', libraryOf('A'));
      sources.select(mektuplar);

      await library.start('B', libraryOf('B'));
      await expectBOnly();
    });

    test('B\'de yapılan değişiklik A\'ya yazılmaz', () async {
      await library.start('A', libraryOf('A'));
      await library.start('B', libraryOf('B'));

      library.setStatus(bHesabi, LibraryStatus.inProgress);
      await settle();

      final aGame = await libraryOf('A').doc('rawg_2').get();
      expect(aGame.exists, isFalse);
      final bGame = await libraryOf('B').doc('rawg_2').get();
      expect(bGame.data()?['status'], 'inProgress');
    });
  });
}

/// Okuması istenince hata veren koleksiyon (izin reddi, ağ hatası).
class _FlakyCollection extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  _FlakyCollection(this._inner, this._failing);

  final CollectionReference<Map<String, dynamic>> _inner;
  final bool Function() _failing;

  @override
  Stream<QuerySnapshot<Map<String, dynamic>>> snapshots({
    bool includeMetadataChanges = false,
    ListenSource source = ListenSource.defaultSource,
  }) => _failing()
      ? Stream.error(
          FirebaseException(
            plugin: 'cloud_firestore',
            code: 'permission-denied',
          ),
        )
      : _inner.snapshots();
}

/// Testin elle cevap verdiği koleksiyon.
class _ControlledCollection extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  final _controller =
      StreamController<QuerySnapshot<Map<String, dynamic>>>.broadcast();

  void emit(QuerySnapshot<Map<String, dynamic>> snapshot) =>
      _controller.add(snapshot);

  Future<void> close() => _controller.close();

  @override
  Stream<QuerySnapshot<Map<String, dynamic>>> snapshots({
    bool includeMetadataChanges = false,
    ListenSource source = ListenSource.defaultSource,
  }) => _controller.stream;
}

/// Uygulama ilk açılışta önbellekten boş liste alabilir.
class _CachedEmptySnapshot extends Fake
    implements QuerySnapshot<Map<String, dynamic>> {
  @override
  List<QueryDocumentSnapshot<Map<String, dynamic>>> get docs => const [];

  @override
  SnapshotMetadata get metadata => _CacheMetadata();
}

class _CacheMetadata extends Fake implements SnapshotMetadata {
  @override
  bool get isFromCache => true;

  @override
  bool get hasPendingWrites => false;
}
