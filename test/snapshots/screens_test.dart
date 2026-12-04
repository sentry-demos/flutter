// Sentry Snapshots: renders key screens to PNGs for visual diffing in Sentry.
//
// Generate + upload with:   ./demo.sh snapshots
// (= flutter test --update-goldens --tags snapshot test/snapshots/
//    + sentry-cli snapshots upload test/snapshots/goldens ...)
//
// The images are build output, not committed (see .gitignore) — Sentry, not
// `flutter test`, does the diffing against the base build.
@Tags(['snapshot'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:empower_flutter/cart.dart';
import 'package:empower_flutter/checkout.dart';
import 'package:empower_flutter/models/cart_state_model.dart';
import 'package:empower_flutter/product_details.dart';

const _goldensDir = 'goldens';

ProductArguments _product(int id, String title, String img, int price) =>
    ProductArguments(id, title, 'A beautiful plant product.', img, price,
        descriptionfull: 'Plant Mood transforms plant care into an intuitive, '
            'visual experience with a soft-glow LED ring that reflects soil '
            'moisture, light exposure and temperature in real time.',
        callback: (_) {});

CartModel _seededCart() => CartModel()
  ..add(_product(3, 'Plant Mood', 'mood-planter.jpg', 155))
  ..add(_product(3, 'Plant Mood', 'mood-planter.jpg', 155))
  ..add(_product(4, 'Botana Voice', 'plant-spider.jpg', 175));

/// Pumps [screen] on a phone-sized surface, decodes its asset images, then
/// writes `<name>.png` plus a Sentry metadata sidecar `<name>.json`.
Future<void> _snapshot(
  WidgetTester tester,
  String name,
  Widget screen, {
  required String displayName,
  required String group,
}) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(screen);
  await tester.runAsync(() async {
    for (final element in find.byType(Image).evaluate()) {
      await precacheImage((element.widget as Image).image, element);
    }
  });
  await tester.pumpAndSettle();

  await expectLater(find.byType(MaterialApp), matchesGoldenFile('$_goldensDir/$name.png'));

  final testDir = (goldenFileComparator as LocalFileComparator).basedir.toFilePath();
  File('$testDir$_goldensDir/$name.json').writeAsStringSync(jsonEncode({
    'display_name': displayName,
    'group': group,
    'diff_threshold': 0.01,
    'canvas_theme': 'light',
    'tags': {'platform': 'flutter', 'device': 'phone'},
  }));
}

void main() {
  testWidgets('cart with items', (tester) async {
    await _snapshot(
      tester,
      'cart',
      ChangeNotifierProvider(
        create: (_) => _seededCart(),
        child: const MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Scaffold(body: CartView()),
        ),
      ),
      displayName: 'Cart (2 products)',
      group: 'Shopping',
    );
  });

  testWidgets('checkout summary', (tester) async {
    final cart = _seededCart();
    await _snapshot(
      tester,
      'checkout',
      MaterialApp(
        debugShowCheckedModeBanner: false,
        onGenerateRoute: (_) => MaterialPageRoute(
          settings: RouteSettings(
            name: CheckoutView.routeName,
            arguments: CheckoutArguments(
              subtotal: cart.computeSubtotal(),
              numItems: cart.computeNumItems(),
              cart: cart.items,
              quantity: cart.computeQuantity(),
            ),
          ),
          builder: (_) => const CheckoutView(),
        ),
      ),
      displayName: 'Checkout summary',
      group: 'Checkout',
    );
  });

  testWidgets('product details', (tester) async {
    await _snapshot(
      tester,
      'product_details',
      MaterialApp(
        debugShowCheckedModeBanner: false,
        onGenerateRoute: (_) => MaterialPageRoute(
          settings: RouteSettings(
            name: ProductDetails.routeName,
            arguments: _product(3, 'Plant Mood', 'mood-planter.jpg', 155),
          ),
          builder: (_) => const ProductDetails(),
        ),
      ),
      displayName: 'Product details — Plant Mood',
      group: 'Catalog',
    );
  });
}
