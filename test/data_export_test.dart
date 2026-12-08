import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mock_exceptions/mock_exceptions.dart';
import 'package:share_plus/share_plus.dart';

import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/models/library_entry.dart';
import 'package:arsiv_app/screens/profile/profile_screen.dart';
import 'package:arsiv_app/services/data_export_service.dart';

const _uid = 'kXr9QvT2uidOrnek';

void main() {
  late FakeFirebaseFirestore firestore;
  late DocumentReference<Map<String, dynamic>> userDoc;
  final exportedAt = DateTime(2026, 12, 8, 14, 30);

  setUp(() {
    firestore = FakeFirebaseFirestore();
    userDoc = firestore.collection('users').doc(_uid);
  });

  /// Örnek hesap: her türden birer kayıt, ayrıca dosyaya girmemesi gereken
  /// alanlar.
  Future<void> seedAccount() async {
    await userDoc.set({
      'name': 'Deneme Kullanıcı',
      'email': 'deneme@ornek.com',
      'plan': 'free',
      'createdAt': Timestamp.fromDate(DateTime.utc(2026, 10, 1, 9)),
      'favoriteGenres': ['Dram', 'Savaş'],
      'dismissedIds': ['tmdb_77'],
      // Dosyaya girmemesi gerekenler:
      'fcmToken': 'gizli-bildirim-anahtari',
      'apiKey': 'AIzaGizliAnahtar',
      'password': 'Sifre-123',
    });
    const item = ContentItem(
      id: 'tmdb_1',
      type: ContentType.film,
      title: 'Cephe Yolculuğu',
      year: 2024,
      rating: 8.1,
      genres: ['Savaş', 'Dram'],
      description: 'Örnek film',
      meta: '128 dk',
      imageUrl: 'https://image.tmdb.org/t/p/w500/ornek.jpg',
      artColors: [Color(0xFF112233), Color(0xFF445566)],
    );
    await userDoc
        .collection('library')
        .doc(item.id)
        .set(
          LibraryEntry(
            item: item,
            status: LibraryStatus.done,
            progress: 1,
            favorite: true,
            userRating: 9,
            addedAt: DateTime.utc(2026, 11, 1, 20),
            completedAt: DateTime.utc(2026, 11, 2, 22),
          ).toMap(),
        );
    await userDoc.collection('collections').doc('c1').set({
      'name': 'Savaş klasikleri',
      'itemIds': ['tmdb_1'],
      'createdAt': DateTime.utc(2026, 11, 3).millisecondsSinceEpoch,
      'updatedAt': DateTime.utc(2026, 11, 4).millisecondsSinceEpoch,
    });
    await userDoc.collection('notes').doc('tmdb_1').set({
      'itemId': 'tmdb_1',
      'text': 'Son sahne çok etkiliydi.',
      'hasSpoiler': true,
      'updatedAt': Timestamp.fromDate(DateTime.utc(2026, 11, 5)),
    });
    await userDoc.collection('goals').doc('2026').set({
      'year': 2026,
      'type': 'book',
      'target': 24,
    });
  }

  group('DataExportService.collect', () {
    test('bütün veriler okunur bir dosyada toplanır', () async {
      await seedAccount();

      final export = await DataExportService().collect(
        userDoc,
        now: exportedAt,
      );

      expect(export['app'], 'ARŞİV');
      expect(export['formatVersion'], DataExportService.formatVersion);
      expect(export['exportedAt'], '2026-12-08T14:30:00.000');
      expect(export['account'], {
        'name': 'Deneme Kullanıcı',
        'email': 'deneme@ornek.com',
        'plan': 'free',
        'createdAt': DateTime.utc(2026, 10, 1, 9).toLocal().toIso8601String(),
      });
      expect(export['preferences'], {
        'favoriteGenres': ['Dram', 'Savaş'],
        'dismissedIds': ['tmdb_77'],
      });

      final library = export['library'] as List;
      expect(library, hasLength(1));
      final entry = library.single as Map<String, dynamic>;
      expect(entry['id'], 'tmdb_1');
      expect(entry['status'], 'done');
      expect(entry['userRating'], 9);
      expect(
        entry['completedAt'],
        DateTime.utc(2026, 11, 2, 22).toLocal().toIso8601String(),
      );
      final item = entry['item'] as Map<String, dynamic>;
      expect(item['title'], 'Cephe Yolculuğu');
      expect(item['genres'], ['Savaş', 'Dram']);
      expect(item.containsKey('artColors'), isFalse);

      expect(export['collections'], [
        {
          'id': 'c1',
          'name': 'Savaş klasikleri',
          'itemIds': ['tmdb_1'],
          'createdAt': DateTime.utc(2026, 11, 3).toLocal().toIso8601String(),
          'updatedAt': DateTime.utc(2026, 11, 4).toLocal().toIso8601String(),
        },
      ]);
      expect((export['notes'] as List).single, {
        'id': 'tmdb_1',
        'itemId': 'tmdb_1',
        'text': 'Son sahne çok etkiliydi.',
        'hasSpoiler': true,
        'updatedAt': DateTime.utc(2026, 11, 5).toLocal().toIso8601String(),
      });
      expect((export['goals'] as List).single, {
        'id': '2026',
        'year': 2026,
        'type': 'book',
        'target': 24,
      });
    });

    test('şifre, anahtar ve hesap kimliği dosyaya girmez', () async {
      await seedAccount();

      final json = DataExportService.encode(
        await DataExportService().collect(userDoc, now: exportedAt),
      );

      for (final secret in [
        _uid,
        'gizli-bildirim-anahtari',
        'AIzaGizliAnahtar',
        'Sifre-123',
        'fcmToken',
        'apiKey',
        'password',
      ]) {
        expect(json, isNot(contains(secret)), reason: secret);
      }
    });

    test('yeni hesap: boş listelerle geçerli bir dosya', () async {
      final export = await DataExportService().collect(
        userDoc,
        now: exportedAt,
      );

      expect(export['account'], isEmpty);
      expect(export['preferences'], {
        'favoriteGenres': <Object?>[],
        'dismissedIds': <Object?>[],
      });
      for (final name in DataExportService.subcollections) {
        expect(export[name], isEmpty, reason: name);
      }
    });

    test('dosya girintili ve geçerli JSON', () async {
      await seedAccount();
      final export = await DataExportService().collect(
        userDoc,
        now: exportedAt,
      );

      final json = DataExportService.encode(export);

      expect(json, contains('\n  "app": "ARŞİV"'));
      expect(jsonDecode(json), export);
    });

    test('okuma hatasında eksik dosya üretilmez', () async {
      whenCalling(Invocation.method(#get, null))
          .on(userDoc)
          .thenThrow(
            FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
          );
      var shared = false;
      final service = DataExportService(share: (_) async => shared = true);

      await expectLater(service.exportAndShare(userDoc), throwsException);
      expect(shared, isFalse);
    });
  });

  group('DataExportService.exportAndShare', () {
    test('JSON dosyası paylaşım menüsüne verilir', () async {
      await seedAccount();
      ShareParams? params;
      final service = DataExportService(share: (p) async => params = p);

      await service.exportAndShare(userDoc);

      final fileName = DataExportService.fileNameFor(DateTime.now());
      expect(params, isNotNull);
      expect(params!.fileNameOverrides, [fileName]);
      final file = params!.files!.single;
      expect(file.mimeType, 'application/json');
      final content = jsonDecode(
        utf8.decode(await file.readAsBytes()),
      ) as Map<String, dynamic>;
      expect(content['app'], 'ARŞİV');
      expect((content['library'] as List).single['id'], 'tmdb_1');
    });

    test('dosya adı tarihi taşır', () {
      expect(
        DataExportService.fileNameFor(DateTime(2026, 3, 7)),
        'arsiv-verilerim-2026-03-07.json',
      );
    });
  });

  group('Hesabım · Verilerimi dışa aktar', () {
    Widget profile({Future<void> Function()? onExportData}) => MaterialApp(
      home: ProfileScreen(
        name: 'Deneme',
        email: 'deneme@ornek.com',
        isPremium: false,
        onUpgrade: () {},
        onLogout: () {},
        onExportData: onExportData,
      ),
    );

    testWidgets('düğme dışa aktarmayı başlatır', (tester) async {
      var calls = 0;
      await tester.pumpWidget(profile(onExportData: () async => calls++));

      await tester.tap(find.text('Verilerimi dışa aktar'));
      await tester.pump();

      expect(calls, 1);
    });

    testWidgets('hata olursa uyarı çıkar', (tester) async {
      await tester.pumpWidget(
        profile(onExportData: () async => throw Exception('ağ yok')),
      );

      await tester.tap(find.text('Verilerimi dışa aktar'));
      await tester.pump();

      expect(
        find.text('Verilerin dışa aktarılamadı. Tekrar dene.'),
        findsOneWidget,
      );
    });

    testWidgets('callback verilmezse düğme görünmez', (tester) async {
      await tester.pumpWidget(profile());
      expect(find.text('Verilerimi dışa aktar'), findsNothing);
    });
  });
}
