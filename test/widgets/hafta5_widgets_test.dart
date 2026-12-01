import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arsiv_app/core/theme/app_theme.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/widgets/goal_card.dart';
import 'package:arsiv_app/widgets/goal_dialog.dart';
import 'package:arsiv_app/widgets/note_section.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: child,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder save() => find.widgetWithText(FilledButton, 'Kaydet');
  Finder cancel() => find.widgetWithText(TextButton, 'Vazgeç');

  group('Yıllık hedef arayüzü', () {
    testWidgets('hedef yokken oluşturma diyaloğu açılır', (tester) async {
      ContentType? savedType;
      int? savedTarget;
      await pump(
        tester,
        GoalCard(
          year: 2026,
          onSave: (type, target) async {
            savedType = type;
            savedTarget = target;
          },
        ),
      );
      expect(find.text('2026 hedefim'), findsOneWidget);
      await tap(tester, find.text('Bir hedef koy'));
      expect(find.byType(GoalDialog), findsOneWidget);
      for (final invalid in ['', '0', '-1', '501', '1.5', 'abc']) {
        await tester.enterText(find.byType(TextFormField), invalid);
        await tap(tester, save());
        expect(find.text('1 ile 500 arasında tam sayı gir.'), findsOneWidget);
        expect(savedTarget, isNull);
      }
      await tester.enterText(find.byType(TextFormField), '500');
      await tap(tester, find.widgetWithText(ChoiceChip, 'Oyun'));
      await tap(tester, save());
      expect(savedType, ContentType.game);
      expect(savedTarget, 500);
      expect(find.byType(GoalDialog), findsNothing);
    });

    testWidgets('mevcut hedef düzenleme alanlarına taşınır', (tester) async {
      int? saved;
      await pump(
        tester,
        GoalCard(
          year: 2026,
          type: ContentType.book,
          target: 20,
          completed: 12,
          onSave: (_, target) async => saved = target,
        ),
      );
      expect(find.text('12 / 20 kitap'), findsOneWidget);
      expect(
        tester
            .widget<CircularProgressIndicator>(
              find.byType(CircularProgressIndicator),
            )
            .value,
        0.6,
      );
      await tap(tester, find.text('Hedefi düzenle'));
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField))
            .controller!
            .text,
        '20',
      );
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Kitap'))
            .selected,
        isTrue,
      );
      await tester.enterText(find.byType(TextFormField), '1');
      await tap(tester, save());
      expect(saved, 1);
    });

    testWidgets('hedef aşılınca gerçek sayı kalır, halka yüzde yüzdür', (
      tester,
    ) async {
      await pump(
        tester,
        GoalCard(
          year: 2026,
          type: ContentType.film,
          target: 20,
          completed: 25,
          onSave: (_, _) async {},
        ),
      );
      expect(find.text('25 / 20 film'), findsOneWidget);
      expect(find.text('Hedefini tamamladın!'), findsOneWidget);
      expect(
        tester
            .widget<CircularProgressIndicator>(
              find.byType(CircularProgressIndicator),
            )
            .value,
        1,
      );
    });

    testWidgets('vazgeç kaydetme çağırmaz', (tester) async {
      var calls = 0;
      await pump(
        tester,
        GoalCard(
          year: 2026,
          onSave: (_, _) async {
            calls++;
          },
        ),
      );
      await tap(tester, find.text('Bir hedef koy'));
      await tester.enterText(find.byType(TextFormField), '20');
      await tap(tester, cancel());
      expect(calls, 0);
      expect(find.byType(GoalDialog), findsNothing);
    });

    testWidgets('kayıt hatası hedefi korur ve yeniden denenebilir', (
      tester,
    ) async {
      var calls = 0;
      await pump(
        tester,
        GoalCard(
          year: 2026,
          onSave: (_, _) async {
            if (++calls == 1) throw StateError('reddedildi');
          },
        ),
      );
      await tap(tester, find.text('Bir hedef koy'));
      await tester.enterText(find.byType(TextFormField), '35');
      await tap(tester, save());
      expect(find.text('Kaydedilemedi. Tekrar dene.'), findsOneWidget);
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField))
            .controller!
            .text,
        '35',
      );
      await tap(tester, save());
      expect(calls, 2);
      expect(find.byType(GoalDialog), findsNothing);
    });

    testWidgets('kayıt sürerken ikinci istek ve vazgeç engellenir', (
      tester,
    ) async {
      final pending = Completer<void>();
      var calls = 0;
      await pump(
        tester,
        GoalCard(
          year: 2026,
          onSave: (_, _) {
            calls++;
            return pending.future;
          },
        ),
      );
      await tap(tester, find.text('Bir hedef koy'));
      await tester.enterText(find.byType(TextFormField), '20');
      await tester.tap(save());
      await tester.pump();
      expect(tester.widget<TextButton>(cancel()).onPressed, isNull);
      final saving = find.descendant(
        of: find.byType(GoalDialog),
        matching: find.byType(FilledButton),
      );
      expect(tester.widget<FilledButton>(saving).onPressed, isNull);
      expect(calls, 1);
      pending.complete();
      await tester.pumpAndSettle();
      expect(find.byType(GoalDialog), findsNothing);
    });

    testWidgets('dar ekranda büyük yazıyla taşma olmaz', (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
            child: Scaffold(
              body: SingleChildScrollView(
                child: GoalCard(
                  year: 2026,
                  target: 500,
                  completed: 125,
                  onSave: (_, _) async {},
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      await tap(tester, find.text('Hedefi düzenle'));
      expect(tester.takeException(), isNull);
    });
  });

  group('Kişisel not arayüzü', () {
    NoteSection section({
      String id = 'book-1',
      bool inLibrary = true,
      String? text,
      bool spoiler = false,
      Future<void> Function(String, bool)? onSave,
      Future<void> Function()? onDelete,
    }) => NoteSection(
      itemId: id,
      inLibrary: inLibrary,
      text: text,
      hasSpoiler: spoiler,
      onSave: onSave ?? (_, _) async {},
      onDelete: onDelete ?? () async {},
    );

    testWidgets('kütüphanede olmayan içerikte hiç görünmez', (tester) async {
      await pump(tester, section(inLibrary: false, text: 'Gizli not'));
      expect(find.text('Notum'), findsNothing);
      expect(find.text('Gizli not'), findsNothing);
      expect(find.byType(TextFormField), findsNothing);
    });

    testWidgets('boş ve uzun not reddedilir; 1000 karakter kaydedilir', (
      tester,
    ) async {
      String? saved;
      bool? spoiler;
      await pump(
        tester,
        section(
          onSave: (value, hasSpoiler) async {
            saved = value;
            spoiler = hasSpoiler;
          },
        ),
      );
      await tap(tester, find.text('Not ekle'));
      await tester.enterText(find.byType(TextFormField), '   ');
      await tap(tester, save());
      expect(find.text('Bir not yaz.'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'a' * 1001);
      await tap(tester, save());
      expect(find.text('Not en fazla 1000 karakter olabilir.'), findsOneWidget);
      expect(saved, isNull);
      await tester.enterText(find.byType(TextFormField), 'a' * 1000);
      await tap(tester, find.byType(SwitchListTile));
      await tap(tester, save());
      expect(saved, 'a' * 1000);
      expect(spoiler, isTrue);
    });

    testWidgets('düzenleme ve vazgeç mevcut notu değiştirmez', (tester) async {
      var calls = 0;
      await pump(
        tester,
        section(
          text: 'Önceki not',
          onSave: (_, _) async {
            calls++;
          },
        ),
      );
      await tap(tester, find.text('Düzenle'));
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField))
            .controller!
            .text,
        'Önceki not',
      );
      await tester.enterText(find.byType(TextFormField), 'Taslak');
      await tap(tester, cancel());
      expect(calls, 0);
      expect(find.text('Önceki not'), findsOneWidget);
      expect(find.text('Taslak'), findsNothing);
    });

    testWidgets('spoiler dokununca açılır ve tekrar gizlenebilir', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        await pump(tester, section(text: 'Sondaki sürpriz', spoiler: true));
        expect(find.byType(ImageFiltered), findsOneWidget);
        expect(find.bySemanticsLabel('Sondaki sürpriz'), findsNothing);
        await tap(tester, find.text('Görmek için dokun'));
        expect(find.byType(ImageFiltered), findsNothing);
        await tap(tester, find.text('Spoileri gizle'));
        expect(find.byType(ImageFiltered), findsOneWidget);
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('başka içeriğe geçildiğinde spoiler yeniden gizlenir', (
      tester,
    ) async {
      await pump(tester, section(text: 'İlk not', spoiler: true));
      await tap(tester, find.text('Görmek için dokun'));
      await pump(
        tester,
        section(id: 'book-2', text: 'İkinci not', spoiler: true),
      );
      expect(find.byType(ImageFiltered), findsOneWidget);
      expect(find.text('İlk not'), findsNothing);
    });

    testWidgets('not ancak onay verilince silinir', (tester) async {
      var calls = 0;
      await pump(
        tester,
        section(
          text: 'Notum burada',
          onDelete: () async {
            calls++;
          },
        ),
      );
      await tap(tester, find.text('Notu sil'));
      expect(find.text('Not silinsin mi?'), findsOneWidget);
      expect(calls, 0);
      await tap(tester, cancel());
      expect(calls, 0);
      await tap(tester, find.text('Notu sil'));
      await tap(tester, find.widgetWithText(FilledButton, 'Sil'));
      expect(calls, 1);
    });

    testWidgets('kayıt hatasında taslak korunur ve yeniden denenir', (
      tester,
    ) async {
      var calls = 0;
      await pump(
        tester,
        section(
          onSave: (_, _) async {
            if (++calls == 1) throw StateError('reddedildi');
          },
        ),
      );
      await tap(tester, find.text('Not ekle'));
      await tester.enterText(find.byType(TextFormField), 'Kaybolmayan taslak');
      await tap(tester, save());
      expect(find.text('Kaydedilemedi. Tekrar dene.'), findsOneWidget);
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField))
            .controller!
            .text,
        'Kaybolmayan taslak',
      );
      await tap(tester, save());
      expect(calls, 2);
      expect(find.byType(TextFormField), findsNothing);
    });

    testWidgets('silme hatasında mevcut not görünür kalır', (tester) async {
      await pump(
        tester,
        section(
          text: 'Silinemeyen not',
          onDelete: () async => throw StateError('reddedildi'),
        ),
      );
      await tap(tester, find.text('Notu sil'));
      await tap(tester, find.widgetWithText(FilledButton, 'Sil'));
      expect(find.text('Silinemeyen not'), findsOneWidget);
      expect(find.text('Kaydedilemedi. Tekrar dene.'), findsOneWidget);
    });

    testWidgets('kayıt sürerken kontroller kilitlenir', (tester) async {
      final pending = Completer<void>();
      var calls = 0;
      await pump(
        tester,
        section(
          onSave: (_, _) {
            calls++;
            return pending.future;
          },
        ),
      );
      await tap(tester, find.text('Not ekle'));
      await tester.enterText(find.byType(TextFormField), 'Bir not');
      await tester.tap(save());
      await tester.pump();
      expect(tester.widget<FilledButton>(save()).onPressed, isNull);
      expect(tester.widget<TextButton>(cancel()).onPressed, isNull);
      expect(
        tester.widget<TextFormField>(find.byType(TextFormField)).enabled,
        isFalse,
      );
      expect(calls, 1);
      pending.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('kütüphaneden çıkarılınca taslak temizlenir', (tester) async {
      await pump(tester, section());
      await tap(tester, find.text('Not ekle'));
      await tester.enterText(find.byType(TextFormField), 'Taslak');
      await pump(tester, section(inLibrary: false));
      expect(find.text('Notum'), findsNothing);
      await pump(tester, section());
      expect(find.text('Not ekle'), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
    });
  });
}
