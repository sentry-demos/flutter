import 'dart:collection';
import 'package:flutter/foundation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import '../product_details.dart';

class CartModel extends ChangeNotifier {
  /// Internal, private state of the cart.
  final Map<String, ItemData> _items = {};

  /// An unmodifiable view of the items in the cart.
  UnmodifiableListView get items {
    List<ItemData> intermediate = [];
    _items.forEach((k, v) => intermediate.add(v));
    return UnmodifiableListView(intermediate);
  }

  int computeNumUniqueItems() {
    List<ItemData> intermediate = [];
    _items.forEach((k, v) => intermediate.add(v));
    return intermediate.length;
  }

  void changeItemQuantityById(String itemId, int newQuantity) {
    final item = _items[itemId];
    if (item == null) return;
    final previous = item.quantity;
    item.quantity = newQuantity;
    Sentry.logger.info('Cart quantity changed', attributes: {
      'product.id': SentryAttribute.string(itemId),
      'quantity.previous': SentryAttribute.int(previous),
      'quantity.new': SentryAttribute.int(newQuantity),
    });
    _recordCartState();
    notifyListeners();
  }

  void deleteItemById(String itemId) {
    final removed = _items.remove(itemId);
    if (removed != null) {
      Sentry.metrics.count('cart.item_removed', removed.quantity, attributes: {
        'product.id': SentryAttribute.int(removed.id),
        'product.name': SentryAttribute.string(removed.title),
      });
      Sentry.logger.info('Removed product from cart', attributes: {
        'product.id': SentryAttribute.int(removed.id),
        'product.name': SentryAttribute.string(removed.title),
        'quantity': SentryAttribute.int(removed.quantity),
      });
    }
    _recordCartState();
    notifyListeners();
  }

  /// Emits the current cart size/value as gauges and syncs them onto the
  /// scope so every later error/span/log knows what was in the cart.
  void _recordCartState() {
    final numItems = computeNumItems();
    final subtotal = computeSubtotal();
    Sentry.metrics.gauge('cart.size', numItems);
    Sentry.metrics.gauge('cart.value', subtotal, unit: 'usd');
    Sentry.configureScope((scope) {
      scope.setContexts('cart', {
        'num_items': numItems,
        'unique_items': _items.length,
        'subtotal': subtotal,
        'product_ids': _items.keys.toList(),
      });
      scope.setAttributes({
        'cart.size': SentryAttribute.int(numItems),
        'cart.value': SentryAttribute.double(subtotal),
      });
    });
  }

  double computeSubtotal() {
    double total = 0;
    _items.forEach((key, value) {
      total = total + value.quantity * value.price;
    });
    return total;
  }

  Map<String, int> computeQuantity() {
    Map<String, int> mapData = {};
    _items.forEach((key, value) {
      mapData.addAll({key: value.quantity});
    });
    return mapData;
  }

  int computeNumItems() {
    int intermediate = 0;
    _items.forEach((k, v) => intermediate += v.quantity);
    return intermediate;
  }

  void add(ProductArguments item) {
    String productId = item.id.toString();
    bool alreadyInCart = _items.containsKey(productId);
    if (alreadyInCart) {
      _items[productId]?.quantity++;
    } else {
      ItemData newCartAddition = ItemData.fromProductArguments(item);
      _items[productId] = newCartAddition;
    }
    if (kDebugMode) {
      print(_items);
    }
    Sentry.metrics.count('cart.item_added', 1, attributes: {
      'product.id': SentryAttribute.int(item.id),
      'product.name': SentryAttribute.string(item.title),
      'repeat_add': SentryAttribute.bool(alreadyInCart),
    });
    Sentry.addBreadcrumb(Breadcrumb(
      category: 'cart.action',
      message: 'Added ${item.title} to cart',
      data: {'product_id': item.id, 'price': item.price},
    ));
    Sentry.logger.fmt.info('Added %s to cart', [item.title], attributes: {
      'product.id': SentryAttribute.int(item.id),
      'product.price': SentryAttribute.int(item.price),
    });
    _recordCartState();
    // This call tells the widgets that are listening to this model to rebuild.
    notifyListeners();
  }

  /// Removes all items from the cart.
  void removeAll() {
    _items.clear();
    _recordCartState();
    // This call tells the widgets that are listening to this model to rebuild.
    notifyListeners();
  }
}

class ItemData {
  int quantity = 1;
  final int id;
  final String title;
  final String description;
  final String imgcropped;
  final int price;

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'imgcropped': imgcropped,
      'price': price,
    };
  }

  ItemData({
    required this.id,
    required this.title,
    required this.description,
    required this.imgcropped,
    required this.price,
  });

  factory ItemData.fromProductArguments(ProductArguments productArgs) {
    return ItemData(
      id: productArgs.id,
      title: productArgs.title,
      description: productArgs.description,
      imgcropped: productArgs.imgcropped,
      price: productArgs.price,
    );
  }
}
