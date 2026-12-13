import 'package:flutter/foundation.dart';
import 'package:posthog_flutter/posthog_flutter.dart';

/// Centralized PostHog analytics & error tracking service (EU Cloud).
class AnalyticsService {
  AnalyticsService._();

  static final Posthog _posthog = Posthog();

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
