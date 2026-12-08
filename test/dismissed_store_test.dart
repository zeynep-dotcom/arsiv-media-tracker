import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mock_exceptions/mock_exceptions.dart';

import 'package:arsiv_app/services/dismissed_store.dart';
import 'package:arsiv_app/services/save_errors.dart';

void main() {
  final store = DismissedStore.instance;
  late FakeFirebaseFirestore firestore;

  setUp(() {
    store.stop();
    firestore = FakeFirebaseFirestore();
  });
  tearDown(store.stop);

  DocumentReference<Map<String, dynamic>> userDoc(String uid) =>
      firestore.collection('users').doc(uid);

  Future<void> seedUser(String uid, {List<String> dismissed = const []}) =>
      userDoc(uid).set({
        'name': uid,
        'plan': 'free',
        'favoriteGenres': ['Dram', 'Savaş'],
        if (dismissed.isNotEmpty) DismissedStore.field: dismissed,
      });

  /// Firestore'a yazma ve dinleme arka planda biter.
  Future<void> settle() => Future<void>.delayed(Duration.zero);

  Future<List<String>> savedIds(String uid) async {
    await settle();
    final data = (await userDoc(uid).get()).data();
    return [...?(data?[DismissedStore.field] as List?)?.cast<String>()];
  }

  group('ekleme ve geri alma', () {
    setUp(() async {
      await seedUser('A');
      store.start(userDoc('A'));
      await settle();
    });

    test('add gizler ve Firestore\'a yazar; diğer alanlar korunur', () async {
      store.add('tmdb_1');
      store.add('rawg_2');

      expect(store.ids, ['tmdb_1', 'rawg_2']);
      expect(store.contains('tmdb_1'), isTrue);
      expect(store.contains('gb_9'), isFalse);
      expect(await savedIds('A'), ['tmdb_1', 'rawg_2']);

      final data = (await userDoc('A').get()).data()!;
      expect(data['plan'], 'free');
      expect(data['favoriteGenres'], ['Dram', 'Savaş']);
    });

    test('remove (Geri al) listeden ve Firestore\'dan çıkarır', () async {
      store.add('tmdb_1');
      store.add('rawg_2');

      store.remove('tmdb_1');

      expect(store.ids, ['rawg_2']);
      expect(store.contains('tmdb_1'), isFalse);
      expect(await savedIds('A'), ['rawg_2']);
    });

    test('aynı kimlik iki kez eklenmez; boş kimlik eklenmez', () async {
      var notified = 0;
      void listener() => notified++;
      store.addListener(listener);
      addTearDown(() => store.removeListener(listener));

      store.add('tmdb_1');
      store.add('tmdb_1');
      store.add('');
      store.remove('olmayan');

      expect(store.ids, ['tmdb_1']);
      expect(notified, 1);
      expect(await savedIds('A'), ['tmdb_1']);
    });

    test('ids dışarıdan değiştirilemez', () {
      store.add('tmdb_1');
      expect(() => store.ids.add('x'), throwsUnsupportedError);
    });
  });

  group('kalıcılık', () {
    test(
      'uygulama yeniden açılınca gizlenenler Firestore\'dan gelir',
      () async {
        await seedUser('A');
        store.start(userDoc('A'));
        await settle();
        store.add('tmdb_1');
        await settle();

        store.stop(); // uygulama kapandı
        expect(store.ids, isEmpty);

        store.start(userDoc('A')); // yeniden açıldı
        await settle();
        expect(store.ids, ['tmdb_1']);
      },
    );

    test('başka cihazdan yapılan değişiklik dinlenir', () async {
      await seedUser('A');
      store.start(userDoc('A'));
      await settle();

      await userDoc('A').update({
        DismissedStore.field: FieldValue.arrayUnion(['gb_3']),
      });
      await settle();

      expect(store.ids, ['gb_3']);
    });

    test('bozuk değerler atlanır', () async {
      await userDoc('A').set({
        'plan': 'free',
        DismissedStore.field: ['tmdb_1', 42, '', 'tmdb_1', null, 'gb_2'],
      });
      store.start(userDoc('A'));
      await settle();

      expect(store.ids, ['tmdb_1', 'gb_2']);
    });

    test('oturum yokken yalnızca bellekte tutar', () {
      store.add('tmdb_1');
      expect(store.ids, ['tmdb_1']);
    });
  });

  group('500 sınırı', () {
    final full = [for (var i = 0; i < DismissedStore.maxIds; i++) 'id_$i'];

    test('dolu listeye eklenince en eski düşer', () async {
      await seedUser('A', dismissed: full);
      store.start(userDoc('A'));
      await settle();
      expect(store.ids, hasLength(500));

      store.add('yeni');

      expect(store.ids, hasLength(500));
      expect(store.ids.first, 'id_1');
      expect(store.ids.last, 'yeni');
      expect(store.contains('id_0'), isFalse);

      final saved = await savedIds('A');
      expect(saved, hasLength(500));
      expect(saved.first, 'id_1');
      expect(saved.last, 'yeni');
    });

    test('Firestore\'dan 500\'den fazla gelirse en yeni 500 tutulur', () async {
      await userDoc('A').set({
        'plan': 'free',
        DismissedStore.field: [...full, 'a', 'b'],
      });
      store.start(userDoc('A'));
      await settle();

      expect(store.ids, hasLength(500));
      expect(store.ids.first, 'id_2');
      expect(store.ids.last, 'b');
    });
  });

  group('hesap geçişi (A → B)', () {
    setUp(() async {
      await seedUser('A', dismissed: ['tmdb_1']);
      await seedUser('B', dismissed: ['rawg_9']);
    });

    test(
      'çıkış yapınca A\'nın gizledikleri temizlenir, B\'de görünmez',
      () async {
        store.start(userDoc('A'));
        await settle();
        store.add('gb_2');
        expect(store.ids, ['tmdb_1', 'gb_2']);

        store.stop(); // AuthGate: çıkış
        expect(store.ids, isEmpty);

        store.start(userDoc('B')); // AuthGate: B girişi
        await settle();
        expect(store.ids, ['rawg_9']);
        expect(store.contains('tmdb_1'), isFalse);
        expect(store.contains('gb_2'), isFalse);

        store.add('tmdb_5');
        expect(await savedIds('B'), ['rawg_9', 'tmdb_5']);
        expect(await savedIds('A'), ['tmdb_1', 'gb_2']);
      },
    );

    test('doğrudan B\'ye geçişte de A görünmez', () async {
      store.start(userDoc('A'));
      await settle();

      store.start(userDoc('B'));
      expect(store.ids, isEmpty, reason: 'B gelene kadar A gösterilmez');
      await settle();
      expect(store.ids, ['rawg_9']);
    });
  });

  testWidgets('kayıt hatasında ortak uyarı çıkar', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        scaffoldMessengerKey: SaveErrors.messengerKey,
        home: const Scaffold(),
      ),
    );
    final doc = userDoc('A');
    await tester.runAsync(() async {
      await seedUser('A');
      whenCalling(Invocation.method(#set, null))
          .on(doc)
          .thenThrow(
            FirebaseException(
              plugin: 'cloud_firestore',
              code: 'permission-denied',
            ),
          );
      store.start(doc);
      await settle();
      store.add('tmdb_1');
      await settle();
    });
    await tester.pump();

    expect(find.text(SaveErrors.message), findsOneWidget);
    store.stop();
  });
}
