import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arsiv_app/widgets/library_search_bar.dart';

void main() {
  late TextEditingController controller;
  late List<String> changes;

  setUp(() {
    controller = TextEditingController();
    changes = [];
  });
  tearDown(() => controller.dispose());

  Future<void> pumpBar(WidgetTester tester) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LibrarySearchBar(
              controller: controller,
              onChanged: changes.add,
            ),
          ),
        ),
      );

  testWidgets('yazılan metin bildirilir, temizle butonu görünür',
      (WidgetTester tester) async {
    await pumpBar(tester);
    expect(find.byTooltip('Aramayı temizle'), findsNothing);

    await tester.enterText(find.byType(TextField), 'kurk');
    await tester.pump();

    expect(changes.last, 'kurk');
    expect(find.byTooltip('Aramayı temizle'), findsOneWidget);
  });

  testWidgets('temizle butonu aramayı boşaltır ve bildirir',
      (WidgetTester tester) async {
    await pumpBar(tester);
    await tester.enterText(find.byType(TextField), 'sabahattin');
    await tester.pump();

    await tester.tap(find.byTooltip('Aramayı temizle'));
    await tester.pump();

    expect(controller.text, isEmpty);
    expect(changes.last, '');
    expect(find.byTooltip('Aramayı temizle'), findsNothing);
  });
}
