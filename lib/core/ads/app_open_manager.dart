import 'package:flutter/widgets.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_config.dart';
import 'ad_logger.dart';

/// Manages App Open Ads on resume from background (>= 30s),
/// with 4h expiry, max 4/day, and 60s full-screen gap protection.
class AppOpenManager with WidgetsBindingObserver {
  AppOpenManager._();
  static final AppOpenManager instance = AppOpenManager._();

  AppOpenAd? _appOpenAd;
  DateTime? _loadTime;
  DateTime? _backgroundedAt;
  DateTime? _lastFullScreenShownAt;
  int _shownToday = 0;
  String _shownDayKey = '';
  bool _isShowing = false;
  bool _isLoading = false;
  bool _adsEnabled = true;

  void setAdsEnabled(bool enabled) {
    _adsEnabled = enabled;
    if (!enabled) {
      _appOpenAd?.dispose();
      _appOpenAd = null;
    }
  }

  void markFullScreenShown() {
    _lastFullScreenShownAt = DateTime.now();
  }

  bool get isAdAvailable {
    if (_appOpenAd == null || _loadTime == null) return false;
    return DateTime.now().difference(_loadTime!) <
        AdConfig.frequency.appOpenExpiry;
  }

  void startObserving() {
    WidgetsBinding.instance.addObserver(this);
    preload();
  }

  void stopObserving() {
    WidgetsBinding.instance.removeObserver(this);
    _appOpenAd?.dispose();
    _appOpenAd = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _backgroundedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final bg = _backgroundedAt;
      _backgroundedAt = null;
      if (bg != null &&
          DateTime.now().difference(bg) >=
              AdConfig.frequency.appOpenBackgroundCooldown) {
        showIfAvailable();
      }
    }
  }

  Future<void> preload() async {
    if (!_adsEnabled || _isLoading || isAdAvailable) return;
    _isLoading = true;
    final unitId = AdConfig.appOpenAdUnitId;

    await AppOpenAd.load(
      adUnitId: unitId,
      request: const AdRequest(),
      adLoadCallback: AppOpenAdLoadCallback(
        onAdLoaded: (ad) {
          _appOpenAd = ad;
          _loadTime = DateTime.now();
          _isLoading = false;
          AdLogger.instance.onAdLoaded(
            AdFormatType.interstitial,
            adUnitId: unitId,
          );
        },
        onAdFailedToLoad: (error) {
          _isLoading = false;
          AdLogger.instance.onAdFailedToLoad(
            AdFormatType.interstitial,
            code: error.code,
            message: error.message,
            adUnitId: unitId,
          );
        },
      ),
    );
  }

  bool _canShowToday() {
    if (AdConfig.debugBypassCaps) return true;
    final now = DateTime.now();
    final key = '${now.year}-${now.month}-${now.day}';
    if (_shownDayKey != key) {
      _shownDayKey = key;
      _shownToday = 0;
    }
    if (_shownToday >= AdConfig.frequency.maxAppOpensPerDay) return false;
    if (_lastFullScreenShownAt != null &&
        now.difference(_lastFullScreenShownAt!) <
            AdConfig.frequency.fullScreenGap) {
      return false;
    }
    return true;
  }

  void showIfAvailable() {
    if (!_adsEnabled || _isShowing || !_canShowToday()) return;
    if (!isAdAvailable) {
      preload();
      return;
    }

    final ad = _appOpenAd!;
    _appOpenAd = null;
    _isShowing = true;

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) {
        _shownToday++;
        _lastFullScreenShownAt = DateTime.now();
      },
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _isShowing = false;
        preload();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        ad.dispose();
        _isShowing = false;
        AdLogger.instance.onAdFailedToShowFullScreenContent(
          AdFormatType.interstitial,
          code: error.code,
          message: error.message,
        );
        preload();
      },
    );
    ad.show();
  }
}
