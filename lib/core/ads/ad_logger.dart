import 'package:flutter/foundation.dart';
import '../services/analytics_service.dart';

enum AdFormatType {
  banner,
  native,
  interstitial,
  rewarded,
  rewardedInterstitial,
}

class AdFormatStatus {
  final AdFormatType format;
  final String lastResult;
  final int? lastErrorCode;
  final String? lastErrorMessage;
  final DateTime? updatedAt;
  final int loadCount;
  final int failCount;
  final int impressionCount;
  final int clickCount;

  const AdFormatStatus({
    required this.format,
    this.lastResult = 'Not loaded',
    this.lastErrorCode,
    this.lastErrorMessage,
    this.updatedAt,
    this.loadCount = 0,
    this.failCount = 0,
    this.impressionCount = 0,
    this.clickCount = 0,
  });

  AdFormatStatus copyWith({
    String? lastResult,
    int? lastErrorCode,
    String? lastErrorMessage,
    DateTime? updatedAt,
    int? loadCount,
    int? failCount,
    int? impressionCount,
    int? clickCount,
  }) {
    return AdFormatStatus(
      format: format,
      lastResult: lastResult ?? this.lastResult,
      lastErrorCode: lastErrorCode,
      lastErrorMessage: lastErrorMessage,
      updatedAt: updatedAt ?? this.updatedAt,
      loadCount: loadCount ?? this.loadCount,
      failCount: failCount ?? this.failCount,
      impressionCount: impressionCount ?? this.impressionCount,
      clickCount: clickCount ?? this.clickCount,
    );
  }
}

/// Central AdMob logger (tag "ADS") tracking lifecycle callbacks and last status per format.
class AdLogger {
  AdLogger._();
  static final AdLogger instance = AdLogger._();

  final Map<AdFormatType, AdFormatStatus> _statuses = {
    for (final f in AdFormatType.values) f: AdFormatStatus(format: f),
  };

  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  AdFormatStatus statusFor(AdFormatType format) => _statuses[format]!;

  Map<AdFormatType, AdFormatStatus> get allStatuses =>
      Map.unmodifiable(_statuses);

  void _emit(AdFormatType format, AdFormatStatus next) {
    _statuses[format] = next;
    revision.value++;
  }

  void log(String message) {
    debugPrint('[ADS] $message');
  }

  void onAdLoaded(AdFormatType format, {String? adUnitId}) {
    final cur = _statuses[format]!;
    _emit(
      format,
      cur.copyWith(
        lastResult: 'Loaded',
        lastErrorCode: null,
        lastErrorMessage: null,
        updatedAt: DateTime.now(),
        loadCount: cur.loadCount + 1,
      ),
    );
    debugPrint('[ADS] onAdLoaded(${format.name}) unit=$adUnitId');
    AnalyticsService.captureEvent('ad_debug', {
      'step': '${format.name}_loaded',
      if (adUnitId != null) 'ad_unit_id': adUnitId,
    });
  }

  void onAdFailedToLoad(
    AdFormatType format, {
    required int code,
    required String message,
    String? adUnitId,
  }) {
    final cur = _statuses[format]!;
    _emit(
      format,
      cur.copyWith(
        lastResult: 'Failed ($code)',
        lastErrorCode: code,
        lastErrorMessage: message,
        updatedAt: DateTime.now(),
        failCount: cur.failCount + 1,
      ),
    );
    debugPrint(
      '[ADS] onAdFailedToLoad(${format.name}) code=$code msg="$message" unit=$adUnitId',
    );
    AnalyticsService.captureError(
      'ads_${format.name}_load',
      'AdLoadError($code): $message',
      null,
      {if (adUnitId != null) 'ad_unit_id': adUnitId},
    );
  }

  void onAdImpression(AdFormatType format) {
    final cur = _statuses[format]!;
    _emit(
      format,
      cur.copyWith(
        updatedAt: DateTime.now(),
        impressionCount: cur.impressionCount + 1,
      ),
    );
    debugPrint('[ADS] onAdImpression(${format.name})');
  }

  void onAdClicked(AdFormatType format) {
    final cur = _statuses[format]!;
    _emit(
      format,
      cur.copyWith(
        updatedAt: DateTime.now(),
        clickCount: cur.clickCount + 1,
      ),
    );
    debugPrint('[ADS] onAdClicked(${format.name})');
  }

  void onAdFailedToShowFullScreenContent(
    AdFormatType format, {
    required int code,
    required String message,
  }) {
    final cur = _statuses[format]!;
    _emit(
      format,
      cur.copyWith(
        lastResult: 'ShowFailed ($code)',
        lastErrorCode: code,
        lastErrorMessage: message,
        updatedAt: DateTime.now(),
        failCount: cur.failCount + 1,
      ),
    );
    debugPrint(
      '[ADS] onAdFailedToShowFullScreenContent(${format.name}) code=$code msg="$message"',
    );
  }
}
