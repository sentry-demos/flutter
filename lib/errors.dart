// Domain-specific exception types for Empower Plant.
//
// Typed exceptions give Sentry stable issue titles (the exception type is the
// title) and let each failure carry structured context that is attached to the
// event via [EmpowerException.sentryContext].

/// Base class for all Empower Plant domain errors.
abstract class EmpowerException implements Exception {
  final String message;

  const EmpowerException(this.message);

  /// Key/value context shown as its own card on the Sentry event.
  Map<String, Object?> get sentryContext;

  /// Short machine-friendly name used as the `error.domain` tag.
  String get domain;

  @override
  String toString() => '$runtimeType: $message';
}

/// The product catalog could not be loaded from the backend.
class ProductCatalogException extends EmpowerException {
  final String endpoint;
  final int? statusCode;
  final Object? cause;

  const ProductCatalogException(
    super.message, {
    required this.endpoint,
    this.statusCode,
    this.cause,
  });

  @override
  String get domain => 'catalog';

  @override
  Map<String, Object?> get sentryContext => {
        'endpoint': endpoint,
        'status_code': statusCode,
        'cause': cause?.toString(),
      };
}

/// A product returned by the backend was missing required fields.
class ProductDataException extends EmpowerException {
  final Map<String, dynamic> payload;
  final String field;

  const ProductDataException(super.message,
      {required this.payload, required this.field});

  @override
  String get domain => 'catalog';

  @override
  Map<String, Object?> get sentryContext => {
        'invalid_field': field,
        'product_id': payload['id'],
        'keys_present': payload.keys.toList(),
      };
}

/// The checkout backend rejected or failed to process an order.
class CheckoutException extends EmpowerException {
  final int statusCode;
  final int itemCount;
  final double orderTotal;
  final String endpoint;

  const CheckoutException(
    super.message, {
    required this.statusCode,
    required this.itemCount,
    required this.orderTotal,
    required this.endpoint,
  });

  @override
  String get domain => 'checkout';

  @override
  Map<String, Object?> get sentryContext => {
        'status_code': statusCode,
        'item_count': itemCount,
        'order_total': orderTotal,
        'endpoint': endpoint,
      };
}

/// A promo code was rejected (expired, unknown, or not applicable).
class PromoCodeException extends EmpowerException {
  final String code;
  final String reason;

  const PromoCodeException(super.message,
      {required this.code, required this.reason});

  @override
  String get domain => 'promotions';

  @override
  Map<String, Object?> get sentryContext => {'code': code, 'reason': reason};
}
