import 'package:flutter/material.dart';
import 'dart:async';
import 'package:flutter/services.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'backend_config.dart';
import 'main.dart';
import 'platform/platform_info.dart';
import 'sentry_setup.dart';
import 'webview/web_view_screen.dart';

class Destination {
  IconData icon;
  String title;
  Widget child;

  Destination(this.icon, this.title, this.child);

  Destination.withChild(this.icon, this.title, this.child);
}

class DestinationView extends StatefulWidget {
  const DestinationView({super.key, required this.destination});
  final Destination destination;
  @override
  // ignore: library_private_types_in_public_api
  _DestinationViewState createState() => _DestinationViewState();
}

class _DestinationViewState extends State<DestinationView> {
  final channel = const MethodChannel('example.flutter.sentry.io');
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.destination.title),
        // Custom, keyed drawer button so Sentry's user-interaction span reads
        // `ui.action.click - open_navigation_menu` instead of the cryptic
        // built-in `StandardComponentType.drawerButton`. The tooltip preserves
        // the "Open navigation menu" accessibility label.
        leading: Builder(
          builder: (context) => IconButton(
            key: const ValueKey('open_navigation_menu'),
            icon: const Icon(Icons.menu),
            tooltip: 'Open navigation menu',
            onPressed: () => Scaffold.of(context).openDrawer(),
          ),
        ),
      ),
      drawer: Drawer(
        child: ListView(
          children: ListTile.divideTiles(
            context: context,
            tiles: [
              ListTile(
                title: Text('Back'),
                trailing: Icon(Icons.arrow_forward),
                onTap: () async {
                  Navigator.pop(context);
                  await Sentry.startSpan('drawer.back', (span) async {
                    span.setAttribute('sentry.op', SentryAttribute.string('ui.action'));
                    span.setAttribute('plant_action', SentryAttribute.string('navigate_back'));
                    await Sentry.startSpan('User navigates back from Drawer', (child) async {
                      child.setAttribute('sentry.op', SentryAttribute.string('ui.action'));
                      child.setAttribute('drawer', SentryAttribute.string('back_button'));
                    });
                  }, parentSpan: null);
                },
              ),
              // Web View — opens empower-plant.com with Flutter-side
              // distributed tracing (sentry-trace/baggage attached to the load).
              // Shown on all platforms (in-app webview on mobile, iframe on web,
              // system browser on desktop).
              ListTile(
                title: const Text('Web View'),
                onTap: () {
                  // The Web View journey gets its own transaction + trace,
                  // started inside WebViewScreen after navigation settles
                  // (so it doesn't inherit the current screen's trace).
                  Sentry.addBreadcrumb(Breadcrumb(
                    category: 'ui.action',
                    message: 'Opened Web View',
                    level: SentryLevel.info,
                    data: {'url': kWebViewUrl},
                  ));
                  Navigator.pop(context);
                  // No named route here: WebViewScreen owns its own trace +
                  // transaction (bound to scope) so the trace handed to the
                  // loaded page is unambiguously the webview transaction's.
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const WebViewScreen(
                        url: kWebViewUrl,
                        title: 'Empower Plant (Web)',
                      ),
                    ),
                  );
                },
              ),
              // OTLP — opens the home page but routes all backend calls
              // (/products, /checkout) to the OpenTelemetry-instrumented
              // backend (flask-otlp), as its own new trace/journey.
              ListTile(
                title: const Text('OTLP'),
                onTap: () {
                  Sentry.addBreadcrumb(Breadcrumb(
                    category: 'ui.action',
                    message: 'Opened OTLP backend journey',
                    level: SentryLevel.info,
                    data: {'backend': BackendConfig.otlpBase},
                  ));
                  Navigator.pop(context);
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      // Named route → new trace for the OTLP journey.
                      settings: const RouteSettings(
                        name: HomePage.otlpRouteName,
                      ),
                      builder: (_) =>
                          const HomePage(backendBase: BackendConfig.otlpBase),
                    ),
                  );
                },
              ),
              // Built-in Sentry feedback form (name/email/message + screenshot).
              ListTile(
                title: const Text('Send Feedback'),
                onTap: () {
                  Navigator.pop(context);
                  Sentry.metrics.count('feedback.form_opened', 1);
                  SentryFeedbackForm.show(context);
                },
              ),
              // Real native (C/ObjC/JNI) crash via the Sentry native SDK. The
              // app terminates; the crash is uploaded on the next launch.
              if (isAndroid || isIOS || isMacOS)
                ListTile(
                  title: const Text('Native Crash'),
                  onTap: () async {
                    Navigator.pop(context);
                    Sentry.logger.warn('User triggered a native crash', attributes: {
                      'plant_action': SentryAttribute.string('native_crash'),
                    });
                    // No flush API in the Dart SDK: give the log a moment to
                    // leave before the process dies (the crash itself is
                    // persisted natively and sent on next launch).
                    await Future<void>.delayed(const Duration(seconds: 2));
                    await SentryFlutter.nativeCrash();
                  },
                ),
              // Platform-specific: ANR for Android, App Hang for iOS/macOS
              if (isAndroid)
                ListTile(
                  title: Text('ANR (Android)'),
                  onTap: () async {
                    Navigator.pop(context);
                    await Sentry.startSpan('drawer.anr', (span) async {
                      span.setAttribute('sentry.op', SentryAttribute.string('ui.action'));
                      span.setAttribute('plant_action', SentryAttribute.string('simulate_anr'));
                      await Sentry.startSpan('Simulate ANR: Watering plant too long', (child) async {
                        child.setAttribute('sentry.op', SentryAttribute.string('main.thread.block'));
                        child.setAttribute('duration', SentryAttribute.int(10));
                        // Block main thread for 10 seconds to trigger ANR
                        final start = DateTime.now();
                        while (DateTime.now().difference(start).inSeconds < 10) {}
                      });
                    }, parentSpan: null);
                  },
                ),
              if (isIOS || isMacOS)
                ListTile(
                  title: Text('App Hang (iOS/macOS)'),
                  onTap: () async {
                    Navigator.pop(context);
                    await Sentry.startSpan('drawer.app_hang', (span) async {
                      span.setAttribute('sentry.op', SentryAttribute.string('ui.action'));
                      span.setAttribute('plant_action', SentryAttribute.string('simulate_app_hang'));
                      await Sentry.startSpan('Simulate App Hang: Plant processing stuck', (child) async {
                        child.setAttribute('sentry.op', SentryAttribute.string('main.thread.block'));
                        child.setAttribute('duration', SentryAttribute.int(3));
                        // Block main thread for 3 seconds to trigger App Hang
                        // (App hang threshold is 2 seconds by default)
                        final start = DateTime.now();
                        while (DateTime.now().difference(start).inSeconds < 3) {}
                      });
                    }, parentSpan: null);
                  },
                ),
            ],
          ).toList(),
        ),
      ),
      body: Container(
        padding: const EdgeInsets.all(0.0),
        alignment: Alignment.center,
        child: widget.destination.child,
      ),
    );
  }

  Future<void> execute(String method) async {
    await Sentry.startSpan('execute.$method', (span) async {
      span.setAttribute('sentry.op', SentryAttribute.string('ui.action'));
      span.setAttribute('method', SentryAttribute.string(method));
      await Sentry.startSpan('Execute method: $method', (child) async {
        child.setAttribute('sentry.op', SentryAttribute.string('method.channel.invoke'));
        child.setAttribute('channel', SentryAttribute.string('example.flutter.sentry.io'));
        try {
          await channel.invokeMethod<void>(method);
          // Success status is applied automatically when the callback returns.
        } catch (error, stackTrace) {
          child.status = SentrySpanStatusV2.error;
          final eventId = await Sentry.captureException(
            error,
            stackTrace: stackTrace,
          );
          // Show user feedback dialog for Dart exceptions
          if (mounted && error is! PlatformException) {
            showUserFeedbackDialog(context, eventId);
          }
        }
      });
    }, parentSpan: null);
  }
}
