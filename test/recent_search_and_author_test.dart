import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/screens/book/author_screen.dart';
import 'package:arsiv_app/services/content_service.dart';
import 'package:arsiv_app/services/google_books_service.dart';
import 'package:arsiv_app/services/recent_search_store.dart';

void main() {
  group('RecentSearchStore', () {
    final store = RecentSearchStore.instance;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      store.resetForTest();
    });

    test('en yeni arama başta, en fazla 10 arama tutulur', () async {
      for (var i = 1; i <= 12; i++) {
        await store.add('arama $i');
      }
      expect(store.items, hasLength(10));
      expect(store.items.first, 'arama 12');
      expect(store.items.last, 'arama 3');
    });

    test('aynı arama normalize ile tekrar edilmez, başa çıkar', () async {
      await store.add('sefiller');
      await store.add('dune');
      await store.add('SEFİLLER');
      expect(store.items, ['SEFİLLER', 'dune']);
    });

    test('2 harften kısa arama kaydedilmez', () async {
      await store.add(' s ');
      expect(store.items, isEmpty);
    });

    test('tek arama silinir, tümü temizlenir', () async {
      await store.add('dune');
      await store.add('korku');
      await store.remove('DUNE');
      expect(store.items, ['korku']);
      await store.clear();
      expect(store.items, isEmpty);
    });

    test('aramalar saklanır, yeniden açılınca yüklenir', () async {
      await store.add('kürk mantolu');
      store.resetForTest(); // uygulama kapatılıp açılmış gibi
      await store.load();
      expect(store.items, ['kürk mantolu']);
    });
  });

  group('Yazar sayfası', () {
    test('getByAuthor inauthor ve startIndex ile sayfalı ister', () async {
      final requests = <String>[];
      final client = MockClient((request) async {
        final p = request.url.queryParameters;
        requests.add('${p['q']}@${p['startIndex']}');
        return http.Response.bytes(utf8.encode(jsonEncode({'items': []})), 200);
      });
      final service = GoogleBooksService(client: client, apiKey: '');
      await service.getByAuthor('Orhan Pamuk');
      await service.getByAuthor('Orhan Pamuk', page: 2);
      expect(requests, ['inauthor:"Orhan Pamuk"@0', 'inauthor:"Orhan Pamuk"@20']);
    });

    test('boş yazar adında istek atılmaz', () async {
      final client = MockClient((_) async => fail('istek atılmamalı'));
      final books =
          await GoogleBooksService(client: client, apiKey: '').getByAuthor(' ');
      expect(books, isEmpty);
    });

    testWidgets('başka kitap yoksa açık mesaj gösterilir', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: AuthorScreen(
          author: 'Bilinmeyen Yazar',
          loader: (author, page) async => <ContentItem>[],
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Bu yazarın başka kitabı bulunamadı.'), findsOneWidget);
    });

    testWidgets('istek başarısız olursa hata ve Tekrar dene görünür',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: AuthorScreen(
          author: 'Orhan Pamuk',
          loader: (author, page) async =>
              throw const ContentServiceException('İnternet bağlantısı yok.'),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.textContaining('Kitaplar yüklenemedi'), findsOneWidget);
      expect(find.text('Tekrar dene'), findsOneWidget);
    });
  });
}