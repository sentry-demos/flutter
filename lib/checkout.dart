import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
// ignore: depend_on_referenced_packages
import 'package:sentry/sentry.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:logging/logging.dart';
import 'backend_config.dart';
import 'errors.dart';
import 'sentry_setup.dart';
import 'se_config.dart';

class CheckoutView extends StatefulWidget {
  static const String routeName = "/checkout";

  const CheckoutView({super.key});

  @override
  // ignore: library_private_types_in_public_api
  _CheckoutViewState createState() => _CheckoutViewState();
}

class _CheckoutViewState extends State<CheckoutView> {
  final _promoCodeController = TextEditingController(text: 'SAVE20');
  final _log = Logger('CheckoutLogger');
  String? _promoErrorMessage;

  @override
  void dispose() {
    _promoCodeController.dispose();
    super.dispose();
  }

  Future<void> applyPromoCode(String code) async {
    // Clear any previous error
    setState(() {
      _promoErrorMessage = null;
    });

    if (code.isEmpty) return;

    await Sentry.startSpan('promo.apply', (span) async {
      span.setAttribute('sentry.op', SentryAttribute.string('promo.validate'));
      span.setAttribute('promo.code', SentryAttribute.string(code));
      await _applyPromoCode(code);
      // The promo service always rejects codes in this demo.
      span.status = SentrySpanStatusV2.error;
      span.setAttribute('promo.result', SentryAttribute.string('expired'));
    });
  }

  Future<void> _applyPromoCode(String code) async {
    // Track promo code application attempt with metrics
    Sentry.metrics.count(
      'promo_code_attempts',
      1,
      attributes: {
        'code': SentryAttribute.string(code),
        'code_length': SentryAttribute.int(code.length),
      },
    );

    // Log info message with new Sentry.logger API
    Sentry.logger.fmt.info('Applying promo code: %s', [code], attributes: {
      'promo_code': SentryAttribute.string(code),
      'action': SentryAttribute.string('promo_apply'),
    });

    // Also use legacy logger for backwards compatibility
    _log.info("applying promo code '$code'...");

    // Simulate API delay
    await Future.delayed(const Duration(milliseconds: 500));

    // Always fail with error - simulate expired promo code
    final errorBody = jsonEncode({
      "error": {
        "code": "expired",
        "message": "Provided coupon code has expired."
      }
    });

    // Track failure with metrics
    Sentry.metrics.count(
      'promo_code_failures',
      1,
      attributes: {
        'error_code': SentryAttribute.string('expired'),
        'code': SentryAttribute.string(code),
      },
    );

    // Log error with new Sentry.logger API including structured attributes
    Sentry.logger.fmt.error(
      'Failed to apply promo code %s: HTTP 410 | Error: %s',
      [code, 'expired'],
      attributes: {
        'promo_code': SentryAttribute.string(code),
        'http_status': SentryAttribute.int(410),
        'error_code': SentryAttribute.string('expired'),
        'error_message': SentryAttribute.string('Provided coupon code has expired.'),
        'response_body': SentryAttribute.string(errorBody),
      },
    );

    // Also use legacy logger for backwards compatibility (info level since this is expected behavior)
    _log.info("failed to apply promo code: HTTP 410 | body: $errorBody");

    // Report the rejection as a warning-level issue with a typed exception.
    try {
      throw PromoCodeException('Provided coupon code has expired.',
          code: code, reason: 'expired');
    } on PromoCodeException catch (error, stackTrace) {
      await captureEmpowerException(error, stackTrace, level: SentryLevel.warning);
    }

    // Update UI with error message
    setState(() {
      _promoErrorMessage = "Unknown error applying promo code";
    });
  }

  @override
  Widget build(BuildContext context) {
    var key = GlobalKey<ScaffoldState>();
    final CheckoutArguments? args =
        ModalRoute.of(context)?.settings.arguments as CheckoutArguments?;
    const double salesTax = .0725;
    final List<dynamic>? orderPayload = args?.cart
        .map((item) => item.toJson())
        .toList();
    Map<String, int>? quantity = args?.quantity;
    double? subTotal = args?.subtotal;

    var client = SentryHttpClient();

    void showCheckoutError(SentryId eventId) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.red[400],
          duration: Duration(seconds: 2),
          content: Container(
            height: 30.0,
            alignment: Alignment(0.0, 0.0),
            child: Text("We're having some trouble :(",
                style: TextStyle(fontSize: 18, color: Colors.white)),
          ),
        ),
      );
      showUserFeedbackDialog(context, eventId);
    }

    Future<void> completeCheckout() => Sentry.startSpan('checkout.submit', (span) async {
      final numItems = args?.numItems ?? 0;
      final total = (subTotal ?? 0) * (1 + salesTax);
      span.setAttribute('sentry.op', SentryAttribute.string('checkout'));
      span.setAttribute('cart.num_items', SentryAttribute.int(numItems));
      span.setAttribute('cart.subtotal', SentryAttribute.double(subTotal ?? 0));
      span.setAttribute('order.total', SentryAttribute.double(total));
      span.setAttribute('flag.checkout.express_pay',
          SentryAttribute.bool(featureFlags['checkout.express_pay'] ?? false));

      Sentry.startSpanSync('checkout.validate_cart', (validate) {
        validate.setAttribute('sentry.op', SentryAttribute.string('validation'));
        if (numItems == 0) {
          validate.status = SentrySpanStatusV2.error;
          Sentry.logger.warn('Checkout submitted with an empty cart');
        }
      });

      // Track checkout attempt with metrics
      Sentry.metrics.count('checkout_attempts', 1, attributes: {
        'num_items': SentryAttribute.int(numItems),
      });

      // Log checkout start
      Sentry.logger.fmt.info(
        'Starting checkout: %s items, total %s',
        [args?.numItems ?? 0, subTotal?.toStringAsFixed(2) ?? '0.00'],
        attributes: {
          'num_items': SentryAttribute.int(args?.numItems ?? 0),
          'subtotal': SentryAttribute.double(subTotal ?? 0.0),
          'action': SentryAttribute.string('checkout_start'),
        },
      );

      if (kDebugMode) {
        print(orderPayload);
      }

      // Track API latency
      final startTime = DateTime.now();

      try {
        final checkoutResult = await client.post(
          // Resolve at request time so the OTLP journey posts to flask-otlp.
          Uri.parse(BackendConfig.checkout),
          body: jsonEncode(<String, dynamic>{
            "email": getRandomEmail(),
            "cart": {
              "items": orderPayload,
              "quantities": quantity,
              "total": subTotal,
            },
            "form": {
              "address": null,
              "city": null,
              "country": null,
              "email": getRandomEmail(),
              "firstName": null,
              "lastName": null,
              "state": null,
              "subscribe": null,
              "zipCode": null,
            },
          }),
        );

        // Track API response time
        final latency = DateTime.now().difference(startTime).inMilliseconds;
        Sentry.metrics.distribution(
          'checkout_api_latency',
          latency.toDouble(),
          unit: SentryMetricUnit.millisecond,
          attributes: {
            'status_code': SentryAttribute.int(checkoutResult.statusCode),
          },
        );

        if (checkoutResult.statusCode != 200) {
          span.status = SentrySpanStatusV2.error;
          // Track checkout failure
          Sentry.metrics.count('checkout_failures', 1, attributes: {
            'status_code': SentryAttribute.int(checkoutResult.statusCode),
            'error_type': SentryAttribute.string('http_error'),
          });

          // Log checkout failure with details
          Sentry.logger.fmt.error(
            'Checkout failed with status %s',
            [checkoutResult.statusCode],
            attributes: {
              'http_status': SentryAttribute.int(checkoutResult.statusCode),
              'num_items': SentryAttribute.int(numItems),
              'subtotal': SentryAttribute.double(subTotal ?? 0.0),
              'latency_ms': SentryAttribute.int(latency),
            },
          );

          // Typed exception + the order payload as an attachment, so the
          // issue shows exactly which cart the backend rejected.
          SentryId eventId;
          try {
            throw CheckoutException(
              'Checkout endpoint failed with status ${checkoutResult.statusCode}',
              statusCode: checkoutResult.statusCode,
              itemCount: numItems,
              orderTotal: total,
              endpoint: BackendConfig.checkout,
            );
          } on CheckoutException catch (error, stackTrace) {
            eventId = await captureEmpowerException(
              error,
              stackTrace,
              attachment: SentryAttachment.fromIntList(
                utf8.encode(jsonEncode({'items': orderPayload, 'quantities': quantity})),
                'cart.json',
                contentType: 'application/json',
              ),
            );
          }
          showCheckoutError(eventId);
          if (kDebugMode) {
            print(
              "${checkoutResult.statusCode} + ${checkoutResult.reasonPhrase}",
            );
          }
        } else {
          Sentry.metrics.count('checkout_success', 1, attributes: {
            'num_items': SentryAttribute.int(numItems),
          });
          Sentry.metrics.distribution('checkout.order_value', total,
              unit: 'usd', attributes: {'num_items': SentryAttribute.int(numItems)});
          Sentry.logger.fmt.info('Order placed: %s items, total %s',
              [numItems, total.toStringAsFixed(2)], attributes: {
            'order.total': SentryAttribute.double(total),
            'num_items': SentryAttribute.int(numItems),
          });
        }
      } catch (error, stackTrace) {
        span.status = SentrySpanStatusV2.error;
        // Track exception
        Sentry.metrics.count('checkout_exceptions', 1, attributes: {
          'error_type': SentryAttribute.string(error.runtimeType.toString()),
        });

        // Log exception with context
        Sentry.logger.fmt.error(
          'Checkout exception: %s',
          [error.toString()],
          attributes: {
            'error_type': SentryAttribute.string(error.runtimeType.toString()),
            'num_items': SentryAttribute.int(args?.numItems ?? 0),
            'subtotal': SentryAttribute.double(subTotal ?? 0.0),
          },
        );

        final eventId = await Sentry.captureException(
          error,
          stackTrace: stackTrace,
        );
        showCheckoutError(eventId);
      } finally {
        client.close();
      }
    });

    return Scaffold(
      key: key,
      appBar: AppBar(title: Text("Place Your Order")),
      body: Padding(
        padding: EdgeInsets.fromLTRB(20.0, 40.0, 20.0, 0.0),
        child: Builder(
          builder: (BuildContext context) {
            return Column(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(0, 30, 0, 0),
                  child: Container(
                    height: 150,
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(width: 1.0, color: Colors.grey),
                        left: BorderSide(width: 1.0, color: Colors.grey),
                        right: BorderSide(width: 1.0, color: Colors.grey),
                        bottom: BorderSide(width: 1.0, color: Colors.grey),
                      ),
                    ),
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text("Items (${args?.numItems}):"),
                              Text("\$${subTotal?.toStringAsFixed(2)}"),
                            ],
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text("Shipping & handling:"),
                              Text("\$0.00"),
                            ],
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text("Total before tax:"),
                              Text("\$${subTotal?.toStringAsFixed(2)}"),
                            ],
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text("Estimated tax to be collected:"),
                              Text(
                                "\$${((subTotal ?? 0) * salesTax).toStringAsFixed(2)}",
                              ),
                            ],
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                "Order Total:",
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 18,
                                ),
                              ),
                              Text(
                                "\$${((subTotal ?? 0) + (subTotal ?? 0) * salesTax).toStringAsFixed(2)}",
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.red[900],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                SizedBox(height: 30),
                // Promo Code Section
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Have a promo code?",
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _promoCodeController,
                              decoration: InputDecoration(
                                hintText: "Enter promo code",
                                border: OutlineInputBorder(),
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                              ),
                            ),
                          ),
                          SizedBox(width: 10),
                          ElevatedButton(
                            onPressed: () {
                              applyPromoCode(_promoCodeController.text);
                            },
                            style: ElevatedButton.styleFrom(
                              padding: EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 12,
                              ),
                            ),
                            child: Text('Apply'),
                          ),
                        ],
                      ),
                      if (_promoErrorMessage != null) ...[
                        SizedBox(height: 8),
                        Text(
                          _promoErrorMessage!,
                          style: TextStyle(
                            color: Colors.red,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                SizedBox(height: 30),
                ElevatedButton(
                  onPressed: () {
                    Sentry.addBreadcrumb(
                      Breadcrumb(
                        category: "cart.action",
                        message: "User clicked checkout.",
                      ),
                    );
                    completeCheckout();
                  },
                  child: Text('Place your order'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// Returns an email address for demo/testing.
// - If se is set (not 'tda'): returns se@example.com for easy attribution.
// - If se is 'tda' (default): returns john.logs@example.com ~10 times per day
//   (once per 144-minute window, seeded by day+window so it's deterministic),
//   otherwise returns a unique timestamped address.
String getRandomEmail() {
  if (se != 'tda') {
    return '$se@example.com';
  }
  final now = DateTime.now();
  // Divide the day into 10 equal windows of 144 minutes each (1440 min / 10).
  final minuteOfDay = now.hour * 60 + now.minute;
  final windowIndex = minuteOfDay ~/ 144; // 0–9
  // Seed is unique per calendar day + window, so result is fixed within a window.
  final seed = now.year * 10000 + now.month * 100 + now.day * 10 + windowIndex;
  if (Random(seed).nextBool()) {
    return 'john.logs@example.com';
  }
  return 'user_${now.millisecondsSinceEpoch}@example.com';
}

class CheckoutArguments {
  final double subtotal;
  final int numItems;
  final List cart;
  final Map<String, int> quantity;

  CheckoutArguments({
    required this.subtotal,
    required this.numItems,
    required this.cart,
    required this.quantity,
  });
}
