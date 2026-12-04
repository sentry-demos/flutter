import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:dio/dio.dart';
import 'package:sentry_dio/sentry_dio.dart';
import 'package:sentry_logging/sentry_logging.dart';
import 'package:logging/logging.dart';
import 'errors.dart';
import 'platform/platform_info.dart';
import 'se_config.dart';

// Re-export the web-safe file-I/O demo helpers (native uses dart:io + sentry_file).
export 'platform/file_io_demo.dart' show sentryFileExample;

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

/// The customer type chosen for this app session (set during [initSentry]).
/// Reused across the app so user/context enrichment stays consistent.
String sessionCustomerType = 'enterprise';

/// Generates a random customer type based on specified distribution
/// - 40% enterprise
/// - 20% small-plan
/// - 20% medium-plan
/// - 20% large-plan
String getRandomCustomerType() {
  final random = Random();
  final value = random.nextDouble(); // 0.0 to 1.0

  if (value < 0.40) {
    return 'enterprise';
  } else if (value < 0.60) {
    return 'small-plan';
  } else if (value < 0.80) {
    return 'medium-plan';
  } else {
    return 'large-plan';
  }
}

/// Extracts the build number from a release like `pkg@1.2.3+4` (→ `4`).
String sentryDist(String? release) {
  final plus = release?.lastIndexOf('+') ?? -1;
  return plus >= 0 ? release!.substring(plus + 1) : '1';
}

/// Session-level feature flags. Each evaluation is recorded with
/// [Sentry.addFeatureFlag] so error events carry a "Feature Flags" context and
/// issues can be filtered/compared by flag value.
final Map<String, bool> featureFlags = {};

Future<void> evaluateFeatureFlags() async {
  final random = Random();
  featureFlags
    ..['checkout.express_pay'] = random.nextBool()
    ..['catalog.plant_care_tips'] = random.nextDouble() < 0.3
    ..['promo.holiday_banner'] = true;
  for (final flag in featureFlags.entries) {
    await Sentry.addFeatureFlag(flag.key, flag.value);
  }
}

/// Captures a typed Empower Plant domain error at [level], optionally with an
/// extra attachment. Domain tag + context are added in [beforeSend].
Future<SentryId> captureEmpowerException(
  EmpowerException error,
  StackTrace stackTrace, {
  SentryLevel level = SentryLevel.error,
  SentryAttachment? attachment,
}) {
  return Sentry.captureException(
    error,
    stackTrace: stackTrace,
    withScope: (scope) {
      scope.level = level;
      if (attachment != null) scope.addAttachment(attachment);
    },
  );
}

FutureOr<SentryEvent?> beforeSend(SentryEvent event, Hint hint) async {
  // Add the se tag for engineer separation
  final tags = <String, String>{};
  if (event.tags != null) tags.addAll(event.tags!);
  tags['se'] = se;

  // Enrich typed domain errors — whether captured manually or reported by
  // Flutter's error handler — with an `error.domain` tag and a context card.
  final throwable = event.throwable;
  if (throwable is EmpowerException) {
    tags['error.domain'] = throwable.domain;
    event.contexts[throwable.domain] = throwable.sentryContext;
  }
  event.tags = tags;

  // Add the se tag to the fingerprint for grouping by engineer
  event.fingerprint = ['{{ default }}', 'se:$se'];

  return event;
}

Future<void> initSentry({required VoidCallback appRunner}) async {
  // Get configuration from dart-define (for release builds) or dotenv (for debug)
  const dartDefineDsn = String.fromEnvironment('SENTRY_DSN', defaultValue: '');
  const dartDefineRelease = String.fromEnvironment('SENTRY_RELEASE', defaultValue: '');
  const dartDefineEnvironment = String.fromEnvironment('SENTRY_ENVIRONMENT', defaultValue: '');
  // Verbose SDK logging is opt-in so you can watch envelopes being sent when
  // verifying delivery: `flutter run --dart-define=SENTRY_DEBUG=true`
  // (or set SENTRY_DEBUG=true in .env). Off by default so release builds stay quiet.
  const dartDefineDebug = bool.fromEnvironment('SENTRY_DEBUG', defaultValue: false);

  final String? sentryDsn = dartDefineDsn.isNotEmpty ? dartDefineDsn : dotenv.env['SENTRY_DSN'];
  final String? sentryRelease = dartDefineRelease.isNotEmpty ? dartDefineRelease : dotenv.env['SENTRY_RELEASE'];
  final String? sentryEnvironment = dartDefineEnvironment.isNotEmpty ? dartDefineEnvironment : dotenv.env['SENTRY_ENVIRONMENT'];
  final bool sentryDebug = dartDefineDebug || (dotenv.env['SENTRY_DEBUG']?.toLowerCase() == 'true');

  await SentryFlutter.init((options) {
    // ========================================
    // Core Configuration
    // ========================================
    options.dsn = sentryDsn;

    // Release must match exactly with uploaded debug symbols
    // CRITICAL: This must be in format "appname@version+build" (e.g., "empower_flutter@9.25.0+1")
    options.release = sentryRelease;
    options.environment = sentryEnvironment;

    // Distribution = build number (the part after '+' in the release, e.g.
    // "com.example.empower_flutter@10.7.0+1" → "1") for symbol matching.
    options.dist = sentryDist(sentryRelease);

    // Debug settings (disabled for production to ensure proper symbol resolution)
    // Toggle on via --dart-define=SENTRY_DEBUG=true (or SENTRY_DEBUG=true in .env)
    // to see envelope transmission / diagnostics when verifying event delivery.
    options.debug = sentryDebug;
    options.diagnosticLevel = sentryDebug ? SentryLevel.debug : SentryLevel.error;

    // ========================================
    // Sampling Configuration
    // ========================================
    // Capture 100% of errors (recommended for demo, adjust in production)
    options.sampleRate = 1.0;

    // Capture 100% of performance traces (adjust in production based on volume)
    options.tracesSampleRate = 1.0;

    // Span Streaming API — the default in SDK 10.x, set explicitly for clarity.
    // Each span is sent as soon as it finishes. In `stream` mode manual spans
    // must use `Sentry.startSpan` / `startSpanSync` / `startInactiveSpan`; the
    // legacy `Sentry.startTransaction` / `startChild` APIs are no-ops.
    options.traceLifecycle = SentryTraceLifecycle.stream;

    // NOTE: `profilesSampleRate` was removed in SDK 10.0 — the Flutter SDK no
    // longer captures profiles (Android was never supported; iOS/macOS
    // continuous profiling is in beta in 10.8).

    // ========================================
    // Session Replay Configuration
    // ========================================
    // Capture 100% of error sessions with replay
    options.replay.onErrorSampleRate = 1.0;
    // Capture 100% of normal sessions with replay (adjust in production)
    options.replay.sessionSampleRate = 1.0;
    // Experimental Flutter Web replay (SDK 10.3+, CanvasKit/Skwasm renderers).
    // ignore: experimental_member_use
    options.replay.enableWebReplay = true;
    // Show request/response details for backend calls in the replay's Network
    // tab (Android only today). Bodies are captured because sendDefaultPii=true.
    options.replay.networkDetailAllowUrls.addAll(['empower-plant.com']);

    // ========================================
    // Performance Tracking
    // ========================================
    // Enable automatic performance tracking
    options.enableAutoPerformanceTracing = true;

    // Enable Time to Initial Display (TTID) and Time to Full Display (TTFD) tracking
    options.enableTimeToFullDisplayTracing = true;

    // Enable user interaction tracing (tap, swipe, etc.)
    options.enableUserInteractionTracing = true;
    options.enableUserInteractionBreadcrumbs = true;

    // ========================================
    // Breadcrumbs & Context
    // ========================================
    options.maxBreadcrumbs = 100;
    options.enableAutoNativeBreadcrumbs = true;

    // ========================================
    // Attachments & Screenshots
    // ========================================
    options.attachStacktrace = true;
    options.attachScreenshot = false; // Disabled for demo
    // options.screenshotQuality = SentryScreenshotQuality.high; // Not needed when screenshots are disabled
    options.attachViewHierarchy = true;
    options.attachThreads = true;

    // ========================================
    // Crash & Error Handling
    // ========================================
    options.enableNativeCrashHandling = true;
    options.enableNdkScopeSync = true;
    options.reportSilentFlutterErrors = true;

    // ANR (Application Not Responding) detection for Android
    options.anrEnabled = true;
    options.anrTimeoutInterval = const Duration(seconds: 5);

    // App Hang tracking for iOS/macOS
    // Enabled by default in Sentry Flutter SDK 9.0.0+
    // Watchdog termination tracking (iOS/macOS)
    options.enableWatchdogTerminationTracking = true;

    // Configure App Hang tracking for iOS/macOS
    if (isIOS || isMacOS) {
      // App hang timeout interval (default is 2 seconds)
      options.appHangTimeoutInterval = const Duration(seconds: 2);
      // Note: App Hang Tracking V2 is enabled by default in SDK 9.0.0+
      // It automatically measures duration and differentiates between
      // fully-blocking and non-fully-blocking app hangs
    }

    // ========================================
    // Session Tracking
    // ========================================
    options.enableAutoSessionTracking = true;
    options.enableScopeSync = true;

    // ========================================
    // HTTP Request Tracking
    // ========================================
    options.captureFailedRequests = true;
    // SDK 10 made native (iOS/macOS URLSession) failed-request capture opt-in;
    // keep the v9 behavior so native HTTP failures are still reported.
    options.captureNativeFailedRequests = true;
    options.maxRequestBodySize = MaxRequestBodySize.medium;

    // Distributed tracing: attach `sentry-trace` + `baggage` headers to
    // outgoing requests to the Empower Plant backends (and localhost for dev)
    // so spans link across services. SentryHttpClient/SentryDio honor this.
    options.tracePropagationTargets
      ..clear()
      ..addAll([
        'empower-plant.com',
        'flask.empower-plant.com',
        // OTLP-instrumented backend — propagate the trace so it continues
        // into the flask-otlp service (distributed tracing into OpenTelemetry).
        'flask-otlp.empower-plant.com',
        'localhost',
      ]);

    // ========================================
    // Logging & Metrics
    // ========================================
    // SDK 10: logs and metrics are always on (`enableLogs` / `enableMetrics`
    // were removed). `package:logging` records are turned into breadcrumbs
    // (>= INFO), error events (>= SEVERE) and Sentry structured logs (>= INFO).
    options.addIntegration(LoggingIntegration(
      minBreadcrumbLevel: Level.INFO,
      minEventLevel: Level.SEVERE,
      minSentryLogLevel: Level.INFO,
    ));

    // ========================================
    // Privacy & PII
    // ========================================
    // Set to true to capture personally identifiable information
    // (user IP, request headers, user.id, user.name, user.email in logs/metrics)
    // Enable for maximum telemetry in demo environment
    options.sendDefaultPii = true;

    // ========================================
    // Session Replay Privacy Configuration
    // ========================================
    // Keep images visible in replays so the app renders normally (product photos,
    // icons, badges). Masking every image blanks the whole replay UI into boxes.
    options.privacy.maskAllImages = false;
    options.privacy.maskAssetImages = false;
    // Leave text unmasked by default — we use a callback to selectively mask prices
    options.privacy.maskAllText = false;

    // Mask any Text widget that displays a price (starts with '$') unless it has
    // already been partially obscured in the cart (e.g. '$1XX.XX' format).
    options.privacy.maskCallback<Text>(
      (element, widget) {
        final text = widget.data ?? '';
        // Already-masked cart prices contain 'X' — let them render as-is
        if (text.startsWith('\$') && !text.contains('X')) {
          return SentryMaskingDecision.mask;
        }
        return SentryMaskingDecision.continueProcessing;
      },
    );

    // ========================================
    // Additional Configuration
    // ========================================
    options.maxCacheItems = 30;
    options.sendClientReports = true;
    options.reportPackages = true;

    // Sends the envelope to both Sentry and Spotlight which is helpful for debugging
    // https://spotlightjs.com/setup/headless/
    options.spotlight = Spotlight(enabled: kDebugMode);

    // ========================================
    // Custom Hooks
    // ========================================
    // Ensure the se tag is added to all events for engineer separation
    options.beforeSend = beforeSend;
    // options.beforeBreadcrumb = yourBeforeBreadcrumbFunction;
  }, appRunner: appRunner);

  // ========================================
  // Customer Type & Demo Context Configuration
  // ========================================
  // Set a random customer type tag for all events to demonstrate tag filtering
  // Distribution: 40% enterprise, 20% small-plan, 20% medium-plan, 20% large-plan
  final customerType = getRandomCustomerType();
  sessionCustomerType = customerType;
  Sentry.configureScope((scope) {
    // Tags for fast filtering/segmentation in the Issues/Performance views.
    scope.setTag('customerType', customerType);
    scope.setTag('app.flavor', 'demo');
    scope.setTag('app.platform', platformName);
    scope.setTag('se', se);

    // Scope TAGS aren't applied to spans in the Span Streaming API — only to
    // error events. Set the same separation keys as scope ATTRIBUTES so the SDK
    // auto-includes them on every streamed span, keeping Performance/Trace data
    // filterable per engineer (and by customer type), consistent with errors.
    // https://docs.sentry.io/platforms/dart/guides/flutter/tracing/streamed-spans/
    scope.setAttributes({
      'se': SentryAttribute.string(se),
      'customerType': SentryAttribute.string(customerType),
      'app.flavor': SentryAttribute.string('demo'),
      'app.platform': SentryAttribute.string(platformName),
    });

    // A baseline identified user so every event has user context (overridden
    // per-session in product_list with a randomized email to vary the cohort).
    scope.setUser(SentryUser(
      id: se,
      username: se,
      email: '$se@empower-plant.com',
      data: {'customerType': customerType, 'segment': customerType},
    ));

    // Custom contexts — show up as their own cards on the event detail page.
    scope.setContexts('demo', {
      'engineer': se,
      'customer_type': customerType,
      'sdk': 'sentry_flutter',
      'features': const [
        'errors',
        'tracing',
        'profiling',
        'session_replay',
        'logs',
        'metrics',
        'distributed_tracing',
      ],
    });
    scope.setContexts('release_info', {
      'release': sentryRelease ?? 'unknown',
      'environment': sentryEnvironment ?? 'unknown',
      'dist': sentryDist(sentryRelease),
    });

    if (kDebugMode) {
      print('Sentry: Set customerType tag to: $customerType');
    }
  });

  await evaluateFeatureFlags();

  // ========================================
  // HTTP Client Integration (Dio)
  // ========================================
  // Create a global Dio instance with Sentry integration
  final dio = Dio();
  dio.addSentry();
  // You can now use this dio instance throughout your app for HTTP requests
}

// Show user feedback dialog from a global error handler
void showUserFeedbackDialog(BuildContext context, SentryId eventId) async {
  final nameController = TextEditingController();
  final descController = TextEditingController();
  final result = await showDialog<Map<String, String>>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Send Feedback'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: nameController,
            decoration: InputDecoration(hintText: 'Your Name'),
          ),
          SizedBox(height: 8),
          TextField(
            controller: descController,
            decoration: InputDecoration(hintText: 'Describe what happened'),
            maxLines: 4,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(
            context,
          ).pop({'name': nameController.text, 'desc': descController.text}),
          child: Text('Send'),
        ),
      ],
    ),
  );
  if (result != null &&
      result['desc'] != null &&
      result['desc']!.trim().isNotEmpty) {
    await Sentry.captureFeedback(
      SentryFeedback(
        message: result['desc']!,
        associatedEventId: eventId,
        name: result['name'],
      ),
    );
  }
}

// `sentryFileExample()` (instrumented file-I/O transaction) lives in
// platform/file_io_demo_io.dart and is re-exported above (web build gets a no-op).

// Example logger usage
final log = Logger('EmpowerPlantLogger');

void testSentryLogging() {
  log.info('Sentry logging breadcrumb!');
  try {
    throw StateError('Intentional error for Sentry logging test');
  } catch (error, stackTrace) {
    log.severe('Sentry logging error!', error, stackTrace);
  }
}
