# Empower Plant - Flutter Sentry Demo Application

## Project Overview

**Application:** Empower Plant (`empower_flutter`)
**Version:** 10.7.0+1 (matches Sentry SDK version)
**Purpose:** Production-ready Flutter e-commerce app with comprehensive Sentry instrumentation demonstrating best practices for error monitoring, performance tracking, session replay, and user feedback.

**Type:** Full-featured plant shopping app + Sentry demo platform
**Platforms:** iOS, Android, Web, macOS, Linux, Windows

---

## Critical Information

### Branch & Git Status
- **Current Branch:** `feature/comprehensive-sentry-integration`
- **Main Branch:** `main`
- **Latest Commit:** `bf17e76` - Refactor TTFD tracking to use SentryDisplayWidget strategically

### Environment Configuration
- Secrets in `.env` (git-ignored, based on `.env.example`)
- Engineer ID in `lib/se_config.dart` for event separation
- Sentry config: DSN, ORG, PROJECT, AUTH_TOKEN required

### Version Management
- **Format:** `package@version+build` (e.g., `com.example.empower_flutter@10.7.0+1`)
- Version source: `pubspec.yaml`
- Must match Sentry SDK version for consistency
- Distribution set to build number (currently `'1'`)

---

## Architecture Overview

### Directory Structure
```
lib/
├── main.dart                    # Entry point, home page, global setup
├── sentry_setup.dart            # Comprehensive Sentry init (280+ lines)
├── se_config.dart               # Engineer identifier
├── navbar_destination.dart      # Navigation drawer + error triggers
├── product_list.dart            # Home screen, catalog, demo triggers (750+ lines)
├── product_details.dart         # Product detail view
├── cart.dart                    # Shopping cart (shows real prices)
├── checkout.dart                # Checkout flow with metrics/logging
├── backend_config.dart          # Backend base URL selection (standard vs OTLP)
├── platform/                    # Web-safe platform abstraction
│   ├── platform_info.dart       # kIsWeb/defaultTargetPlatform helpers
│   ├── native_info_io.dart      # dart:io-backed native info (mobile/desktop)
│   ├── native_info_web.dart     # Web stub for native info
│   ├── file_io_demo.dart        # Conditional-import entry for file I/O demo
│   ├── file_io_demo_io.dart     # dart:io file I/O demo implementation
│   └── file_io_demo_web.dart    # Web-safe file I/O demo stub
├── webview/                     # Web View journey (distributed tracing)
│   ├── web_view_screen.dart     # Web View drawer screen + transaction
│   ├── web_view_io.dart         # In-app WebView (Android/iOS) / browser (desktop)
│   ├── web_view_web.dart        # dart:ui_web iframe (Flutter web)
│   └── trace_headers.dart       # Builds sentry-trace/baggage query params
└── models/
    └── cart_state_model.dart    # Provider-based cart state

assets/
├── images/                      # Plant product images
├── config/                      # Feature configuration JSONs
└── docs/                        # Dummy documentation files

demo.sh                          # Unified build script for all platforms
```

### Key Files & Purposes

| File | Lines | Purpose |
|------|-------|---------|
| `lib/main.dart` | ~500 | App initialization, home page, navigation, TTFD setup |
| `lib/sentry_setup.dart` | 280+ | Complete Sentry configuration, all features enabled |
| `lib/product_list.dart` | 750+ | Product catalog, API fetching, error/perf triggers |
| `lib/checkout.dart` | ~500 | Checkout flow, metrics, structured logging |
| `demo.sh` | ~940 | Build automation, release management, symbol upload |

---

## Technology Stack

### Core Dependencies
```yaml
Flutter SDK: >= 3.44.0 < 4.0.0   # required by Sentry 10.x
Dart SDK: >= 3.12.0 < 4.0.0

# Sentry
sentry_flutter: ^10.7.0          # Main SDK
sentry_dio: ^10.7.0              # HTTP client integration
sentry_file: ^10.7.0             # File I/O tracking
sentry_logging: ^10.7.0          # Logging integration
sentry_dart_plugin: ^3.6.0       # (dev) symbol/source upload

# State Management & Utils
provider: ^6.1.5                 # State management
flutter_dotenv: ^6.0.2           # Environment variables
dio: ^5.11.1                     # HTTP client
logging: ^1.3.0                  # Structured logging

# Web View feature
webview_flutter: ^4.14.1         # In-app WebView (Android/iOS)
url_launcher: ^6.3.3             # Desktop fallback (system browser)
web: ^1.1.1                      # Flutter web iframe support
```

### External Services
- **Backend API (default):** `https://flask.empower-plant.com/` (products, checkout)
- **Backend API (OTLP):** `https://flask-otlp.empower-plant.com/` (OpenTelemetry-instrumented; used by the OTLP journey)
- **Web app (React):** `https://empower-plant.com/products` (loaded by the Web View journey)
- **Sentry:** Error monitoring, performance, session replay
- **Sentry CLI:** Optional for symbol upload, size analysis, and build distribution

---

## Sentry Integration - Complete Reference

### Initialization Flow
1. `SentryWidgetsFlutterBinding.ensureInitialized()` - Set up bindings
2. `dotenv.load()` - Load environment variables
3. `initSentry()` - Full Sentry initialization from `sentry_setup.dart`
4. Global scope tags: app name, platform, OS, locale, screen size

### Configuration - All Features Enabled (Demo Mode)

```dart
// Sampling (100% for demo)
sampleRate: 1.0                         # All errors captured
tracesSampleRate: 1.0                   # All performance traces
// profilesSampleRate: REMOVED in SDK 10 (Flutter SDK no longer profiles)

// Span Streaming API (default in SDK 10)
traceLifecycle: SentryTraceLifecycle.stream  # Send each span as it finishes
// NOTE: mutually-exclusive switch. In `stream` mode manual spans MUST use the
// `Sentry.startSpan` / `startSpanSync` callback API; the legacy
// `Sentry.startTransaction` / `startChild` APIs are no-ops.

// Session Replay (100% for demo)
replay.onErrorSampleRate: 1.0           # All error sessions
replay.sessionSampleRate: 1.0           # All normal sessions
replay.enableWebReplay: true            # Experimental Flutter Web replay
replay.networkDetailAllowUrls: ['empower-plant.com']  # Request/response in replay (Android)
captureNativeFailedRequests: true       # Opt-in since SDK 10 (iOS/macOS)

// Performance Tracking
enableAutoPerformanceTracing: true      # Automatic spans
enableTimeToFullDisplayTracing: true    # TTFD/TTID tracking
enableUserInteractionTracing: true      # Tap/swipe tracking
enableUserInteractionBreadcrumbs: true  # User action breadcrumbs

// Attachments
attachStacktrace: true                  # Stack traces on all events
attachScreenshot: false                 # Disabled for demo
attachViewHierarchy: true               # UI hierarchy
attachThreads: true                     # Thread info

// Crash Handling
enableNativeCrashHandling: true         # Native crash capture
enableNdkScopeSync: true                # Android NDK scope sync
reportSilentFlutterErrors: true         # Report ErrorWidget errors
anrEnabled: true                        # Android ANR detection (5s)
anrTimeoutInterval: Duration(seconds: 5)
appHangTimeoutInterval: Duration(seconds: 2)  # iOS/macOS hang detection
enableWatchdogTerminationTracking: true # iOS/macOS watchdog

// Logging & Metrics
// enableLogs / enableMetrics: REMOVED in SDK 10 — logs & metrics always on
LoggingIntegration(minSentryLogLevel: Level.INFO)  # package:logging → Sentry logs
maxBreadcrumbs: 100                     # Breadcrumb limit
enableAutoNativeBreadcrumbs: true       # Native breadcrumbs

// Privacy (Demo settings)
sendDefaultPii: true                    # Send PII for demo environment

// Distributed Tracing
tracePropagationTargets: [              # Backends that receive trace headers
  'empower-plant.com',
  'flask.empower-plant.com',
  'flask-otlp.empower-plant.com',
  'localhost',
]
```

### Custom Hooks & Privacy

**beforeSend Hook:**
- Adds `se` tag from engineer config for per-developer separation
- Sets fingerprint: `['{{ default }}', 'se:$se']`

**Session Replay Privacy Masking:**
- Real prices are shown in full in the app UI (e.g. cart item lines and subtotal show `$155.00`); they are masked only in Session Replay
- The `maskCallback` masks Text widgets containing a `$…` value so financial values stay private in replays
- Image masking is explicitly disabled (`maskAllImages = false`, `maskAssetImages = false`) so product photos, icons, and badges render normally in replays — otherwise every image blanks into a redaction box and the replay looks broken
- Everything else in replays is visible

### Integrations Enabled

1. **SentryNavigatorObserver** - Navigation tracking, automatic TTID
2. **SentryHttpClient** - HTTP request tracing
3. **SentryDio** - Dio HTTP client integration (`dio.addSentry()`)
4. **SentryFile** - File I/O instrumentation (`.sentryTrace()`)
5. **LoggingIntegration** - Captures `Logger()` calls as breadcrumbs/events
6. **Spotlight** - Local debugging UI (enabled in `kDebugMode`)

### TTFD/TTID Implementation

**TTID (Time to Initial Display):**
- Automatic via `SentryNavigatorObserver`
- Triggered when route becomes visible

**TTFD (Time to Full Display):**
- Manual via `SentryDisplayWidget.of(context).reportFullyDisplayed()`
- Wrap screen in `SentryDisplayWidget` widget
- Call `reportFullyDisplayed()` when content is fully loaded
- Currently implemented on home page product list

### Engineer Separation Pattern

- Each developer sets their name in `lib/se_config.dart`: `const se = 'your-name';`
- Added as tag on all events: `se: your-name`
- Added to fingerprint for per-engineer issue grouping
- Allows multiple engineers to use same Sentry project without interference

---

## Code Patterns & Conventions

### State Management
- **Pattern:** Provider with `ChangeNotifier`
- **Cart State:** `CartModel` extends `ChangeNotifier`
- **UI Updates:** `Consumer<CartModel>` for reactive updates
- **Global Keys:** `navigatorKey` for programmatic navigation

### Navigation
- **Named Routes:** `/productDetails`, `/checkout`
- **Arguments:** Custom classes (`ProductArguments`, `CheckoutArguments`)
- **Observer:** `SentryNavigatorObserver` tracks all navigation

### Error Handling
```dart
try {
  // Operation
} catch (error, stackTrace) {
  await Sentry.captureException(error, stackTrace: stackTrace);
  // Show user feedback dialog if needed
}
```

### Performance Instrumentation

Uses the Span Streaming API (`traceLifecycle = SentryTraceLifecycle.stream`).
Manual spans use the `Sentry.startSpan` callback API — the span ends automatically
when the callback returns, and its status is set to `error` if the callback throws.
The legacy `Sentry.startTransaction` / `startChild` APIs are no-ops in stream mode.

```dart
// Root span (own trace): pass parentSpan: null. Nested startSpan calls
// automatically parent to the active span via zones.
await Sentry.startSpan('operation_name', (span) async {
  span.setAttribute('sentry.op', SentryAttribute.string('operation_type'));
  span.setAttribute('key', SentryAttribute.string('value'));

  await Sentry.startSpan('child_operation', (child) async {
    child.setAttribute('sentry.op', SentryAttribute.string('child_type'));
    // ... work ...
    // On failure inside a caught block: child.status = SentrySpanStatusV2.error;
  });
}, parentSpan: null);

// For a span that must outlive a single callback (widget lifecycle, stream
// subscription, platform round-trip): startInactiveSpan + manual end().
final span = Sentry.startInactiveSpan('name', parentSpan: null);
// ... later ...
span.status = SentrySpanStatusV2.ok;
span.end();
```

### Structured Logging
```dart
// Setup
final log = Logger('ComponentName');

// Usage with Sentry.logger.fmt (captures to Sentry)
Sentry.logger.fmt.info('User %s clicked button', [userId],
  attributes: {
    'user_id': SentryAttribute.string(userId),
    'button_name': SentryAttribute.string('checkout'),
  }
);

// Standard logging (captured as breadcrumbs via LoggingIntegration)
log.info('Standard log message');
log.severe('Error occurred', error, stackTrace);
```

### Metrics
```dart
// Counter
Sentry.metrics.count('promo_code_attempts', 1,
  attributes: {'code': code, 'result': 'failed'}
);

// Gauge (current value)
Sentry.metrics.gauge('order_value', total,
  unit: SentryMetricUnit.none
);

// Distribution (statistical measurement)
Sentry.metrics.distribution('api_latency', latencyMs,
  unit: SentryMetricUnit.millisecond
);
```

### HTTP Requests
```dart
// Dio integration (automatic tracing)
final dio = Dio();
dio.addSentry();  // Done in sentry_setup.dart

// SentryHttpClient (automatic tracing)
final client = SentryHttpClient();
await client.get(Uri.parse('https://example.com'));
```

---

## Build System - demo.sh

### Commands

```bash
# Build for platform (default: release)
./demo.sh build [platform] [build-type]

# Run on device and create Sentry deploy
./demo.sh run [platform]

# Upload a build for size analysis
./demo.sh upload-size [file] [platform]

# Upload a build to Sentry Build Distribution
./demo.sh distribute <android|aab|ios> [file]

# Verify setup (Flutter, Sentry CLI, .env)
./demo.sh verify

# Show help
./demo.sh help
```

**Note:** `distribute` uploads a built app to Sentry Build Distribution via `sentry-cli build upload` (resolving the default release artifact per platform, reusing the same uploader as size analysis).

### Supported Platforms

| Platform | Command | Output Location |
|----------|---------|-----------------|
| Android APK | `./demo.sh build android` | `build/app/outputs/flutter-apk/app-release.apk` |
| Android AAB | `./demo.sh build aab` | `build/app/outputs/bundle/release/app-release.aab` |
| iOS | `./demo.sh build ios` | `build/ios/iphoneos/Runner.app` |
| Web | `./demo.sh build web` | `build/web/` |
| macOS | `./demo.sh build macos` | `build/macos/Build/Products/Release/` |
| Linux | `./demo.sh build linux` | `build/linux/x64/release/bundle/` |
| Windows | `./demo.sh build windows` | `build/windows/x64/runner/Release/` |

### Build Types
- `release` (default) - Obfuscation, symbol upload, release management
- `profile` - No obfuscation, no release management
- `debug` - No obfuscation, no release management

### Build Process (Release Mode)

1. Validates environment (.env variables)
2. Checks Flutter and Sentry CLI installation
3. Runs `flutter pub get`
4. Builds with obfuscation and debug symbol generation
5. Creates Sentry release: `sentry-cli releases new`
6. Uploads debug symbols and source maps
7. (Optional) Uploads ProGuard mapping for Android
8. (Optional) Uploads build for size analysis
9. Finalizes release: `sentry-cli releases finalize`

### Environment Variables Required

```bash
SENTRY_AUTH_TOKEN=sntryu_xxx              # Sentry auth token
SENTRY_DSN=https://xxx@xxx.ingest.sentry.io/xxx
SENTRY_RELEASE=com.example.empower_flutter@10.7.0+1   # demo.sh overrides this from pubspec.yaml for builds
SENTRY_ENVIRONMENT=development            # development/staging/production
SENTRY_ORG=your-org-slug
SENTRY_PROJECT=your-project-slug
SENTRY_SIZE_ANALYSIS_ENABLED=true         # Optional: enable size tracking
```

---

## Demo Features & Error Triggers

### Available Error Types (via Drawer Menu)

**Dart Errors:**
- Dart Exception - Simple throw
- Timeout Exception - Simulated timeout
- Platform Exception - Native communication error
- Missing Plugin Exception - Plugin not found
- Assertion Error - Failed assertion
- State Error - Invalid state
- Range Error - Out of bounds
- Type Error - Type mismatch

**Native Errors:**
- Native Crash (drawer) - real crash via `SentryFlutter.nativeCrash()` (Android/iOS/macOS); reported on next launch
- Kotlin Exception - Android-only native exception (startup)

**Custom Domain Exceptions (`lib/errors.dart`):**
- `ProductCatalogException` - catalog request/parse failure (thrown from the product grid)
- `ProductDataException` - malformed product payload (warning, product skipped)
- `CheckoutException` - checkout backend failure, with `cart.json` attachment
- `PromoCodeException` - rejected promo code (warning)
- All are enriched in `beforeSend` with an `error.domain` tag + context card

### Performance Issues (Auto-triggered on Home)

**Main Thread Blocking:**
- Database query simulation (2M iterations)
- File I/O on main thread
- JSON decoding (15k items)
- Image decoding on main thread
- Complex regex operations

**Async Issues:**
- N+1 API calls (15 sequential requests)
- Function regression (500ms delay)
- Frame drops (rapid setState calls)

**ANR/Hangs:**
- Android ANR: 10-second freeze
- iOS/macOS App Hang: 3-second freeze

### Checkout Flow Instrumentation

- Promo code validation with metrics
- API latency tracking with distributions
- Structured logging with attributes
- Order value gauge metrics
- User feedback collection on errors

### Web View Journey (Distributed Tracing)

- Drawer item **Web View** opens `https://empower-plant.com/products` inside an in-app WebView (Android/iOS), a `dart:ui_web` iframe (Flutter web), or the system browser (desktop)
- Starts its own transaction `webview/empower-plant` (op `navigation`) on a fresh trace
- Implements **Flutter → web distributed tracing**: attaches the active `sentry-trace`/`baggage` to the loaded URL as query params so the web page's Sentry browser SDK continues the same trace (Flutter → React → backend = one trace)
- Transaction finishes when the page loads
- Code: `lib/webview/` (`web_view_screen.dart`, `web_view_io.dart`, `web_view_web.dart`, `trace_headers.dart`)

### OTLP Backend Journey

- Drawer item **OTLP** opens the home/product experience but routes all backend calls (`/products`, `/checkout`) to the OpenTelemetry-instrumented backend `https://flask-otlp.empower-plant.com` instead of the default `https://flask.empower-plant.com`
- Runs as its own new trace and continues into the OTLP backend via propagated trace headers
- Backend selection is centralized in `lib/backend_config.dart` (`BackendConfig.base`, `.products`, `.checkout`; standard vs OTLP base)

---

## Development Workflow

### Initial Setup

1. Clone repository
2. Copy `.env.example` to `.env`
3. Fill in Sentry credentials (DSN, ORG, PROJECT, AUTH_TOKEN)
4. Update engineer name in `lib/se_config.dart`
5. Run `./demo.sh verify` to check configuration
6. Run `./demo.sh build android` (or your target platform)

### Daily Development

```bash
# Get dependencies
flutter pub get

# Run in debug mode (no Sentry release management)
flutter run -d <device-id>

# Verify code quality
flutter analyze

# Build for testing
./demo.sh build android debug

# Build and run with release management
./demo.sh build android
./demo.sh run android
```

### Testing Sentry Features

1. **Error Tracking:** Use drawer menu to trigger errors
2. **Performance:** Navigate app, check Performance tab in Sentry
3. **Session Replay:** Perform actions, check replay in Sentry Issues
4. **TTFD:** Navigate to home, wait for products to load
5. **Metrics:** Complete checkout flow, check Metrics in Sentry
6. **Logs:** Check Logs section in Sentry Issues
7. **Spotlight:** Run in debug mode, visit `http://localhost:8969` for local Sentry events

### Common Tasks

**Update Version:**
1. Edit `pubspec.yaml` - change version
2. Update `.env` - change `SENTRY_RELEASE`
3. Commit changes
4. Build: `./demo.sh build android`

**Add New Error Trigger:**
1. Add method in `navbar_destination.dart`
2. Add drawer item with trigger
3. Implement error scenario
4. Use `Sentry.captureException()` to capture

**Add Performance Instrumentation:**
1. Start a root span: `await Sentry.startSpan('name', (span) async {...}, parentSpan: null)`
2. Add nested `Sentry.startSpan(...)` calls for sub-operations (auto-parented via zones)
3. Set the op with `span.setAttribute('sentry.op', SentryAttribute.string('...'))`; status is automatic (error on throw)
4. Add metrics if needed

---

## Important Conventions

### File Editing
- **NEVER** use Bash commands for file operations (cat, sed, awk, echo)
- **ALWAYS** use dedicated tools: Read, Edit, Write for files
- **NEVER** run `grep` or `find` commands - use Grep and Glob tools

### Git Workflow
- **Check with user** before destructive operations (force push, reset --hard, etc.)
- **Create NEW commits** after hook failures (not amend)
- **Add files by name** when staging, avoid `git add -A`
- **Never skip hooks** (--no-verify) unless explicitly requested

### Code Style
- Follow `analysis_options.yaml` linting rules
- Keep functions focused and single-purpose
- Use meaningful variable names
- Add comments only where logic isn't self-evident
- Don't add features beyond what's requested

### Sentry Best Practices
- Set `se` tag consistently from `se_config.dart`
- Use structured logging with attributes for searchability
- Add context to transactions with tags/data
- Use appropriate span operations for clarity
- Capture user feedback on critical errors

---

## Size Analysis (Optional Feature)

**Purpose:** Track APK/AAB file size over time in Sentry

**Enable:**
```bash
# In .env
SENTRY_SIZE_ANALYSIS_ENABLED=true
```

**Requirements:**
- Sentry CLI installed (`brew install sentry-cli`)
- Auth token configured
- Release build (not debug/profile)

**Automatic Uploads:**
- APK: `build/app/outputs/flutter-apk/app-release.apk`
- AAB: `build/app/outputs/bundle/release/app-release.aab`
- ProGuard mapping: `build/app/outputs/mapping/release/mapping.txt`

**Disable:** Set to `false` or comment out in `.env` for faster local builds

---

## Troubleshooting

### Build Fails
- Run `./demo.sh verify` to check setup
- Ensure `.env` exists with valid credentials
- Check Flutter installation: `flutter doctor`
- Clean build: `flutter clean && flutter pub get`

### Sentry Events Not Appearing
- Verify DSN in `.env`
- Check Sentry project settings
- Verify sampling rates (should be 1.0 for demo)
- Check Spotlight in debug mode: `http://localhost:8969`

### Symbol Upload Fails
- Verify `SENTRY_AUTH_TOKEN` has upload permissions
- Check `SENTRY_ORG` and `SENTRY_PROJECT` are correct
- Ensure release was created before symbol upload

### TTFD Not Working
- Ensure screen is wrapped in `SentryDisplayWidget`
- Call `reportFullyDisplayed()` when content is ready
- Check that `enableTimeToFullDisplayTracing = true`

---

## Quick Reference

### Key URLs
- **Backend API (default):** `https://flask.empower-plant.com/`
- **Backend API (OTLP):** `https://flask-otlp.empower-plant.com/`
- **Web app (React):** `https://empower-plant.com/products`
- **Spotlight (Debug):** `http://localhost:8969/`
- **GitHub (Sentry SDK):** `https://github.com/getsentry/sentry-dart`

### Important Version Numbers
- **App Version:** 10.7.0+1
- **Flutter SDK:** >= 3.44.0 (iOS 15 / macOS 12 / Android API 24, Swift Package Manager — no CocoaPods)
- **Sentry SDK:** ^10.7.0

### File Locations
- **Config:** `.env`, `lib/se_config.dart`, `pubspec.yaml`
- **Sentry Setup:** `lib/sentry_setup.dart`
- **Backend Selection:** `lib/backend_config.dart`
- **Platform Abstraction:** `lib/platform/`
- **Web View Journey:** `lib/webview/`
- **Build Output:** `build/` directory
- **Debug Symbols:** `build/debug-info/`, `build/app/obfuscation.map.json`

---

*Last Updated: Session creating this CLAUDE.md*
*Current Branch: feature/comprehensive-sentry-integration*
*App Version: 10.7.0+1*
