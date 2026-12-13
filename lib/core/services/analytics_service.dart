import 'package:flutter/foundation.dart';
import 'package:posthog_flutter/posthog_flutter.dart';

/// Centralized PostHog analytics & error tracking service (EU Cloud).
class AnalyticsService {
  AnalyticsService._();

  static final Posthog _posthog = Posthog();
  static bool _initialized = false;

  /// Explicitly initializes PostHog SDK (EU Cloud) so events, logs, and
  /// screen traces always flush even if AndroidManifest auto-init is skipped.
  static Future<void> init() async {
    if (_initialized) return;
    try {
      final config = PostHogConfig(
        'phc_kfhF8CcWaDyDdprguVeHCav5aSocZ49MsFJQEJ9XbVj8',
      );
      config.host = 'https://eu.i.posthog.com';
      config.captureApplicationLifecycleEvents = true;
      config.debug = kDebugMode;
      await _posthog.setup(config);
      _initialized = true;
      await captureEvent('app_initialized');
    } catch (e) {
      debugPrint('PostHog init error: $e');
    }
  }

  /// Captures a custom analytics event.
  static Future<void> captureEvent(
    String eventName, [
    Map<String, Object>? properties,
  ]) async {
    try {
      await _posthog.capture(
        eventName: eventName,
        properties: properties,
      );
    } catch (e) {
      debugPrint('PostHog captureEvent error: $e');
    }
  }

  /// Captures a screen view event.
  static Future<void> captureScreen(
    String screenName, [
    Map<String, Object>? properties,
  ]) async {
    try {
      await _posthog.screen(
        screenName: screenName,
        properties: properties,
      );
    } catch (e) {
      debugPrint('PostHog captureScreen error: $e');
    }
  }

  /// Captures an application error or failure log with stack trace context.
  static Future<void> captureError(
    String source,
    Object error, [
    StackTrace? stackTrace,
    Map<String, Object>? extra,
  ]) async {
    try {
      final props = <String, Object>{
        'source': source,
        'error_type': error.runtimeType.toString(),
        'error_message': error.toString(),
        if (stackTrace != null)
          'stack_trace': stackTrace.toString().split('\n').take(15).join('\n'),
        ...?extra,
      };
      await _posthog.capture(
        eventName: 'app_error',
        properties: props,
      );
    } catch (e) {
      debugPrint('PostHog captureError failed: $e');
    }
  }

  /// Sends a structured application log (`info`, `warn`, `error`) to PostHog.
  static Future<void> log(
    String level,
    String message, {
    String? source,
    Map<String, Object>? extra,
  }) async {
    try {
      await _posthog.capture(
        eventName: 'app_log',
        properties: <String, Object>{
          'level': level,
          'message': message,
          if (source != null) 'source': source,
          ...?extra,
        },
      );
    } catch (e) {
      debugPrint('PostHog log failed: $e');
    }
  }
}
