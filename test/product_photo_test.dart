import 'dart:convert';
import 'dart:typed_data';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shakti_saree/admin/data/providers/backend_providers.dart';
import 'package:shakti_saree/admin/screens/products_screen.dart';
import 'package:shakti_saree/admin/styles/app_theme.dart';
import 'package:shakti_saree/admin/utils/embedded_photo.dart';
import 'package:shakti_saree/admin/widgets/common/labelled_field.dart';
import 'package:shakti_saree/admin/widgets/common/local_asset_image.dart';
import 'package:shakti_saree/admin/widgets/products/product_tile.dart';
import 'package:shakti_saree/user/widgets/shop_image.dart';

import 'support/firestore_seed.dart';

/// A product's picture is the path of one of the app's own, chosen from
/// assets/images on the product form, and both the admin panel and the shop
/// paint it. A photo a listing was saved with before still shows.

/// A one-pixel PNG: a real picture, so painting it exercises the decoder.
final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGA'
  'hKmMIQAAAABJRU5ErkJggg==',
);

/// The seeded listing's document, and how it is named on the list.
const _seededDoc = 'g5ZYM2jLRvGGJJzRbL7w';
const _seededName = 'Banarasi Silk Saree';

/// The Products tab on a fake database holding what the live one does.
Future<FakeFirebaseFirestore> _openCatalogue(
  WidgetTester tester, {
  Future<void> Function(FakeFirebaseFirestore db)? before,
}) async {
  // Tall enough that the whole form builds — a ListView only makes what fits.
  tester.view.physicalSize = const Size(390, 2600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final db = await seededFirestore();
  await before?.call(db);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [firestoreProvider.overrideWithValue(db)],
      child: MaterialApp(
        theme: AppTheme.light,
        home: const MediaQuery(
          data: MediaQueryData(padding: EdgeInsets.only(top: 47)),
          child: ProductsScreen(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return db;
}

Finder _field(String label) => find.descendant(
  of: find.ancestor(of: find.text(label), matching: find.byType(LabelledField)),
  matching: find.byType(TextField),
);

Finder _tileFor(String name) =>
    find.ancestor(of: find.text(name), matching: find.byType(ProductTile));

/// Opens the picture box's sheet and taps one of the app's own pictures.
Future<void> _choose(WidgetTester tester, String path) async {
  await tester.tap(find.text('Choose product picture'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey('picture:$path')));
  await tester.pumpAndSettle();
}

Future<void> _openEditor(WidgetTester tester, String name) async {
  await tester.tap(
    find.descendant(of: _tileFor(name), matching: find.byIcon(Icons.edit_outlined)),
  );
  await tester.pumpAndSettle();
}

Future<void> _fillNewListing(WidgetTester tester) async {
  await tester.enterText(_field('Product Name'), 'Gulabi Banarasi Saree');
  await tester.enterText(_field('SKU Code'), 'SS-1030');
  await tester.enterText(_field('Price (₹)'), '999');
  await tester.enterText(_field('Stock Qty'), '10');
  await tester.pumpAndSettle();
}

Future<Map<String, dynamic>> _stored(
  FakeFirebaseFirestore db,
  String productId,
) async {
  final found = await db
      .collection('products')
      .where('product_id', isEqualTo: productId)
      .get();
  return found.docs.single.data();
}

/// The asset a tile draws, or null when it draws its tint.
String? _assetIn(WidgetTester tester, Finder tile) {
  final found = find.descendant(of: tile, matching: find.byType(Image));
  if (found.evaluate().isEmpty) return null;
  final image = tester.widget<Image>(found).image;
  return image is AssetImage ? image.assetName : '$image';
}

void main() {
  group('the product form takes a picture from the app', () {
    testWidgets('a new listing is saved with the path of the picture chosen', (
      tester,
    ) async {
      final db = await _openCatalogue(tester);
      await tester.tap(find.bySemanticsLabel('Add product'));
      await tester.pumpAndSettle();
      expect(find.text('From assets/images in the app'), findsOneWidget);

      await _choose(tester, 'assets/images/image3.png');
      // One picture per listing, so there is no tile for another.
      expect(find.text('1 of 1 selected'), findsOneWidget);
      expect(find.bySemanticsLabel('Add another image'), findsNothing);

      await _fillNewListing(tester);
      await tester.tap(find.text('Publish'));
      await tester.pumpAndSettle();

      expect((await _stored(db, 'SS-1030'))['image'], 'assets/images/image3.png');
      expect(
        _assetIn(tester, _tileFor('Gulabi Banarasi Saree')),
        'assets/images/image3.png',
      );
    });

    testWidgets('editing shows the picture it has, and keeps it', (tester) async {
      final db = await _openCatalogue(tester);

      await _openEditor(tester, _seededName);
      // The current picture, not an empty box.
      expect(find.bySemanticsLabel('image1.png'), findsOneWidget);
      await tester.enterText(_field('Price (₹)'), '2599');
      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      final stored = await _stored(db, 'PROD_001');
      expect(stored['price'], 2599);
      expect(stored['image'], 'assets/images/image1.png');
    });

    testWidgets('choosing another picture replaces it', (tester) async {
      final db = await _openCatalogue(tester);

      await _openEditor(tester, _seededName);
      await tester.tap(find.bySemanticsLabel('Remove image1.png'));
      await tester.pumpAndSettle();
      await _choose(tester, 'assets/images/image2.png');
      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      expect((await _stored(db, 'PROD_001'))['image'], 'assets/images/image2.png');
      expect(_assetIn(tester, _tileFor(_seededName)), 'assets/images/image2.png');
    });

    testWidgets('taking the picture off stores none', (tester) async {
      final db = await _openCatalogue(tester);

      await _openEditor(tester, _seededName);
      await tester.tap(find.bySemanticsLabel('Remove image1.png'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      expect((await _stored(db, 'PROD_001'))['image'], '');
      expect(_assetIn(tester, _tileFor(_seededName)), isNull);
      expect(
        find.descendant(
          of: _tileFor(_seededName),
          matching: find.byIcon(Icons.image_outlined),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a photo a listing was saved with before is kept', (
      tester,
    ) async {
      final photo = EmbeddedPhoto.encode(_png);
      final db = await _openCatalogue(
        tester,
        before: (db) =>
            db.collection('products').doc(_seededDoc).update({'image': photo}),
      );

      await _openEditor(tester, _seededName);
      expect(find.bySemanticsLabel('Saved photo'), findsOneWidget);
      // Said plainly, so the admin knows to pick one from assets/images.
      expect(find.textContaining('uploaded photo'), findsOneWidget);
      await tester.enterText(_field('Price (₹)'), '2599');
      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      expect((await _stored(db, 'PROD_001'))['image'], photo);
    });

    testWidgets('an uploaded photo swapped for a picture loses the note', (
      tester,
    ) async {
      final photo = EmbeddedPhoto.encode(_png);
      final db = await _openCatalogue(
        tester,
        before: (db) =>
            db.collection('products').doc(_seededDoc).update({'image': photo}),
      );

      await _openEditor(tester, _seededName);
      await tester.tap(find.bySemanticsLabel('Remove Saved photo'));
      await tester.pumpAndSettle();
      expect(find.textContaining('uploaded photo'), findsNothing);
      await _choose(tester, 'assets/images/image4.png');
      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      expect((await _stored(db, 'PROD_001'))['image'], 'assets/images/image4.png');
    });
  });

  group('both apps paint a chosen picture', () {
    const chosen = 'assets/images/image1.png';

    testWidgets('the admin frame', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: LocalAssetImage(assetPath: chosen, size: 56)),
      );
      final image = tester.widget<Image>(find.byType(Image)).image;
      expect((image as AssetImage).assetName, chosen);

      // Blank is a picture that was taken off.
      await tester.pumpWidget(
        const MaterialApp(home: LocalAssetImage(assetPath: '', size: 56)),
      );
      expect(find.byType(Image), findsNothing);
      expect(find.byIcon(Icons.image_outlined), findsOneWidget);
    });

    testWidgets('the shop', (tester) async {
      Widget shop(String path) => MaterialApp(
        home: ShopImage(path: path, fallback: const Text('no picture')),
      );

      await tester.pumpWidget(shop(chosen));
      final image = tester.widget<Image>(find.byType(Image)).image;
      expect((image as AssetImage).assetName, chosen);

      await tester.pumpWidget(shop(''));
      expect(find.text('no picture'), findsOneWidget);
      expect(ShopImage.providerFor(''), isNull);
    });
  });

  group('both apps still paint a photo saved before', () {
    final photo = EmbeddedPhoto.encode(_png);
    const damaged = 'data:image/png;base64,@@not-a-picture@@';

    testWidgets('the admin frame', (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: LocalAssetImage(assetPath: photo, size: 56)),
      );
      expect(tester.widget<Image>(find.byType(Image)).image, isA<MemoryImage>());

      await tester.pumpWidget(
        const MaterialApp(home: LocalAssetImage(assetPath: damaged, size: 56)),
      );
      expect(find.byType(Image), findsNothing);
      expect(find.byIcon(Icons.image_outlined), findsOneWidget);
    });

    testWidgets('the shop', (tester) async {
      Widget shop(String path) => MaterialApp(
        home: ShopImage(path: path, fallback: const Text('no picture')),
      );

      await tester.pumpWidget(shop(photo));
      expect(tester.widget<Image>(find.byType(Image)).image, isA<MemoryImage>());
      expect(ShopImage.providerFor(photo), isA<MemoryImage>());

      await tester.pumpWidget(shop(damaged));
      expect(find.text('no picture'), findsOneWidget);
      expect(ShopImage.providerFor(damaged), isNull);
    });
  });

  group('EmbeddedPhoto', () {
    test('gives back what it was given, typed by its contents', () {
      final photo = EmbeddedPhoto.encode(_png);
      expect(photo, startsWith('data:image/png;base64,'));
      expect(EmbeddedPhoto.bytesOf(photo), _png);
      // A camera JPEG, by its opening bytes alone.
      final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0, 0x10]);
      expect(EmbeddedPhoto.encode(jpeg), startsWith('data:image/jpeg;base64,'));
      // The same bytes each time, so a rebuilt list does not decode again.
      expect(
        identical(EmbeddedPhoto.bytesOf(photo), EmbeddedPhoto.bytesOf(photo)),
        isTrue,
      );
    });

    test('leaves asset paths and links alone', () {
      expect(EmbeddedPhoto.bytesOf('assets/images/image1.png'), isNull);
      expect(EmbeddedPhoto.bytesOf('https://example.com/a.jpg'), isNull);
      expect(EmbeddedPhoto.isEmbedded(null), isFalse);
    });
  });
}
