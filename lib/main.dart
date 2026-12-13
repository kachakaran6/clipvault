import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app/app.dart';
import 'core/ads/ad_service.dart';
import 'core/services/analytics_service.dart';
import 'core/storage/preferences_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await AnalyticsService.init();

  // Global Flutter & platform error tracking to PostHog
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    AnalyticsService.captureError(
      'flutter_error',
      details.exception,
      details.stack,
    );
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    AnalyticsService.captureError('platform_error', error, stack);
    return false;
  };

  // Initialize SharedPreferences
  final sharedPreferences = await SharedPreferences.getInstance();

  // Initialize MobileAds + UMP consent after the first frame (non-blocking cold start)
  WidgetsBinding.instance.addPostFrameCallback((_) {
    AdService.instance.initialize();
  });

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(sharedPreferences),
      ],
      child: const MediaSaverApp(),
    ),
  );
}
