import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arsiv_app/core/config/genre_map.dart';
import 'package:arsiv_app/core/theme/app_theme.dart';
import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/models/search_filter.dart';
import 'package:arsiv_app/screens/search/search_screen.dart';
import 'package:arsiv_app/services/app_services.dart';
import 'package:arsiv_app/services/auth_service.dart';
import 'package:arsiv_app/services/content_service.dart';
import 'package:arsiv_app/services/library_store.dart';
import 'package:arsiv_app/widgets/search_filter_bar.dart';

/// İnternete çıkmayan sahte servis; kaç istek geldiğini sayar.
class CountingService implements ContentService {
  CountingService(this.items);
  final List<ContentItem> items;
  int requests = 0;

  @override
  Future<List<ContentItem>> getPopular({int page = 1}) async {
    requests++;
    return page == 1 ? items : const [];
  }

  @override
  Future<List<ContentItem>> search(String query, {int page = 1}) async {
    requests++;
    return items;
  }

  @override
  Future<List<ContentItem>> getByGenre(Genre genre, {int page = 1}) async {
    requests++;
    return items;
  }

  @override
  Future<ContentItem> getDetails(ContentItem item) async => item;
}

ContentItem item(String title, ContentType type, int year, double rating) =>
    ContentItem(
      id: title,
      type: type,
      title: title,
      year: year,
      rating: rating,
      genres: const [],
      description: '',
      meta: '',
      artColors: const [Color(0xFF000000), Color(0xFFFFFFFF)],
    );

late CountingService films;
late CountingService books;
late CountingService games;

void usePhoneScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
}

Future<void> pumpSearch(WidgetTester tester) async {
  usePhoneScreen(tester);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.dark(),
    home: const Scaffold(body: SearchScreen()),
  ));
  await tester.pumpAndSettle();
}

/// Paneli açar, kaydırıcıyı en sağa/sola sürükler ve "Uygula"ya basar.
Future<void> openSheet(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('search-filter-button')));
  await tester.pumpAndSettle();
}

Future<void> applySheet(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('filter-sheet-apply')));
  await tester.pumpAndSettle();
}

int requestCount() => films.requests + books.requests + games.requests;

void main() {
  setUp(() {
    films = CountingService([
      item('Demir Adam', ContentType.film, 2008, 7.7),
      item('Kalki', ContentType.film, 2024, 6.4),
    ]);
    books = CountingService([
      item('Sefiller', ContentType.book, 1862, 9.0),
    ]);
    games = CountingService([
      item('Witcher 3', ContentType.game, 2015, 9.3),
      item('GTA V', ContentType.game, 2013, 8.9),
    ]);
    AppServices.films = films;
    AppServices.books = books;
    AppServices.games = games;
    LibraryStore.instance.stop();
    AuthService.instance = AuthService(
      auth: MockFirebaseAuth(signedIn: true),
      firestore: FakeFirebaseFirestore(),
    );
  });

  testWidgets('tür çipleri ContentType.values\'tan gelir', (tester) async {
    await pumpSearch(tester);
    final chips = find.byKey(const Key('search-type-chips'));
    // Çipler yatay kayar; ekran dışındakiler de sayılır.
    Finder chip(String label) => find.descendant(
        of: chips,
        matching: find.text(label, skipOffstage: false),
        skipOffstage: false);
    expect(chip('Tümü'), findsOneWidget);
    // "Diziler" ContentType.tv eklenince kendiliğinden çıkar.
    for (final type in ContentType.values) {
      await tester.dragUntilVisible(chip(type.plural), chips, const Offset(-80, 0));
      expect(chip(type.plural), findsOneWidget, reason: type.plural);
    }
    expect(find.byTooltip('Filtreler'), findsOneWidget);
  });

  testWidgets('en düşük puan filtresi sonuçları süzer ve istek atmaz',
      (tester) async {
    await pumpSearch(tester);
    expect(find.text('Kalki'), findsOneWidget);
    final before = requestCount();

    await openSheet(tester);
    // Kaydırıcıyı sağa sürükle: en düşük puan 9'a çıkar.
    await tester.drag(
        find.byKey(const Key('filter-rating-slider')), const Offset(600, 0));
    await tester.pumpAndSettle();
    expect(find.text('★ 9+'), findsWidgets);
    await applySheet(tester);

    expect(find.text('Witcher 3'), findsOneWidget);
    expect(find.text('Sefiller'), findsOneWidget);
    expect(find.text('Kalki'), findsNothing);
    expect(find.text('Demir Adam'), findsNothing);
    expect(find.byTooltip('Filtreler (1 seçili)'), findsOneWidget);
    expect(requestCount(), before, reason: 'puan filtresi yerelde uygulanır');
  });

  testWidgets('sıralama yıla göre değişir', (tester) async {
    await pumpSearch(tester);

    /// [a] ızgarada [b]'den önce mi? (3'lü ızgara: önce satır, sonra sütun)
    bool before(String a, String b) {
      final pa = tester.getTopLeft(find.text(a, skipOffstage: false));
      final pb = tester.getTopLeft(find.text(b, skipOffstage: false));
      return pa.dy < pb.dy || (pa.dy == pb.dy && pa.dx < pb.dx);
    }

    // Popülerlikte API sırası: Demir Adam (2008), Kalki'den (2024) önce.
    expect(before('Demir Adam', 'Kalki'), isTrue);

    await openSheet(tester);
    await tester.tap(find.text('Yıl'));
    await tester.pumpAndSettle();
    await applySheet(tester);

    // Yıl sırasında yeni olan önce.
    expect(before('Kalki', 'Demir Adam'), isTrue);
    expect(before('Witcher 3', 'GTA V'), isTrue);
    expect(find.text('Yıl sırası'), findsOneWidget);
  });

  testWidgets('hiç sonuç kalmazsa mesaj çıkar, Temizle geri getirir',
      (tester) async {
    await pumpSearch(tester);
    await openSheet(tester);
    await tester.drag(
        find.byKey(const Key('filter-rating-slider')), const Offset(600, 0));
    await tester.pumpAndSettle();
    await applySheet(tester);

    // Yalnızca filmler: 9+ puanlı film yok.
    await tester.ensureVisible(find.text('Filmler'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Filmler'));
    await tester.pumpAndSettle();
    expect(find.text('Bu filtrelerle sonuç yok'), findsOneWidget);

    await tester.tap(find.byKey(const Key('search-filter-clear')));
    await tester.pumpAndSettle();
    expect(find.text('Bu filtrelerle sonuç yok'), findsNothing);
    expect(find.text('Demir Adam'), findsOneWidget);
    expect(find.text('Kalki'), findsOneWidget);
    // Tür seçimi (Filmler) korunur, puan filtresi kalkar.
    expect(find.byTooltip('Filtreler'), findsOneWidget);
    expect(find.text('Witcher 3'), findsNothing);
  });

  testWidgets('yıl kaydırıcısı aralığı ayarlar, özet çipi silinebilir',
      (tester) async {
    await pumpSearch(tester);
    await openSheet(tester);
    final slider = find.byKey(const Key('filter-year-slider'));
    final rect = tester.getRect(slider);
    // Sol tutamacı ortalara sürükle: alt sınır yaklaşık 1960'lar olur.
    await tester.dragFrom(
        Offset(rect.left + 24, rect.center.dy), Offset(rect.width * 0.5, 0));
    await tester.pumpAndSettle();
    final label = tester.widget<Text>(find.byKey(const Key('filter-year-label')));
    expect(label.data, endsWith('ve sonrası'));
    await applySheet(tester);

    expect(find.text('Sefiller'), findsNothing, reason: '1862 gizlenir');
    expect(find.text('Kalki'), findsOneWidget);

    // Özet çipindeki ✕ ile yıl filtresi kalkar.
    await tester.tap(find.byTooltip('Kaldır').first);
    await tester.pumpAndSettle();
    expect(find.text('Sefiller'), findsOneWidget);
  });

  testWidgets('panel kapatılırsa filtre değişmez', (tester) async {
    await pumpSearch(tester);
    await openSheet(tester);
    await tester.drag(
        find.byKey(const Key('filter-rating-slider')), const Offset(600, 0));
    await tester.pumpAndSettle();
    // Uygula'ya basmadan dışarı dokunup kapat.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('Kalki'), findsOneWidget);
    expect(find.byTooltip('Filtreler'), findsOneWidget);
  });

  testWidgets('SearchFilterBar tür seçimini bildirir', (tester) async {
    SearchFilter? changed;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(
        body: SearchFilterBar(
          filter: const SearchFilter(),
          onChanged: (f) => changed = f,
        ),
      ),
    ));
    await tester.ensureVisible(find.text('Oyunlar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Oyunlar'));
    expect(changed, const SearchFilter(type: ContentType.game));
    expect(find.byKey(const Key('search-filter-clear')), findsNothing,
        reason: 'filtre yokken Temizle görünmez');
  });
}
