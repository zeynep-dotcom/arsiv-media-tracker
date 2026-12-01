import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arsiv_app/core/config/genre_map.dart';
import 'package:arsiv_app/core/theme/app_theme.dart';
import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/models/library_entry.dart';
import 'package:arsiv_app/screens/detail/detail_screen.dart';
import 'package:arsiv_app/screens/discover/discover_screen.dart';
import 'package:arsiv_app/services/app_services.dart';
import 'package:arsiv_app/services/content_service.dart';
import 'package:arsiv_app/services/goal_store.dart';
import 'package:arsiv_app/services/library_store.dart';
import 'package:arsiv_app/services/note_store.dart';
import 'package:arsiv_app/services/sample_data.dart';
import 'package:arsiv_app/services/user_preferences.dart';
import 'package:arsiv_app/widgets/goal_card.dart';
import 'package:arsiv_app/widgets/note_section.dart';

void main() {
  final library = LibraryStore.instance;
  final goals = GoalStore.instance;
  final notes = NoteStore.instance;
  final book = SampleData.books.first;
  late ContentService films, books, games;

  setUp(() {
    library.stop();
    goals.stop();
    notes.stop();
    UserPreferences.instance.stop();
    films = AppServices.films;
    books = AppServices.books;
    games = AppServices.games;
    AppServices.films = _ContentFake();
    AppServices.books = _ContentFake();
    AppServices.games = _ContentFake();
  });
  tearDown(() {
    AppServices.films = films;
    AppServices.books = books;
    AppServices.games = games;
    goals.stop();
    notes.stop();
    library.stop();
  });

  Future<void> pump(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(body: screen),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        220,
        scrollable: find.byType(Scrollable).first,
      );
    }
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('Keşfet hedef oluşturur, ilerleme ve hedef türü güncellenir', (
    tester,
  ) async {
    final year = DateTime.now().year;
    library.setStatus(book, LibraryStatus.done);
    library.setStatus(SampleData.books[1], LibraryStatus.done);
    library.entryFor(SampleData.books[1])!.completedAt = DateTime(year - 1);
    await pump(tester, const DiscoverScreen());
    await tap(tester, find.text('Bir hedef koy'));
    await tester.enterText(find.byType(TextFormField), '20');
    await tap(tester, find.widgetWithText(FilledButton, 'Kaydet'));
    expect(goals.get(year)!.target, 20);
    expect(goals.get(year)!.type, ContentType.book);
    expect(find.text('1 / 20 kitap'), findsOneWidget);
    library.setStatus(SampleData.books[2], LibraryStatus.done);
    await tester.pumpAndSettle();
    expect(find.text('2 / 20 kitap'), findsOneWidget);
    await tap(tester, find.text('Hedefi düzenle'));
    await tap(tester, find.widgetWithText(ChoiceChip, 'Film'));
    await tester.enterText(find.byType(TextFormField), '5');
    await tap(tester, find.widgetWithText(FilledButton, 'Kaydet'));
    expect(goals.get(year)!.type, ContentType.film);
    expect(find.text('0 / 5 film'), findsOneWidget);
  });

  testWidgets('Detay notu store üzerinden kaydeder, düzenler ve onayla siler', (
    tester,
  ) async {
    library.add(book);
    await pump(tester, DetailScreen(item: book));
    await tap(tester, find.text('Not ekle'));
    await tester.enterText(find.byType(TextFormField), 'İlk notum');
    await tap(tester, find.widgetWithText(FilledButton, 'Kaydet'));
    expect(notes.get(book.id)!.text, 'İlk notum');
    expect(find.text('İlk notum'), findsOneWidget);
    await tap(tester, find.text('Düzenle'));
    await tester.enterText(find.byType(TextFormField), 'Yeni notum');
    await tap(tester, find.byType(SwitchListTile));
    await tap(tester, find.widgetWithText(FilledButton, 'Kaydet'));
    expect(notes.get(book.id)!.hasSpoiler, isTrue);
    expect(find.byType(ImageFiltered), findsOneWidget);
    await tap(tester, find.text('Görmek için dokun'));
    expect(find.byType(ImageFiltered), findsNothing);
    await tap(tester, find.text('Notu sil'));
    await tap(tester, find.widgetWithText(TextButton, 'Vazgeç'));
    expect(notes.get(book.id), isNotNull);
    await tap(tester, find.text('Notu sil'));
    await tap(tester, find.widgetWithText(FilledButton, 'Sil'));
    expect(notes.get(book.id), isNull);
    expect(find.text('Not ekle'), findsOneWidget);
  });

  testWidgets(
    'not bölümü yalnızca kütüphanede görünür; çıkarınca not silinir',
    (tester) async {
      await pump(tester, DetailScreen(item: book));
      await tester.scrollUntilVisible(
        find.text(book.description),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byType(NoteSection), findsNothing);
      library.add(book);
      notes.save(book.id, 'Silinecek not');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Notum'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byType(NoteSection), findsOneWidget);
      library.remove(book);
      await tester.pumpAndSettle();
      expect(notes.get(book.id), isNull);
      expect(find.byType(NoteSection), findsNothing);
    },
  );

  testWidgets('not ve hedef arayüzleri Firestore verisini yeniden gösterir', (
    tester,
  ) async {
    final db = FakeFirebaseFirestore();
    final year = DateTime.now().year;
    await goals.start('emir', db.collection('users/emir/goals'));
    await notes.start('emir', db.collection('users/emir/notes'));
    library.add(book);
    await pump(tester, const DiscoverScreen());
    await tap(tester, find.text('Bir hedef koy'));
    await tester.enterText(find.byType(TextFormField), '12');
    await tap(tester, find.widgetWithText(FilledButton, 'Kaydet'));
    await pump(tester, DetailScreen(item: book));
    await tap(tester, find.text('Not ekle'));
    await tester.enterText(find.byType(TextFormField), 'Kalıcı not');
    await tap(tester, find.widgetWithText(FilledButton, 'Kaydet'));
    expect(
      (await db.doc('users/emir/goals/$year').get()).data()!['target'],
      12,
    );
    expect(
      (await db.doc('users/emir/notes/${book.id}').get()).data()!['text'],
      'Kalıcı not',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    goals.stop();
    notes.stop();
    await goals.start('emir', db.collection('users/emir/goals'));
    await notes.start('emir', db.collection('users/emir/notes'));
    await pump(tester, const DiscoverScreen());
    await tester.scrollUntilVisible(
      find.byType(GoalCard),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('0 / 12 kitap'), findsOneWidget);
    await pump(tester, DetailScreen(item: book));
    await tester.scrollUntilVisible(
      find.text('Kalıcı not'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Kalıcı not'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await goals.start('other', db.collection('users/other/goals'));
    await notes.start('other', db.collection('users/other/notes'));
    expect(goals.get(year), isNull);
    expect(notes.get(book.id), isNull);
  });
}

class _ContentFake implements ContentService {
  @override
  Future<ContentItem> getDetails(ContentItem item) async => item;
  @override
  Future<List<ContentItem>> getPopular({int page = 1}) async => [];
  @override
  Future<List<ContentItem>> search(String query, {int page = 1}) async => [];
  @override
  Future<List<ContentItem>> getByGenre(Genre genre, {int page = 1}) async => [];
}
