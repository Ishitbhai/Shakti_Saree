import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shakti_saree/admin/data/api_exception.dart';
import 'package:shakti_saree/admin/data/providers/backend_providers.dart';
import 'package:shakti_saree/admin/data/providers/session_providers.dart';
import 'package:shakti_saree/admin/data/repositories/admin_auth_repository.dart';
import 'package:shakti_saree/admin/screens/admin_shell.dart';
import 'package:shakti_saree/admin/screens/dashboard_screen.dart';
import 'package:shakti_saree/admin/widgets/navigation/admin_bottom_nav.dart';
import 'package:shakti_saree/user/data/customer_auth_repository.dart';
import 'package:shakti_saree/user/data/shop_providers.dart';
import 'package:shakti_saree/user/data/shop_repository.dart';
import 'package:shakti_saree/user/models/shop_models.dart';
import 'package:shakti_saree/user/screens/MainNavigationScreen.dart';
import 'package:shakti_saree/user/screens/cart_screen.dart';
import 'package:shakti_saree/user/screens/categories_screen.dart';
import 'package:shakti_saree/user/screens/home_screen.dart';
import 'package:shakti_saree/user/screens/login_screen.dart';
import 'package:shakti_saree/user/screens/product_detail_screen.dart';
import 'package:shakti_saree/user/screens/product_list_screen.dart';
import 'package:shakti_saree/user/screens/register_screen.dart';
import 'package:shakti_saree/user/screens/search_screen.dart';
import 'package:shakti_saree/user/screens/splash_screen.dart';
import 'package:shakti_saree/user/widgets/app_back_button.dart';
import 'package:shakti_saree/user/widgets/shop_image.dart';

import 'support/fake_firebase_auth.dart';
import 'support/firestore_seed.dart';

/// The real customer screens, wired the way `main.dart` wires them, against a
/// fake database holding what the live one does and a fake Authentication.
void main() {
  const password = 'Secret@1';
  const customer = 'uid_asha';

  late FakeFirebaseFirestore db;
  late FakeFirebaseAuth auth;

  setUp(() async {
    db = await seededFirestore();
    auth = FakeFirebaseAuth();

    // The seed's one category and product, and the rest of a small shop. An
    // int price and a missing image are both as the live documents have them.
    await db.collection('categories').doc('catCotton').set({
      'category_id': 'CAT_002',
      'category_name': 'Cotton Sarees',
      'created_at': Timestamp.fromDate(DateTime.utc(2026, 10, 27)),
      'is_hidden': false,
    });
    await db.collection('categories').doc('catHidden').set({
      'category_id': 'CAT_003',
      'category_name': 'Off Season',
      'created_at': Timestamp.fromDate(DateTime.utc(2026, 10, 28)),
      'is_hidden': true,
    });
    await db.collection('products').doc('prodCotton').set({
      'product_id': 'PROD_002',
      'product_name': 'Cotton Daily Saree',
      'description': 'Light handloom cotton',
      'price': 1699,
      'category_id': 'CAT_002',
      'stock_quantity': 1,
    });
    await db.collection('products').doc('prodSoldOut').set({
      'product_id': 'PROD_003',
      'product_name': 'Kanjivaram Pure Silk',
      'description': 'Temple border',
      'price': 3299.0,
      'category_id': 'CAT_001',
      'stock_quantity': 0,
    });
    await db.collection('products').doc('prodOffSeason').set({
      'product_id': 'PROD_004',
      'product_name': 'Velvet Winter Saree',
      'description': 'Not on offer',
      'price': 999.0,
      'category_id': 'CAT_003',
      'stock_quantity': 5,
    });
    await db.collection('users').doc(customer).set({
      'user_id': customer,
      'name': 'Asha Patel',
      'email': 'asha@example.com',
      'user_type': 'customer',
    });
  });

  /// Wide, because the test font's glyphs are far wider than the real fonts'.
  Future<_RouteCounter> pump(
    WidgetTester tester,
    Widget home, {
    FirebaseFirestore? firestore,
  }) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final routes = _RouteCounter();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          firestoreProvider.overrideWithValue(firestore ?? db),
          firebaseAuthProvider.overrideWithValue(auth),
        ],
        child: MaterialApp(home: home, navigatorObservers: [routes]),
      ),
    );
    await tester.pumpAndSettle();
    return routes;
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  Future<void> tapTab(WidgetTester tester, String label) async {
    await tester.tap(
      find.descendant(of: find.byType(TabBar), matching: find.text(label)),
    );
    await tester.pumpAndSettle();
  }

  Future<List<Map<String, dynamic>>> linesOf(String cartId) async {
    final lines = await db
        .collection('cart_items')
        .where('cart_id', isEqualTo: cartId)
        .get();
    return [for (final line in lines.docs) line.data()];
  }

  group('login', () {
    Future<void> fillIn(
      WidgetTester tester,
      String email,
      String secret,
    ) async {
      await tester.enterText(find.byType(TextField).at(0), email);
      await tester.enterText(find.byType(TextField).at(1), secret);
    }

    Finder loginButton() => find.widgetWithText(ElevatedButton, 'Login');

    testWidgets('checks the fields before troubling Firebase', (tester) async {
      await pump(tester, const LoginScreen());

      await tester.tap(loginButton());
      await tester.pumpAndSettle();

      expect(find.text('Please enter your email'), findsOneWidget);
      expect(find.text('Please enter your password'), findsOneWidget);
      expect(find.byType(LoginScreen), findsOneWidget);
    });

    testWidgets('a wrong password stays here and says so', (tester) async {
      auth.addAccount('asha@example.com', password, uid: customer);
      await pump(tester, const LoginScreen());

      await fillIn(tester, 'asha@example.com', 'Wrong@123');
      await tester.tap(loginButton());
      await tester.pumpAndSettle();

      expect(find.text('Incorrect email or password.'), findsOneWidget);
      expect(find.byType(MainNavigationScreen), findsNothing);
      expect(auth.currentUser, isNull);
    });

    testWidgets('shows it is working while the sign-in is out', (tester) async {
      auth.addAccount('asha@example.com', password, uid: customer);
      auth.signInGate = Completer<void>();
      await pump(tester, const LoginScreen());

      await fillIn(tester, 'asha@example.com', password);
      await tester.tap(loginButton());
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      final button = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
      expect(button.onPressed, isNull, reason: 'no second attempt meanwhile');

      auth.signInGate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(MainNavigationScreen), findsOneWidget);
    });

    testWidgets('the right password opens the shop, greeting them by name', (
      tester,
    ) async {
      auth.addAccount('asha@example.com', password, uid: customer);
      await pump(tester, const LoginScreen());

      await fillIn(tester, 'asha@example.com', password);
      await tester.tap(loginButton());
      await tester.pumpAndSettle();

      expect(find.byType(MainNavigationScreen), findsOneWidget);
      expect(auth.currentUser?.uid, customer);
      expect(find.text('Namaste, Asha Patel'), findsOneWidget);
    });

    testWidgets('opening it leaves a signed-in session alone', (tester) async {
      auth.signInAs(customer);

      await pump(tester, const LoginScreen());

      expect(auth.currentUser?.uid, customer);
      expect(auth.signOutCalls, 0);
    });
  });

  group('register', () {
    Future<void> fillIn(
      WidgetTester tester, {
      String email = 'new@example.com',
    }) async {
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Neha Shah');
      await tester.enterText(fields.at(1), email);
      await tester.enterText(fields.at(2), '9876543210');
      await tester.enterText(fields.at(3), password);
      await tester.enterText(fields.at(4), password);
    }

    Finder signUp() => find.widgetWithText(ElevatedButton, 'Sign Up');

    testWidgets('checks the fields first', (tester) async {
      await pump(tester, const RegisterScreen());

      await tester.tap(signUp());
      await tester.pumpAndSettle();

      expect(find.text('Please enter your full name'), findsOneWidget);
      expect(find.text('Please enter your email'), findsOneWidget);
      expect(find.text('Please enter your mobile number'), findsOneWidget);
      expect(find.text('Please enter your password'), findsOneWidget);
      expect(find.text('Please re-enter your password'), findsOneWidget);
      expect(auth.hasAccount(''), isFalse);
    });

    testWidgets('makes the account and its document, the shape the live ones '
        'have, then goes on to login', (tester) async {
      await pump(tester, const RegisterScreen());

      await fillIn(tester);
      await tester.tap(signUp());
      await tester.pumpAndSettle();

      expect(auth.hasAccount('new@example.com'), isTrue);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(
        auth.currentUser,
        isNull,
        reason: 'or the next launch would skip the login this leads to',
      );

      final doc = await db.collection('users').doc('uid_1').get();
      expect(doc.exists, isTrue, reason: 'the rules look for users/{uid}');
      expect(doc.data(), {
        'user_id': 'uid_1',
        'name': 'Neha Shah',
        'email': 'new@example.com',
        'phone': '9876543210',
        'address': '',
        'status': 'active',
        'user_type': 'customer',
        'registered_at': isA<Timestamp>(),
      });
    });

    testWidgets('a taken email is shown on the email field', (tester) async {
      auth.addAccount('asha@example.com', password, uid: customer);
      final before = (await db.collection('users').get()).docs.length;
      await pump(tester, const RegisterScreen());

      await fillIn(tester, email: 'asha@example.com');
      await tester.tap(signUp());
      await tester.pumpAndSettle();

      expect(
        find.text(
          'An account with this email already exists. Please login instead.',
        ),
        findsOneWidget,
      );
      expect(find.byType(RegisterScreen), findsOneWidget);
      expect((await db.collection('users').get()).docs.length, before);
    });

    test('a refused document takes the account back with it', () async {
      final repository = CustomerAuthRepository(auth, _RefusingFirestore());

      await expectLater(
        repository.register(
          name: 'Neha Shah',
          email: 'new@example.com',
          mobile: '9876543210',
          password: password,
        ),
        throwsA(isA<BadRequest>().having((e) => e.statusCode, 'status', 403)),
      );

      expect(
        auth.hasAccount('new@example.com'),
        isFalse,
        reason: 'or the retry would fail as "email already in use"',
      );
    });
  });

  group('home', () {
    setUp(() => auth.signInAs(customer));

    testWidgets('shows the database, none of the old sample data', (
      tester,
    ) async {
      await pump(tester, const HomeScreen());

      expect(find.text('Namaste, Asha Patel'), findsOneWidget);
      expect(find.text('Silk Sarees'), findsOneWidget);
      expect(find.text('Cotton Sarees'), findsOneWidget);
      expect(find.text('Banarasi Silk Saree'), findsOneWidget);
      expect(find.text('₹2,499'), findsOneWidget);
      expect(find.text('Cotton Daily Saree'), findsOneWidget);
      expect(find.text('₹1,699'), findsOneWidget, reason: 'an int price');

      expect(find.textContaining('Vivek'), findsNothing);
      expect(find.text('Off Season'), findsNothing, reason: 'it is hidden');
    });

    testWidgets('a change in the database reaches the open screen', (
      tester,
    ) async {
      await pump(tester, const HomeScreen());

      final products = await db
          .collection('products')
          .where('product_id', isEqualTo: 'PROD_001')
          .get();
      await products.docs.first.reference.update({'price': 2199.0});
      await tester.pumpAndSettle();

      expect(find.text('₹2,199'), findsOneWidget);
      expect(find.text('₹2,499'), findsNothing);
    });

    testWidgets('a product opens on its own details', (tester) async {
      await pump(tester, const HomeScreen());

      await tapText(tester, 'Cotton Daily Saree');

      expect(find.byType(ProductDetailScreen), findsOneWidget);
      expect(find.text('Light handloom cotton'), findsOneWidget);
    });

    testWidgets('Add to Cart makes the customer a cart and puts it in', (
      tester,
    ) async {
      await pump(tester, const HomeScreen());

      await tester.tap(find.byIcon(Icons.add_shopping_cart).first);
      await tester.pumpAndSettle();

      expect(find.text('Added to Cart'), findsOneWidget);

      final carts = await db
          .collection('carts')
          .where('user_id', isEqualTo: customer)
          .get();
      expect(carts.docs, hasLength(1));
      final cartId = carts.docs.single.data()['cart_id'] as String;
      expect(await linesOf(cartId), [
        {
          'cart_item_id': '${cartId}_PROD_001',
          'cart_id': cartId,
          'product_id': 'PROD_001',
          'quantity': 1,
        },
      ]);
    });
  });

  group('categories', () {
    testWidgets('lists what is on offer, counted from the products', (
      tester,
    ) async {
      await pump(tester, const CategoriesScreen());

      expect(find.text('Silk Sarees'), findsOneWidget);
      expect(find.text('2 items'), findsOneWidget);
      expect(find.text('Cotton Sarees'), findsOneWidget);
      expect(find.text('1 item'), findsOneWidget);
      expect(find.text('Off Season'), findsNothing);
    });

    testWidgets('choosing one lists only its products', (tester) async {
      await pump(tester, const CategoriesScreen());

      await tapText(tester, 'Cotton Sarees');

      expect(find.byType(ProductListScreen), findsOneWidget);
      expect(find.text('1 product'), findsOneWidget);
      expect(find.text('Cotton Daily Saree'), findsOneWidget);
      expect(find.text('Banarasi Silk Saree'), findsNothing);
    });
  });

  group('product list', () {
    testWidgets('holds the catalogue, without what is hidden', (tester) async {
      await pump(tester, const ProductListScreen());

      expect(find.text('All Products'), findsOneWidget);
      expect(find.text('3 products'), findsOneWidget);
      expect(find.text('Banarasi Silk Saree'), findsOneWidget);
      expect(find.text('₹3,299'), findsOneWidget);
      expect(find.text('Velvet Winter Saree'), findsNothing);
    });

    testWidgets('the chips filter what is really there', (tester) async {
      await pump(tester, const ProductListScreen());

      await tapText(tester, 'Under ₹2000');
      expect(find.text('Cotton Daily Saree'), findsOneWidget);
      expect(find.text('Banarasi Silk Saree'), findsNothing);
      expect(find.text('1 product'), findsOneWidget);

      await tapText(tester, 'Banarasi');
      expect(find.text('Banarasi Silk Saree'), findsOneWidget);
      expect(find.text('Cotton Daily Saree'), findsNothing);

      await tapText(tester, 'New');
      expect(find.text('3 products'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Kanjivaram Pure Silk')).dx,
        lessThan(tester.getTopLeft(find.text('Cotton Daily Saree')).dx),
        reason: 'the highest running id comes first',
      );

      await tapText(tester, 'All');
      expect(find.text('3 products'), findsOneWidget);
    });

    testWidgets('says so when a search finds nothing', (tester) async {
      await pump(tester, const ProductListScreen(searchQuery: 'denim'));

      expect(find.text('"denim"'), findsOneWidget);
      expect(find.text('0 products'), findsOneWidget);
      expect(find.text('No products found for "denim"'), findsOneWidget);
    });
  });

  group('product detail', () {
    setUp(() => auth.signInAs(customer));

    testWidgets('reads the document it was opened on', (tester) async {
      await pump(
        tester,
        const ProductDetailScreen(productDocId: 'g5ZYM2jLRvGGJJzRbL7w'),
      );

      expect(find.text('Banarasi Silk Saree'), findsOneWidget);
      expect(
        find.text('Maroon pure Banarasi silk saree with gold zari work'),
        findsOneWidget,
      );
      expect(find.text('₹2,499'), findsOneWidget);
      expect(find.text('In Stock'), findsOneWidget);
      expect(find.textContaining('29 Jul'), findsNothing);
    });

    testWidgets('Add to Cart adds, and tapped again takes it back out', (
      tester,
    ) async {
      await pump(tester, const ProductDetailScreen(productDocId: 'prodCotton'));

      await tapText(tester, 'Add to Cart');
      expect(find.text('Added'), findsOneWidget);
      expect(await linesOf('CART_$customer'), hasLength(1));

      // The confirmation sits over the buttons until it times out
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      await tapText(tester, 'Added');
      expect(find.text('Add to Cart'), findsOneWidget);
      expect(await linesOf('CART_$customer'), isEmpty);
    });

    testWidgets('an out of stock product cannot be bought', (tester) async {
      await pump(
        tester,
        const ProductDetailScreen(productDocId: 'prodSoldOut'),
      );

      expect(find.text('Out of Stock'), findsOneWidget);
      final add = find.widgetWithText(OutlinedButton, 'Add to Cart');
      final buy = find.widgetWithText(ElevatedButton, 'Buy Now');
      expect(tester.widget<OutlinedButton>(add).onPressed, isNull);
      expect(tester.widget<ElevatedButton>(buy).onPressed, isNull);
    });

    testWidgets('Buy Now puts it in the cart and opens the cart', (
      tester,
    ) async {
      await pump(tester, const ProductDetailScreen(productDocId: 'prodCotton'));

      await tapText(tester, 'Buy Now');

      expect(find.text('My Cart'), findsOneWidget);
      expect(find.text('Cotton Daily Saree'), findsOneWidget);
      expect(await linesOf('CART_$customer'), hasLength(1));
    });

    testWidgets('says so when the listing has gone', (tester) async {
      await pump(tester, const ProductDetailScreen(productDocId: 'nothing'));

      expect(find.text('This product is no longer available'), findsOneWidget);
    });
  });

  group('search', () {
    Future<void> typeQuery(WidgetTester tester, String text) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.pumpAndSettle();
    }

    testWidgets('opens on real suggestions, none of the sample figures', (
      tester,
    ) async {
      await pump(tester, const SearchScreen());

      expect(find.text('Suggested Products'), findsOneWidget);
      expect(find.text('Banarasi Silk Saree'), findsOneWidget);
      expect(find.text('Trending Searches'), findsOneWidget);
      expect(find.text('Silk Sarees'), findsOneWidget);
      expect(find.text('2 items'), findsOneWidget);

      expect(find.text('Recent Searches'), findsNothing);
      expect(find.textContaining('searches'), findsNothing);
      expect(find.text('Velvet Winter Saree'), findsNothing);
    });

    testWidgets('finds names as it is typed, in any case or word order', (
      tester,
    ) async {
      await pump(tester, const SearchScreen());

      await typeQuery(tester, 'SAREE banarasi');

      expect(find.text('Results'), findsOneWidget);
      expect(find.text('Banarasi Silk Saree'), findsOneWidget);
      expect(find.text('Cotton Daily Saree'), findsNothing);
      expect(find.text('Trending Searches'), findsNothing);
    });

    testWidgets('says so when nothing matches', (tester) async {
      await pump(tester, const SearchScreen());

      await typeQuery(tester, 'denim');

      expect(find.text('No products found for "denim"'), findsOneWidget);
    });

    testWidgets('leaves out what is hidden', (tester) async {
      await pump(tester, const SearchScreen());

      await typeQuery(tester, 'velvet');

      expect(find.text('No products found for "velvet"'), findsOneWidget);
    });

    testWidgets('submitting opens the full results and remembers the term', (
      tester,
    ) async {
      await pump(tester, const SearchScreen());

      await typeQuery(tester, 'silk');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      expect(find.byType(ProductListScreen), findsOneWidget);
      expect(find.text('"silk"'), findsOneWidget);
      expect(find.text('2 products'), findsOneWidget);

      await tester.tap(find.byType(AppBackButton));
      await tester.pumpAndSettle();
      await typeQuery(tester, '');

      expect(find.text('Recent Searches'), findsOneWidget);
      expect(find.text('silk'), findsOneWidget);

      await tapText(tester, 'Clear all');
      expect(find.text('Recent Searches'), findsNothing);
    });

    testWidgets('a trending row opens that category', (tester) async {
      await pump(tester, const SearchScreen());

      await tapText(tester, 'Cotton Sarees');

      expect(find.byType(ProductListScreen), findsOneWidget);
      expect(find.text('Cotton Daily Saree'), findsOneWidget);
    });
  });

  group('cart', () {
    /// A cart for the signed-in customer, in the shape the live one has.
    Future<void> giveCustomerCart(Map<String, int> quantities) async {
      await db.collection('carts').doc('liveCartDoc').set({
        'cart_id': 'CART_777',
        'user_id': customer,
        'created_at': Timestamp.now(),
      });
      for (final MapEntry(key: productId, value: quantity)
          in quantities.entries) {
        await db.collection('cart_items').add({
          'cart_item_id': 'ITEM_$productId',
          'cart_id': 'CART_777',
          'product_id': productId,
          'quantity': quantity,
        });
      }
    }

    setUp(() => auth.signInAs(customer));

    testWidgets('an existing cart loads, priced from the products', (
      tester,
    ) async {
      await giveCustomerCart({'PROD_001': 2});
      await pump(tester, const CartScreen());

      expect(find.text('Banarasi Silk Saree'), findsOneWidget);
      expect(find.text('Silk Sarees'), findsOneWidget, reason: 'its category');
      expect(find.text('2 items'), findsOneWidget);
      expect(find.text('Subtotal (2 Items)'), findsOneWidget);
      expect(find.text('₹4,998'), findsNWidgets(3));
    });

    testWidgets('shows nobody else\'s, which the seed has one of', (
      tester,
    ) async {
      await pump(tester, const CartScreen());

      expect(find.text('Your cart is empty'), findsOneWidget);
      expect(find.text('Banarasi Silk Saree'), findsNothing);
    });

    testWidgets('the buttons change the quantity and the totals follow', (
      tester,
    ) async {
      await giveCustomerCart({'PROD_001': 1});
      await pump(tester, const CartScreen());

      await tapText(tester, '+');
      expect((await linesOf('CART_777')).single['quantity'], 2);
      expect(find.text('₹4,998'), findsNWidgets(3));

      await tapText(tester, '-');
      expect((await linesOf('CART_777')).single['quantity'], 1);
      expect(find.text('Subtotal (1 Items)'), findsOneWidget);

      await tapText(tester, '-');
      expect(
        (await linesOf('CART_777')).single['quantity'],
        1,
        reason: 'one is as low as the button goes',
      );
    });

    testWidgets('will not go past the stock, and says why', (tester) async {
      await giveCustomerCart({'PROD_002': 1});
      await pump(tester, const CartScreen());

      await tapText(tester, '+');

      expect(
        find.text('Only 1 of Cotton Daily Saree left in stock.'),
        findsOne,
      );
      expect((await linesOf('CART_777')).single['quantity'], 1);
    });

    testWidgets('a line over the stock can still come down', (tester) async {
      await giveCustomerCart({'PROD_002': 3});
      await pump(tester, const CartScreen());

      await tapText(tester, '-');

      expect((await linesOf('CART_777')).single['quantity'], 2);
    });

    testWidgets('removing takes out that line and touches nothing else', (
      tester,
    ) async {
      await giveCustomerCart({'PROD_001': 1, 'PROD_002': 1});
      await pump(tester, const CartScreen());

      await tester.tap(find.byIcon(Icons.delete_outline).at(1));
      await tester.pumpAndSettle();

      expect(await linesOf('CART_777'), hasLength(1));
      expect(
        await linesOf('CART_001'),
        hasLength(1),
        reason: 'someone else\'s',
      );
      expect((await db.collection('carts').get()).docs, hasLength(2));
      expect(
        find.text('Banarasi Silk Saree removed from cart'),
        findsOneWidget,
      );
    });

    testWidgets('clearing empties this cart only', (tester) async {
      await giveCustomerCart({'PROD_001': 1, 'PROD_002': 1});
      await pump(tester, const CartScreen());

      await tester.tap(find.byIcon(Icons.delete_outline).first);
      await tester.pumpAndSettle();

      expect(await linesOf('CART_777'), isEmpty);
      expect(
        await linesOf('CART_001'),
        hasLength(1),
        reason: 'someone else\'s',
      );
      expect(find.text('Your cart is empty'), findsOneWidget);
    });

    testWidgets(
      'a deleted listing stays visible but uncharged, and removable',
      (tester) async {
        await giveCustomerCart({'PROD_001': 1, 'GONE_999': 4});
        await pump(tester, const CartScreen());

        expect(find.text('No longer available'), findsOneWidget);
        expect(find.text('Subtotal (1 Items)'), findsOneWidget);
        expect(find.text('₹2,499'), findsNWidgets(4));

        await tester.tap(find.byIcon(Icons.delete_outline).at(2));
        await tester.pumpAndSettle();
        expect(await linesOf('CART_777'), hasLength(1));
      },
    );

    testWidgets('an item hidden from browsing still shows in the cart', (
      tester,
    ) async {
      await giveCustomerCart({'PROD_004': 1});
      await pump(tester, const CartScreen());

      expect(find.text('Velvet Winter Saree'), findsOneWidget);
      expect(find.text('₹999'), findsNWidgets(4));
    });
  });

  group('the cart repository', () {
    const product = ShopProduct(
      docId: 'prodCotton',
      productId: 'PROD_002',
      name: 'Cotton Daily Saree',
      description: '',
      pricePaise: 169900,
      stock: 2,
      categoryId: 'CAT_002',
    );

    test('needs someone signed in', () {
      expect(
        ShopRepository(db, auth).addToCart(product),
        throwsA(isA<BadRequest>().having((e) => e.statusCode, 'status', 401)),
      );
    });

    test('adding twice is one line of two, then the stock says stop', () async {
      auth.signInAs(customer);
      final repository = ShopRepository(db, auth);

      await repository.addToCart(product);
      await repository.addToCart(product);

      final lines = await linesOf('CART_$customer');
      expect(lines, hasLength(1));
      expect(lines.single['quantity'], 2);

      await expectLater(
        repository.addToCart(product),
        throwsA(isA<BadRequest>().having((e) => e.statusCode, 'status', 409)),
      );
      expect((await linesOf('CART_$customer')).single['quantity'], 2);
    });

    test('joins an existing line even under an old document id', () async {
      auth.signInAs('UID_123');
      const seeded = ShopProduct(
        docId: 'g5ZYM2jLRvGGJJzRbL7w',
        productId: 'PROD_001',
        name: 'Banarasi Silk Saree',
        description: '',
        pricePaise: 249900,
        stock: 15,
        categoryId: 'CAT_001',
      );

      await ShopRepository(db, auth).addToCart(seeded);

      final lines = await linesOf('CART_001');
      expect(lines, hasLength(1));
      expect(lines.single['cart_item_id'], 'ITEM_001');
      expect(lines.single['quantity'], 3);
      expect((await db.collection('carts').get()).docs, hasLength(1));
    });

    test('a SKU with a slash in it does not break the line', () async {
      auth.signInAs(customer);
      const slashed = ShopProduct(
        docId: 'x',
        productId: 'SS/12',
        name: 'Slashed',
        description: '',
        pricePaise: 100,
        stock: 5,
        categoryId: '',
      );

      await ShopRepository(db, auth).addToCart(slashed);

      final lines = await linesOf('CART_$customer');
      expect(lines.single['product_id'], 'SS/12');
    });
  });

  group('navigation', () {
    setUp(() => auth.signInAs(customer));

    testWidgets('the bottom bar reaches all five tabs', (tester) async {
      await pump(tester, const MainNavigationScreen());
      expect(find.byType(HomeScreen), findsOneWidget);

      await tapTab(tester, 'Category');
      expect(find.text('Fabric & occasion wise'), findsOneWidget);

      await tapTab(tester, 'Cart');
      expect(find.text('My Cart'), findsOneWidget);

      await tapTab(tester, 'Orders');
      expect(find.text('My Cart'), findsNothing);

      await tapTab(tester, 'Profile');
      expect(find.text('Logout'), findsOneWidget);

      await tapTab(tester, 'Home');
      expect(find.text('Trending Now'), findsOneWidget);
    });

    testWidgets('opens on the tab it is asked for', (tester) async {
      await pump(tester, const MainNavigationScreen(initialIndex: 2));

      expect(find.text('My Cart'), findsOneWidget);
    });

    testWidgets('a session that ends lands on login', (tester) async {
      await pump(tester, const MainNavigationScreen());

      await auth.signOut();
      await tester.pumpAndSettle();

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(MainNavigationScreen), findsNothing);
    });

    testWidgets('so does one that ends with a product open on top', (
      tester,
    ) async {
      await pump(tester, const MainNavigationScreen());
      await tapText(tester, 'Cotton Daily Saree');
      expect(find.byType(ProductDetailScreen), findsOneWidget);

      await auth.signOut();
      await tester.pumpAndSettle();

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(ProductDetailScreen), findsNothing);
    });

    testWidgets('Logout ends the session, on exactly one login screen', (
      tester,
    ) async {
      final routes = await pump(
        tester,
        const MainNavigationScreen(initialIndex: 4),
      );
      final before = routes.pushes;

      await tapText(tester, 'Logout');

      expect(auth.currentUser, isNull);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(routes.pushes, before + 1, reason: 'not pushed a second time');
    });

    testWidgets('logging out, registering and logging in stays signed in', (
      tester,
    ) async {
      // Every step between the two shop visits changes the sign-in state, with
      // nothing listening: registering signs in, reaching login signs out.
      await pump(tester, const MainNavigationScreen(initialIndex: 4));
      await tapText(tester, 'Logout');

      await tester.tap(
        find.text('New user? Create an account', findRichText: true),
      );
      await tester.pumpAndSettle();
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Neha Shah');
      await tester.enterText(fields.at(1), 'neha@example.com');
      await tester.enterText(fields.at(2), '9876543210');
      await tester.enterText(fields.at(3), password);
      await tester.enterText(fields.at(4), password);
      await tester.tap(find.widgetWithText(ElevatedButton, 'Sign Up'));
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);

      await tester.enterText(find.byType(TextField).at(0), 'neha@example.com');
      await tester.enterText(find.byType(TextField).at(1), password);
      await tester.tap(find.widgetWithText(ElevatedButton, 'Login'));
      await tester.pumpAndSettle();

      expect(find.byType(MainNavigationScreen), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);
      expect(auth.currentUser?.email, 'neha@example.com');
      expect(find.text('Namaste, Neha Shah'), findsOneWidget);
    });

    testWidgets('the next customer does not see the last one\'s searches', (
      tester,
    ) async {
      auth.addAccount('ravi@example.com', password, uid: 'uid_ravi');
      await pump(tester, const MainNavigationScreen());

      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'silk');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(AppBackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(AppBackButton));
      await tester.pumpAndSettle();

      await tapTab(tester, 'Profile');
      await tapText(tester, 'Logout');
      await tester.enterText(find.byType(TextField).at(0), 'ravi@example.com');
      await tester.enterText(find.byType(TextField).at(1), password);
      await tester.tap(find.widgetWithText(ElevatedButton, 'Login'));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();

      expect(find.byType(SearchScreen), findsOneWidget);
      expect(find.text('Recent Searches'), findsNothing);
    });

    testWidgets('the next customer sees their own cart, not the last one\'s', (
      tester,
    ) async {
      auth.addAccount('asha@example.com', password, uid: customer);
      auth.addAccount('ravi@example.com', password, uid: 'uid_ravi');
      await pump(tester, const MainNavigationScreen());

      await tester.tap(find.byIcon(Icons.add_shopping_cart).first);
      await tester.pumpAndSettle();
      await tapTab(tester, 'Cart');
      expect(find.text('Banarasi Silk Saree'), findsOneWidget);

      await tapTab(tester, 'Profile');
      await tapText(tester, 'Logout');

      await tester.enterText(find.byType(TextField).at(0), 'ravi@example.com');
      await tester.enterText(find.byType(TextField).at(1), password);
      await tester.tap(find.widgetWithText(ElevatedButton, 'Login'));
      await tester.pumpAndSettle();
      await tapTab(tester, 'Cart');

      expect(auth.currentUser?.uid, 'uid_ravi');
      expect(find.text('Your cart is empty'), findsOneWidget);
      expect(find.text('Banarasi Silk Saree'), findsNothing);
    });
  });

  group('staying signed in', () {
    const admin = 'uid_admin';

    setUp(() async {
      await db.collection('users').doc(admin).set({
        'name': 'The Admin',
        'email': 'admin@example.com',
        'user_type': 'admin',
      });
      auth.addAccount('asha@example.com', password, uid: customer);
      auth.addAccount('admin@example.com', password, uid: admin);
    });

    /// What reopening the app amounts to: everything held in memory starts
    /// over, and only Firebase's saved session and the database carry across.
    Future<void> reopenApp(
      WidgetTester tester, {
      FirebaseFirestore? firestore,
    }) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await pump(tester, const SplashScreen(), firestore: firestore);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    }

    Future<void> logIn(
      WidgetTester tester,
      String email, {
      bool onAdminTab = false,
    }) async {
      if (onAdminTab) await tapText(tester, 'Admin Login');
      await tester.enterText(find.byType(TextField).at(0), email);
      await tester.enterText(find.byType(TextField).at(1), password);
      await tester.tap(find.widgetWithText(ElevatedButton, 'Login'));
      await tester.pumpAndSettle();
    }

    AdminSession? sessionOf(WidgetTester tester) => ProviderScope.containerOf(
      tester.element(find.byType(AdminShell)),
      listen: false,
    ).read(adminSessionProvider);

    testWidgets('user login, close, reopen: back on the user dashboard', (
      tester,
    ) async {
      await reopenApp(tester);
      expect(find.byType(LoginScreen), findsOneWidget);

      await logIn(tester, 'asha@example.com');
      expect(find.byType(MainNavigationScreen), findsOneWidget);

      await reopenApp(tester);

      expect(find.byType(MainNavigationScreen), findsOneWidget);
      expect(find.text('Namaste, Asha Patel'), findsOneWidget);
      expect(find.byType(AdminShell), findsNothing);
      expect(find.byType(LoginScreen), findsNothing);
      expect(auth.currentUser?.uid, customer);
      expect(auth.signOutCalls, 0);
    });

    testWidgets('admin login, close, reopen: back on the admin dashboard', (
      tester,
    ) async {
      await reopenApp(tester);
      await logIn(tester, 'admin@example.com', onAdminTab: true);
      expect(find.byType(AdminShell), findsOneWidget);

      await reopenApp(tester);

      expect(find.byType(AdminShell), findsOneWidget);
      expect(find.byType(DashboardScreen), findsOneWidget);
      expect(find.byType(MainNavigationScreen), findsNothing);
      expect(find.byType(LoginScreen), findsNothing);
      expect(auth.currentUser?.uid, admin);
      expect(auth.signOutCalls, 0);

      // The session the panel runs on came back too, not just the screen.
      expect(sessionOf(tester)?.uid, admin);
      expect(sessionOf(tester)?.profile.name, 'The Admin');
    });

    testWidgets('user logout: login screen, and still there on reopening', (
      tester,
    ) async {
      auth.signInAs(customer, email: 'asha@example.com');
      await reopenApp(tester);

      await tapTab(tester, 'Profile');
      await tapText(tester, 'Logout');

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(auth.currentUser, isNull);

      await reopenApp(tester);

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(MainNavigationScreen), findsNothing);
    });

    testWidgets('admin logout: login screen, and still there on reopening', (
      tester,
    ) async {
      auth.signInAs(admin, email: 'admin@example.com');
      await reopenApp(tester);

      await tester.tap(
        find.descendant(
          of: find.byType(AdminBottomNav),
          matching: find.byIcon(Icons.more_horiz),
        ),
      );
      await tester.pumpAndSettle();
      await tapText(tester, 'Logout');

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(auth.currentUser, isNull);

      await reopenApp(tester);

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(AdminShell), findsNothing);
    });

    testWidgets('nobody signed in: login screen, after the splash', (
      tester,
    ) async {
      await pump(tester, const SplashScreen());

      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(SplashScreen), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
    });

    testWidgets('a user on the Admin Login tab is refused, never the panel', (
      tester,
    ) async {
      await reopenApp(tester);

      await logIn(tester, 'asha@example.com', onAdminTab: true);

      expect(find.text('This account does not have admin access.'), findsOne);
      expect(find.byType(AdminShell), findsNothing);
      expect(find.byType(MainNavigationScreen), findsNothing);
      expect(auth.currentUser, isNull, reason: 'not left half in');
    });

    testWidgets('an admin on the User Login tab is refused, never the shop', (
      tester,
    ) async {
      await reopenApp(tester);

      await logIn(tester, 'admin@example.com');

      expect(
        find.text('This is an admin account. Please use Admin Login.'),
        findsOneWidget,
      );
      expect(find.byType(MainNavigationScreen), findsNothing);
      expect(find.byType(AdminShell), findsNothing);
      expect(auth.currentUser, isNull, reason: 'not left half in');
    });

    testWidgets('the database decides the role on every launch: promoted', (
      tester,
    ) async {
      auth.signInAs(customer);
      await db.collection('users').doc(customer).update({'user_type': 'admin'});

      await reopenApp(tester);

      expect(find.byType(AdminShell), findsOneWidget);
      expect(find.byType(MainNavigationScreen), findsNothing);
    });

    testWidgets('the database decides the role on every launch: demoted', (
      tester,
    ) async {
      auth.signInAs(admin);
      await db.collection('users').doc(admin).update({'user_type': 'customer'});

      await reopenApp(tester);

      expect(find.byType(MainNavigationScreen), findsOneWidget);
      expect(find.byType(AdminShell), findsNothing);
    });

    testWidgets('an account with no users document gets the shop, not the '
        'panel', (tester) async {
      auth.signInAs('uid_no_profile');

      await reopenApp(tester);

      expect(find.byType(MainNavigationScreen), findsOneWidget);
      expect(find.byType(AdminShell), findsNothing);
    });

    testWidgets('a role that cannot be checked opens neither dashboard and '
        'keeps the session for next time', (tester) async {
      auth.signInAs(admin, email: 'admin@example.com');

      await reopenApp(
        tester,
        firestore: _RefusingFirestore(code: 'unavailable'),
      );

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(AdminShell), findsNothing);
      expect(find.byType(MainNavigationScreen), findsNothing);
      expect(find.textContaining('could not verify'), findsOneWidget);
      expect(auth.currentUser?.uid, admin);
      expect(auth.signOutCalls, 0);

      await tester.pump(const Duration(seconds: 5));
      await reopenApp(tester);

      expect(find.byType(AdminShell), findsOneWidget);
    });

    testWidgets('Firebase never answering does not strand the splash', (
      tester,
    ) async {
      auth.signInAs(customer);
      auth.stuck = true;

      await reopenApp(tester);
      expect(find.byType(SplashScreen), findsOneWidget);

      await tester.pump(const Duration(seconds: 13));
      await tester.pumpAndSettle();

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(auth.signOutCalls, 0);
    });

    test(
      'a login whose role cannot be read is refused and signed out',
      () async {
        auth.addAccount('neha@example.com', password, uid: 'uid_neha');
        final repository = CustomerAuthRepository(
          auth,
          _RefusingFirestore(code: 'unavailable'),
        );

        await expectLater(
          repository.signIn(email: 'neha@example.com', password: password),
          throwsA(isA<NetworkUnavailable>()),
        );
        expect(auth.currentUser, isNull);
      },
    );
  });

  group('failures', () {
    testWidgets('a failed read says why and offers to retry', (tester) async {
      tester.view.physicalSize = const Size(900, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [
            firestoreProvider.overrideWithValue(db),
            allCategoriesProvider.overrideWith(
              (ref) => Stream.error(const NetworkUnavailable()),
            ),
          ],
          child: const MaterialApp(home: CategoriesScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('No internet connection. Check your network and retry.'),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsOneWidget);
    });
  });

  group('pictures', () {
    Widget frame(String? path) => MaterialApp(
      home: SizedBox.square(
        dimension: 80,
        child: ShopImage(path: path, fallback: const Text('no picture')),
      ),
    );

    testWidgets('nothing named falls back', (tester) async {
      await tester.pumpWidget(frame(null));

      expect(find.text('no picture'), findsOneWidget);
    });

    testWidgets('an asset path loads from the bundle', (tester) async {
      await tester.pumpWidget(frame('assets/images/image1.png'));

      final image = tester.widget<Image>(find.byType(Image));
      expect(image.image, isA<AssetImage>());
    });

    testWidgets('a URL loads over the network', (tester) async {
      await tester.pumpWidget(frame('https://example.com/saree.jpg'));

      final image = tester.widget<Image>(find.byType(Image));
      expect(image.image, isA<NetworkImage>());
    });

    test('a decoration makes the same choice', () {
      expect(ShopImage.providerFor(null), isNull);
      expect(
        ShopImage.providerFor('assets/images/image1.png'),
        isA<AssetImage>(),
      );
      expect(
        ShopImage.providerFor('http://example.com/a.jpg'),
        isA<NetworkImage>(),
      );
    });
  });

  group('matching a name', () {
    const product = ShopProduct(
      docId: 'x',
      productId: 'x',
      name: 'Banarasi Silk Saree',
      description: '',
      pricePaise: 0,
      stock: 0,
      categoryId: '',
    );

    test('takes every word, in any order or case', () {
      expect(product.matches('banarasi'), isTrue);
      expect(product.matches('SILK banarasi'), isTrue);
      expect(product.matches('  saree  '), isTrue);
      expect(product.matches('banarasi cotton'), isFalse);
    });
  });
}

/// Counts what is pushed, to catch a screen being opened twice over.
class _RouteCounter extends NavigatorObserver {
  int pushes = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => pushes++;
}

/// A database that turns every request down, as the rules would.
class _RefusingFirestore extends Fake implements FirebaseFirestore {
  _RefusingFirestore({this.code = 'permission-denied'});

  final String code;

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) {
    throw FirebaseException(plugin: 'cloud_firestore', code: code);
  }
}
