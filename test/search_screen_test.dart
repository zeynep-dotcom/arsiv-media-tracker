import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arsiv_app/core/config/genre_map.dart';
import 'package:arsiv_app/core/theme/app_theme.dart';
import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/screens/search/search_screen.dart';
import 'package:arsiv_app/services/app_services.dart';
import 'package:arsiv_app/services/content_service.dart';

ContentItem item(String title, {ContentType type = ContentType.film}) =>
    ContentItem(
      id: title,
      type: type,
      title: title,
      year: 2025,
      rating: 7,
      genres: const [],
      description: '',
      meta: '',
      artColors: const [Colors.black, Colors.black],
    );

/// Gelen istekleri sayan sahte servis. [pending]'deki sorgular, testin
/// elle tamamlayacağı bir Completer'a bağlanır (geç gelen yanıt).
class CountingService implements ContentService {
  CountingService({this.popular = const []});

  final List<ContentItem> popular;
  final searches = <String>[];
  int popularCalls = 0;
  final pending = <String, Completer<List<ContentItem>>>{};

  @override
  Future<List<ContentItem>> getPopular({int page = 1}) async {
    popularCalls++;
    return popular;
  }

  @override
  Future<List<ContentItem>> search(String query, {int page = 1}) {
    searches.add(query);
    final completer = pending[query];
    if (completer != null) return completer.future;
    return Future.value([item('Sonuç: $query')]);
  }

  @override
  Future<List<ContentItem>> getByGenre(Genre genre, {int page = 1}) async {
    searches.add('tür:${genre.label}');
    return [item('Tür: ${genre.label}')];
  }

  @override
  Future<ContentItem> getDetails(ContentItem item) async => item;
}

void main() {
  late ContentService films, books, games;
  late CountingService film, book, game;

  setUp(() {
    films = AppServices.films;
    books = AppServices.books;
    games = AppServices.games;
    film = CountingService(popular: [item('Popüler Film')]);
    book = CountingService(
      popular: [item('Popüler Kitap', type: ContentType.book)],
    );
    game = CountingService(
      popular: [item('Popüler Oyun', type: ContentType.game)],
    );
    AppServices.films = film;
    AppServices.books = book;
    AppServices.games = game;
  });

  tearDown(() {
    AppServices.films = films;
    AppServices.books = books;
    AppServices.games = games;
  });

  List<String> allSearches() => [
    ...film.searches,
    ...book.searches,
    ...game.searches,
  ];

  Future<void> pumpScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: const Scaffold(body: SearchScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String text) =>
      tester.enterText(find.byType(TextField), text);

  test('kısa sorgular aranabilir sayılmaz', () {
    expect(SearchScreen.isSearchable(''), isFalse);
    expect(SearchScreen.isSearchable('a'), isFalse);
    expect(SearchScreen.isSearchable('  a. '), isFalse);
    expect(SearchScreen.isSearchable('?!'), isFalse);
    expect(SearchScreen.isSearchable('ab'), isTrue);
    expect(SearchScreen.isSearchable('İş'), isTrue);
  });

  testWidgets('yazarken 400 ms bekler, her kaynağa tek istek gider', (
    tester,
  ) async {
    await pumpScreen(tester);

    for (final text in ['d', 'du', 'dun', 'dune']) {
      await type(tester, text);
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(allSearches(), isEmpty);

    await tester.pump(const Duration(milliseconds: 249));
    expect(allSearches(), isEmpty);

    await tester.pump(const Duration(milliseconds: 1));
    expect(film.searches, ['dune']);
    expect(book.searches, ['dune']);
    expect(game.searches, ['dune']);

    await tester.pumpAndSettle();
    expect(find.text('Sonuç: dune'), findsWidgets);
  });

  testWidgets('boş ya da 2 harften kısa aramada istek gitmez', (tester) async {
    await pumpScreen(tester);

    for (final text in ['a', ' ı ', 'x.', '']) {
      await type(tester, text);
      await tester.pump(const Duration(seconds: 1));
    }

    expect(allSearches(), isEmpty);
    expect(find.text('Türe göre ara'), findsOneWidget);
    expect(find.text('Popüler Film'), findsOneWidget);
  });

  testWidgets('arama silinince popülerler yeniden istek atmadan gelir', (
    tester,
  ) async {
    await pumpScreen(tester);
    expect(film.popularCalls, 1);

    await type(tester, 'dune');
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    expect(find.text('Popüler Film'), findsNothing);

    await type(tester, '');
    await tester.pumpAndSettle();

    expect(find.text('Popüler Film'), findsOneWidget);
    expect(find.text('Sonuç: dune'), findsNothing);
    expect(film.popularCalls, 1);
    expect(book.popularCalls, 1);
    expect(game.popularCalls, 1);
  });

  testWidgets('geç gelen eski sonuç yeni sonucun üzerine yazılmaz', (
    tester,
  ) async {
    await pumpScreen(tester);
    final slow = Completer<List<ContentItem>>();
    film.pending['dun'] = slow;

    await type(tester, 'dun');
    await tester.pump(const Duration(milliseconds: 400));
    expect(film.searches, ['dun']);

    await type(tester, 'dune');
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    expect(find.text('Sonuç: dune'), findsWidgets);

    slow.complete([item('Eski sonuç')]);
    await tester.pumpAndSettle();

    expect(find.text('Eski sonuç'), findsNothing);
    expect(find.text('Sonuç: dune'), findsWidgets);
  });

  testWidgets('arama silindikten sonra gelen sonuç gösterilmez', (
    tester,
  ) async {
    await pumpScreen(tester);
    final slow = Completer<List<ContentItem>>();
    film.pending['dune'] = slow;

    await type(tester, 'dune');
    await tester.pump(const Duration(milliseconds: 400));
    await type(tester, 'd');
    await tester.pump();

    slow.complete([item('Eski sonuç')]);
    await tester.pumpAndSettle();

    expect(find.text('Eski sonuç'), findsNothing);
    expect(find.text('Popüler Film'), findsOneWidget);
  });

  testWidgets('tür adı Türkçe karakter ve büyük harf farkıyla tanınır', (
    tester,
  ) async {
    await pumpScreen(tester);

    await type(tester, 'GERİLİM');
    await tester.pumpAndSettle(const Duration(milliseconds: 500));

    expect(film.searches, ['tür:Gerilim']);
    expect(find.textContaining('Tür araması: Gerilim'), findsOneWidget);
  });
}
