import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/models/library_entry.dart';
import 'package:arsiv_app/models/reading_goal.dart';
import 'package:arsiv_app/models/user_note.dart';
import 'package:arsiv_app/services/goal_store.dart';
import 'package:arsiv_app/services/library_store.dart';
import 'package:arsiv_app/services/note_store.dart';
import 'package:arsiv_app/services/sample_data.dart';
import 'package:arsiv_app/services/save_errors.dart';

void main() {
  final library = LibraryStore.instance;
  final notes = NoteStore.instance;
  final goals = GoalStore.instance;
  final film = SampleData.films.first;
  final book = SampleData.books.first;
  final book2 = SampleData.books[1];

  setUp(() {
    library.stop();
    notes.stop();
    goals.stop();
  });
  tearDown(() {
    notes.stop();
    goals.stop();
    library.stop();
  });

  group('UserNote', () {
    test('toMap / fromMap alanları korur', () {
      final note = UserNote(
        itemId: 'tmdb_1',
        text: 'Sonu çok iyiydi',
        hasSpoiler: true,
        updatedAt: DateTime(2026, 11, 30, 21),
      );
      final copy = UserNote.fromMap('tmdb_1', note.toMap());

      expect(copy.itemId, 'tmdb_1');
      expect(copy.text, 'Sonu çok iyiydi');
      expect(copy.hasSpoiler, isTrue);
      expect(copy.updatedAt, note.updatedAt);
      expect(note.toMap().containsKey('itemId'), isFalse);
    });

    test('1000 karakterden uzun not sessizce kısaltılır', () {
      final note = UserNote(itemId: 'x', text: 'ğ' * 1200);
      expect(note.text.runes.length, UserNote.maxLength);
    });

    test('eksik alanlar varsayılana döner', () {
      final copy = UserNote.fromMap('x', {});
      expect(copy.text, '');
      expect(copy.hasSpoiler, isFalse);
    });
  });

  group('ReadingGoal', () {
    test('toMap / fromMap alanları korur', () {
      final goal = ReadingGoal(year: 2026, type: ContentType.book, target: 20);
      final copy = ReadingGoal.fromMap(2026, goal.toMap());

      expect(copy.year, 2026);
      expect(copy.type, ContentType.book);
      expect(copy.target, 20);
    });

    test('hedef 1–500 aralığına sıkıştırılır', () {
      expect(ReadingGoal(year: 2026, type: ContentType.film, target: 0).target,
          1);
      expect(
          ReadingGoal(year: 2026, type: ContentType.film, target: 900).target,
          500);
    });

    test('bilinmeyen tür kitaba döner', () {
      expect(ReadingGoal.fromMap(2026, {'type': 'yok'}).type, ContentType.book);
    });
  });

  group('NoteStore (bellek içi)', () {
    test('kaydeder, düzenler ve siler', () {
      notes.save(film.id, 'İlk izlenim');
      expect(notes.get(film.id)?.text, 'İlk izlenim');
      expect(notes.get(film.id)?.hasSpoiler, isFalse);

      notes.save(film.id, 'Final sahnesi şaşırttı', hasSpoiler: true);
      expect(notes.get(film.id)?.text, 'Final sahnesi şaşırttı');
      expect(notes.get(film.id)?.hasSpoiler, isTrue);

      notes.delete(film.id);
      expect(notes.get(film.id), isNull);
    });

    test('boş metinle kaydetmek notu siler', () {
      notes.save(film.id, 'Not');
      notes.save(film.id, '   ');
      expect(notes.get(film.id), isNull);
    });

    test('kütüphaneden silinen içeriğin notu da silinir', () {
      library.add(film);
      notes.save(film.id, 'Not');

      library.remove(film);

      expect(notes.get(film.id), isNull);
    });

    test('her değişiklikte dinleyiciler haberdar edilir', () {
      var calls = 0;
      void listener() => calls++;
      notes.addListener(listener);
      addTearDown(() => notes.removeListener(listener));

      notes.save(film.id, 'a');
      notes.save(film.id, 'b');
      notes.delete(film.id);
      notes.delete(film.id); // olmayan not: haber yok

      expect(calls, 3);
    });
  });

  group('GoalStore (bellek içi)', () {
    test('hedef koyar ve değiştirir', () {
      expect(goals.get(2026), isNull);

      goals.set(2026, ContentType.book, 20);
      expect(goals.get(2026)?.target, 20);

      goals.set(2026, ContentType.film, 1000);
      expect(goals.get(2026)?.type, ContentType.film);
      expect(goals.get(2026)?.target, 500);
    });

    test('hedef yoksa ilerleme 0', () {
      library.setStatus(book, LibraryStatus.done);
      expect(goals.progress(2026), 0);
    });

    test('ilerleme o yıl Tamamlandı olan, hedef türündeki içerikleri sayar',
        () {
      final year = DateTime.now().year;
      goals.set(year, ContentType.book, 20);

      library.setStatus(book, LibraryStatus.done);
      library.setStatus(book2, LibraryStatus.inProgress);
      library.setStatus(film, LibraryStatus.done);

      expect(goals.progress(year), 1);

      library.setStatus(book2, LibraryStatus.done);
      expect(goals.progress(year), 2);

      // Geçen yılın hedefi bu yıl bitenleri saymaz.
      goals.set(year - 1, ContentType.book, 5);
      expect(goals.progress(year - 1), 0);
    });

    test('kütüphane değişince dinleyiciler haberdar edilir', () {
      var calls = 0;
      void listener() => calls++;
      goals.addListener(listener);
      addTearDown(() => goals.removeListener(listener));

      library.setStatus(book, LibraryStatus.done);

      expect(calls, greaterThan(0));
    });
  });

  group('Firestore eşitleme', () {
    late FakeFirebaseFirestore firestore;

    setUp(() => firestore = FakeFirebaseFirestore());

    Future<void> startFor(String uid) => Future.wait([
          notes.start(uid, firestore.collection('users/$uid/notes')),
          goals.start(uid, firestore.collection('users/$uid/goals')),
        ]);

    /// Firestore'a yazma arka planda biter; kısa bir bekleme yeterli.
    Future<Map<String, dynamic>?> docData(String path) async {
      await Future<void>.delayed(Duration.zero);
      return (await firestore.doc(path).get()).data();
    }

    test('not users/{uid}/notes/{itemId} belgesine yazılır ve silinir',
        () async {
      await startFor('u1');
      notes.save(film.id, 'Final sahnesi', hasSpoiler: true);

      final data = await docData('users/u1/notes/${film.id}');
      expect(data?['text'], 'Final sahnesi');
      expect(data?['hasSpoiler'], isTrue);
      expect(data?['updatedAt'], isA<int>());
      expect(data?.containsKey('itemId'), isFalse);

      notes.delete(film.id);
      expect(await docData('users/u1/notes/${film.id}'), isNull);
    });

    test('kütüphaneden silinen içeriğin not belgesi silinir', () async {
      await startFor('u1');
      library.add(film);
      notes.save(film.id, 'Not');
      await docData('users/u1/notes/${film.id}');

      library.remove(film);

      expect(await docData('users/u1/notes/${film.id}'), isNull);
    });

    test('hedef users/{uid}/goals/{year} belgesine yazılır', () async {
      await startFor('u1');
      goals.set(2026, ContentType.book, 900);

      final data = await docData('users/u1/goals/2026');
      expect(data, {'year': 2026, 'type': 'book', 'target': 500});
    });

    test('oturum açılınca kayıtlılar yüklenir, bozuk belge atlanır', () async {
      await firestore.doc('users/u1/notes/${film.id}').set({'text': 'Eski'});
      await firestore.doc('users/u1/notes/bos').set({'text': ''});
      await firestore
          .doc('users/u1/goals/2026')
          .set({'year': 2026, 'type': 'film', 'target': 12});
      await firestore.doc('users/u1/goals/yil-degil').set({'target': 3});

      await startFor('u1');

      expect(notes.get(film.id)?.text, 'Eski');
      expect(notes.get('bos'), isNull);
      expect(goals.get(2026)?.type, ContentType.film);
      expect(goals.get(2026)?.target, 12);
    });

    test('çıkışta boşalır, başka kullanıcı kendi verisini görür', () async {
      await startFor('u1');
      notes.save(film.id, 'Birinin notu');
      goals.set(2026, ContentType.book, 10);
      await docData('users/u1/goals/2026');

      notes.stop();
      goals.stop();
      expect(notes.get(film.id), isNull);
      expect(goals.get(2026), isNull);

      await startFor('u2');
      expect(notes.get(film.id), isNull);
      expect(goals.get(2026), isNull);
    });
  });

  testWidgets('Firestore not ya da hedefi reddederse "Kaydedilemedi" çıkar',
      (tester) async {
    const denyAll = '''
service cloud.firestore {
  match /databases/{database}/documents {
    match /{document=**} {
      allow read, write: if false;
    }
  }
}''';
    final auth = MockFirebaseAuth(signedIn: true);
    final firestore = FakeFirebaseFirestore(
      securityRules: denyAll,
      authObject: auth.authForFakeFirestore,
    );

    await tester.pumpWidget(MaterialApp(
      scaffoldMessengerKey: SaveErrors.messengerKey,
      home: const Scaffold(),
    ));

    await tester.runAsync(() async {
      await notes.start('u1', firestore.collection('users/u1/notes'));
      await goals.start('u1', firestore.collection('users/u1/goals'));
      notes.save(film.id, 'Reddedilecek');
      goals.set(2026, ContentType.book, 10);
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();

    expect(find.text(SaveErrors.message), findsWidgets);
    // Bellekteki değişiklik kaybolmaz; kullanıcı tekrar deneyebilir.
    expect(notes.get(film.id)?.text, 'Reddedilecek');
  });
}
