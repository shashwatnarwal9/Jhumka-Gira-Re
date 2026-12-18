import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/application/providers.dart';
import 'package:jhumka_gira_re/data/fakes.dart';
import 'package:jhumka_gira_re/domain/entities/item.dart';
import 'package:jhumka_gira_re/domain/entities/item_category.dart';
import 'package:jhumka_gira_re/presentation/widgets/item_thumbnail.dart';

void main() {
  Future<void> pump(WidgetTester tester, Item item) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          photoStoreProvider.overrideWithValue(const LocalPhotoStore()),
        ],
        child: MaterialApp(
          home: Scaffold(body: ItemThumbnail(item: item)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('TC-34 FR-4.6 shows the source photo of an item', (
    tester,
  ) async {
    await pump(
      tester,
      const Item(
        id: 'i1',
        tripId: 't1',
        name: 'keys',
        category: ItemCategory.keys,
        sourcePhotoKeys: ['local:/photos/item-1.jpg'],
      ),
    );
    final image = tester.widget<Image>(find.byType(Image));
    expect(image.image, isA<FileImage>());
    expect((image.image as FileImage).file.path, endsWith('item-1.jpg'));
  });

  testWidgets('an item added by hand shows a placeholder icon', (tester) async {
    await pump(
      tester,
      const Item(
        id: 'i2',
        tripId: 't1',
        name: 'blue umbrella',
        category: ItemCategory.umbrella,
        addedManually: true,
      ),
    );
    expect(find.byType(Image), findsNothing);
    expect(find.byIcon(Icons.diamond_outlined), findsOneWidget);
  });
}
