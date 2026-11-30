import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arsiv_app/core/auth_gate.dart';
import 'package:arsiv_app/core/theme/app_theme.dart';
import 'package:arsiv_app/screens/library/collections_tab.dart';
import 'package:arsiv_app/screens/library/library_screen.dart';
import 'package:arsiv_app/screens/profile/payment_screen.dart';
import 'package:arsiv_app/services/auth_service.dart';
import 'package:arsiv_app/services/collection_store.dart';
import 'package:arsiv_app/services/library_store.dart';
import 'package:arsiv_app/services/sample_data.dart';
import 'package:arsiv_app/widgets/add_to_collection_sheet.dart';
import 'package:arsiv_app/widgets/poster_art.dart';

void main() {
  final collections = CollectionStore.instance;
  final library = LibraryStore.instance;
  final item = SampleData.films.first;

  setUp(() {
    collections.stop();
    library.stop();
  });
  tearDown(() {
    collections.stop();
    library.stop();
  });

  Future<void> pump(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(body: child),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openPanel(WidgetTester tester) async {
    await pump(tester, Builder(
      builder: (context) => TextButton(
        onPressed: () => showAddToCollectionSheet(context, item),
        child: const Text('Paneli aç'),
      ),
    ));
    await tap(tester, find.text('Paneli aç'));
  }

  testWidgets('Kütüphanem Koleksiyonlar sekmesini açar', (tester) async {
    await pump(tester, const LibraryScreen());
    await tap(tester, find.text('Koleksiyonlar'));
    expect(find.text('Henüz koleksiyonun yok.'), findsOneWidget);
    expect(find.text('Yeni koleksiyon'), findsOneWidget);
    expect(find.text('Son eklenen'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('koleksiyon adı doğrulanır; oluşturulan kart görünür', (
    tester,
  ) async {
    await pump(tester, const CollectionsTab());
    await tap(tester, find.text('Yeni koleksiyon'));
    await tester.enterText(find.byType(TextFormField), '   ');
    await tap(tester, find.text('Oluştur'));
    expect(find.text('Koleksiyon adı boş olamaz.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'a' * 41);
    await tap(tester, find.text('Oluştur'));
    expect(find.text('Koleksiyon adı en fazla 40 karakter olabilir.'),
        findsOneWidget);
    expect(collections.collections, isEmpty);
    await tester.enterText(find.byType(TextFormField), ' Yaz tatili ');
    await tap(tester, find.text('Oluştur'));
    expect(find.text('Yaz tatili'), findsOneWidget);
    expect(find.text('0 içerik'), findsOneWidget);
    expect(collections.collections.single.name, 'Yaz tatili');
  });

  testWidgets('kart içerik sayısını ve ilk dört afişi gösterir', (tester) async {
    final collection = collections.create('Karışık liste');
    for (final film in SampleData.films.take(5)) {
      collections.addItem(collection.id, film);
    }
    await pump(tester, const CollectionsTab());
    expect(find.text('5 içerik'), findsOneWidget);
    final posters = tester.widgetList<PosterArt>(find.byType(PosterArt));
    expect(posters.map((p) => p.item.id),
        SampleData.films.take(4).map((film) => film.id));
    expect(tester.takeException(), isNull);
  });

  testWidgets('yeniden adlandırma kart ve ekran başlığına yansır', (
    tester,
  ) async {
    collections.create('Eski ad');
    await pump(tester, const CollectionsTab());
    await tap(tester, find.text('Eski ad'));
    await tap(tester, find.byTooltip('Koleksiyon işlemleri'));
    await tap(tester, find.text('Yeniden adlandır'));
    await tester.enterText(find.byType(TextFormField), 'Yeni ad');
    await tap(tester, find.text('Kaydet'));
    expect(find.widgetWithText(AppBar, 'Yeni ad'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Yeni ad'), findsOneWidget);
    expect(find.text('Eski ad'), findsNothing);
  });

  testWidgets('silme onay ister; koleksiyon silinse de kütüphane kalır', (
    tester,
  ) async {
    final collection = collections.create('Silinecek liste');
    collections.addItem(collection.id, item);
    await pump(tester, const CollectionsTab());
    await tap(tester, find.text('Silinecek liste'));
    await tap(tester, find.byTooltip('Koleksiyon işlemleri'));
    await tap(tester, find.text('Koleksiyonu sil'));
    expect(collections.byId(collection.id), isNotNull);
    await tap(tester, find.text('Vazgeç'));
    expect(collections.byId(collection.id), isNotNull);
    await tap(tester, find.byTooltip('Koleksiyon işlemleri'));
    await tap(tester, find.text('Koleksiyonu sil'));
    await tap(tester, find.widgetWithText(FilledButton, 'Sil'));
    expect(collections.byId(collection.id), isNull);
    expect(library.contains(item), isTrue);
    expect(find.text('Henüz koleksiyonun yok.'), findsOneWidget);
  });

  testWidgets('kaydırarak çıkarma yalnızca koleksiyon üyeliğini kaldırır', (
    tester,
  ) async {
    final collection = collections.create('Liste');
    collections.addItem(collection.id, item);
    await pump(tester, const CollectionsTab());
    await tap(tester, find.text('Liste'));
    await tester.drag(find.byType(Dismissible), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(collection.contains(item.id), isFalse);
    expect(library.contains(item), isTrue);
    expect(find.textContaining('Bu koleksiyon boş.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('panel birden çok listeye ekler; ilk ekleme kütüphaneye de yazar', (
    tester,
  ) async {
    final first = collections.create('Birinci');
    final second = collections.create('İkinci');
    await openPanel(tester);
    await tap(tester, find.text('Birinci'));
    await tap(tester, find.text('İkinci'));
    expect(first.contains(item.id), isTrue);
    expect(second.contains(item.id), isTrue);
    expect(library.entryFor(item)!.status.name, 'planned');
    await tap(tester, find.text('Birinci'));
    expect(first.contains(item.id), isFalse);
    expect(second.contains(item.id), isTrue);
    expect(library.contains(item), isTrue);
  });

  testWidgets('panelde yeni koleksiyon oluşturulabilir', (tester) async {
    await openPanel(tester);
    expect(find.textContaining('Henüz koleksiyonun yok.'), findsOneWidget);
    await tap(tester, find.text('Yeni koleksiyon'));
    await tester.enterText(find.byType(TextFormField), 'Yeni liste');
    await tap(tester, find.text('Oluştur'));
    await tap(tester, find.text('Yeni liste'));
    expect(collections.collections.single.contains(item.id), isTrue);
  });

  testWidgets('dolu koleksiyona ekleme reddedilince hata gösterilir', (
    tester,
  ) async {
    final collection = collections.create('Dolu liste');
    collection.itemIds.addAll(List.generate(200, (i) => 'dolu-$i'));
    await openPanel(tester);
    await tap(tester, find.text('Dolu liste'));
    expect(find.text('Kaydedilemedi. Tekrar dene.'), findsOneWidget);
    expect(collection.itemIds, hasLength(200));
    expect(collection.contains(item.id), isFalse);
    expect(library.contains(item), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Premium bağlantısı demo akışını açar; free plan değişmez', (
    tester,
  ) async {
    final firestore = FakeFirebaseFirestore();
    final auth = MockFirebaseAuth(
      signedIn: true,
      mockUser: MockUser(uid: 'emir', email: 'emir@ornek.com'),
    );
    final service = AuthService(auth: auth, firestore: firestore);
    await firestore.doc('users/emir').set({'plan': 'free', 'name': 'Emir'});
    await pump(tester, Builder(
      builder: (context) => TextButton(
        onPressed: () => openProfile(context, service: service),
        child: const Text('Hesabı aç'),
      ),
    ));
    await tap(tester, find.text('Hesabı aç'));
    await tap(tester, find.text("Premium'a geç"));
    expect(find.byType(PaymentScreen), findsOneWidget);
    expect(find.text('Aylık'), findsOneWidget);
    expect(find.text('Yıllık'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tap(tester, find.text('Yıllık'));
    final pay = find.widgetWithText(FilledButton, 'Demo ödemeyi tamamla');
    await tester.ensureVisible(pay);
    await tester.tap(pay);
    await tester.pump();
    expect(find.text('Demo ödeme tamamlandı'), findsNothing);
    expect(tester.widget<FilledButton>(
      find.descendant(of: find.byType(PaymentScreen),
          matching: find.byType(FilledButton)),
    ).onPressed, isNull);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Demo ödeme tamamlandı'), findsOneWidget);
    expect(find.text('Yıllık plan seçildi.'), findsOneWidget);
    expect((await firestore.doc('users/emir').get()).data(),
        {'plan': 'free', 'name': 'Emir'});
    await tap(tester, find.text('Hesabıma dön'));
    expect(find.text('Ücretsiz'), findsOneWidget);
  });
}
