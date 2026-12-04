import 'package:flutter_test/flutter_test.dart';

import 'package:empower_flutter/errors.dart';
import 'package:empower_flutter/models/cart_state_model.dart';
import 'package:empower_flutter/product_details.dart';
import 'package:empower_flutter/sentry_setup.dart';

ProductArguments _product(int id, int price) =>
    ProductArguments(id, 'Plant $id', 'desc', 'plant.png', price, callback: (_) {});

void main() {
  test('CartModel tracks quantities and subtotal', () {
    final cart = CartModel()
      ..add(_product(1, 10))
      ..add(_product(1, 10))
      ..add(_product(2, 25));

    expect(cart.computeNumItems(), 3);
    expect(cart.computeNumUniqueItems(), 2);
    expect(cart.computeSubtotal(), 45);

    cart.deleteItemById('1');
    expect(cart.computeNumItems(), 1);
  });

  test('sentryDist extracts the build number from the release', () {
    expect(sentryDist('com.example.empower_flutter@10.7.0+3'), '3');
    expect(sentryDist('com.example.empower_flutter@10.7.0'), '1');
    expect(sentryDist(null), '1');
  });

  test('EmpowerException exposes domain and context', () {
    const error = CheckoutException('failed',
        statusCode: 500, itemCount: 2, orderTotal: 42.5, endpoint: '/checkout');
    expect(error.domain, 'checkout');
    expect(error.sentryContext['status_code'], 500);
    expect(error.toString(), contains('CheckoutException'));
  });
}
