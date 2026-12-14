import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../../services/analytics_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_radii.dart';
import '../ad_config.dart';
import '../ad_gate.dart';
import '../ad_logger.dart';
import '../ad_service.dart';

class BannerAdWidget extends ConsumerStatefulWidget {
  final String placement;
  final bool inline;
  final EdgeInsetsGeometry margin;

  const BannerAdWidget({
    super.key,
    this.placement = 'banner_default',
    this.inline = false,
    this.margin = const EdgeInsets.symmetric(vertical: 8),
  });

  @override
  ConsumerState<BannerAdWidget> createState() => _BannerAdWidgetState();
}

class _BannerAdWidgetState extends ConsumerState<BannerAdWidget> {
  static final Map<String, bool> _inFlightByUnit = {};
  static final Map<String, DateTime> _blockedUntilByUnit = {};
  static const List<int> _backoffSeconds = [5, 15, 45, 120];

  BannerAd? _bannerAd;
  AdSize? _adSize;
  bool _isLoaded = false;
  bool _isLoading = false;
  bool _useStandardFallback = false;
  bool _skeletonExpired = false;
  int _retryAttempt = 0;
  int? _lastWidth;
  Timer? _retryTimer;
  Timer? _refreshTimer;
  Timer? _skeletonTimer;

  @override
  void dispose() {
    _retryTimer?.cancel();
    _refreshTimer?.cancel();
    _skeletonTimer?.cancel();
    _bannerAd?.dispose();
    super.dispose();
  }

  void _disposeAd() {
    _retryTimer?.cancel();
    _refreshTimer?.cancel();
    _skeletonTimer?.cancel();
    _bannerAd?.dispose();
    _bannerAd = null;
    _isLoaded = false;
    _isLoading = false;
  }

  Future<void> _loadAd(int width) async {
    if (_isLoading || !mounted) return;
    if (!TickerMode.of(context)) return; // Do not load on hidden IndexedStack tabs

    final unitId = AdConfig.bannerUnitFor(widget.placement);
    _lastWidth = width;

    if (_inFlightByUnit[unitId] == true) {
      _retryTimer?.cancel();
      _retryTimer = Timer(const Duration(seconds: 2), () {
        if (mounted && _lastWidth != null) _loadAd(_lastWidth!);
      });
      return;
    }

    final blockedUntil = _blockedUntilByUnit[unitId];
    if (blockedUntil != null && DateTime.now().isBefore(blockedUntil)) {
      final wait = blockedUntil.difference(DateTime.now());
      _retryTimer?.cancel();
      _retryTimer = Timer(wait + const Duration(milliseconds: 200), () {
        if (mounted && _lastWidth != null) _loadAd(_lastWidth!);
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _skeletonExpired = false;
    });
    _inFlightByUnit[unitId] = true;

    _skeletonTimer?.cancel();
    _skeletonTimer = Timer(const Duration(seconds: 8), () {
      if (mounted && !_isLoaded) {
        setState(() => _skeletonExpired = true);
      }
    });

    await AdService.instance.ensureInitialized();
    if (!mounted) {
      _inFlightByUnit[unitId] = false;
      return;
    }

    final AdSize? size;
    if (_useStandardFallback) {
      size = AdSize.banner;
    } else if (widget.inline) {
      size = AdSize.getCurrentOrientationInlineAdaptiveBannerAdSize(width);
    } else {
      size = await AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize(width);
    }

    if (size == null || !mounted) {
      _inFlightByUnit[unitId] = false;
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    AnalyticsService.captureEvent('ad_requested', {
      'placement': widget.placement,
      'format': _useStandardFallback ? 'banner_320x50' : 'banner_adaptive',
      'test_mode': AdConfig.useTestAds,
    });

    _bannerAd?.dispose();

    final ad = BannerAd(
      adUnitId: unitId,
      size: size,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          _inFlightByUnit[unitId] = false;
          _blockedUntilByUnit.remove(unitId);
          _skeletonTimer?.cancel();
          AdLogger.instance.onAdLoaded(AdFormatType.banner, adUnitId: unitId);
          AnalyticsService.captureEvent('ad_loaded', {
            'placement': widget.placement,
            'format': _useStandardFallback ? 'banner_320x50' : 'banner_adaptive',
          });
          if (!mounted) {
            ad.dispose();
            return;
          }
          setState(() {
            _bannerAd = ad as BannerAd;
            _adSize = size;
            _isLoaded = true;
            _isLoading = false;
            _retryAttempt = 0;
          });
          _scheduleRefresh();
        },
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
          _inFlightByUnit[unitId] = false;
          _skeletonTimer?.cancel();
          AdLogger.instance.onAdFailedToLoad(
            AdFormatType.banner,
            code: error.code,
            message: error.message,
            adUnitId: unitId,
          );
          AnalyticsService.captureEvent('ad_failed', {
            'placement': widget.placement,
            'code': error.code,
            'message': error.message,
          });
          if (!mounted) return;

          // Fallback: adaptive -> standard 320x50 on code 1 or 3
          if (!_useStandardFallback && (error.code == 1 || error.code == 3)) {
            _useStandardFallback = true;
            AnalyticsService.captureEvent('ad_fallback', {
              'placement': widget.placement,
              'from': 'banner_adaptive',
              'to': 'banner_320x50',
            });
          }

          setState(() {
            _bannerAd = null;
            _isLoaded = false;
            _isLoading = false;
          });
          _scheduleRetry(unitId);
        },
        onAdImpression: (_) {
          AdLogger.instance.onAdImpression(AdFormatType.banner);
          AnalyticsService.captureEvent('ad_impression', {
            'placement': widget.placement,
          });
        },
        onAdClicked: (_) =>
            AdLogger.instance.onAdClicked(AdFormatType.banner),
      ),
    );

    await ad.load();
  }

  void _scheduleRetry(String unitId) {
    if (_retryAttempt >= _backoffSeconds.length) return;
    final delaySec = _backoffSeconds[_retryAttempt];
    _retryAttempt++;
    _blockedUntilByUnit[unitId] =
        DateTime.now().add(Duration(seconds: delaySec));
    _retryTimer?.cancel();
    _retryTimer = Timer(Duration(seconds: delaySec), () {
      if (mounted && _lastWidth != null) {
        _loadAd(_lastWidth!);
      }
    });
  }

  void _scheduleRefresh() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer(AdConfig.frequency.bannerRefreshInterval, () {
      if (mounted && _lastWidth != null) {
        _loadAd(_lastWidth!);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final adsEnabled = ref.watch(adsEnabledProvider);
    if (!adsEnabled) {
      _disposeAd();
      return const SizedBox.shrink();
    }

    final isTabVisible = TickerMode.of(context);
    if (!isTabVisible && !_isLoaded) {
      return const SizedBox.shrink();
    }

    if (!_isLoaded && _retryAttempt >= _backoffSeconds.length) {
      return const SizedBox.shrink();
    }

    return Semantics(
      label: 'Advertisement',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth.isFinite
              ? constraints.maxWidth.truncate()
              : MediaQuery.of(context).size.width.truncate();

          if (width > 0 &&
              isTabVisible &&
              _bannerAd == null &&
              !_isLoading &&
              _retryAttempt < _backoffSeconds.length) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _loadAd(width);
            });
          }

          if (!_isLoaded || _bannerAd == null || _adSize == null) {
            if (!_isLoading || _skeletonExpired) {
              return const SizedBox.shrink();
            }
            final colors = AppColors.of(context);
            return Padding(
              padding: widget.margin,
              child: Container(
                height: 52,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: colors.surfaceAlt,
                  borderRadius: AppRadii.r12,
                ),
              ),
            );
          }

          return Padding(
            padding: widget.margin,
            child: Center(
              child: SizedBox(
                width: _adSize!.width.toDouble(),
                height: _adSize!.height.toDouble(),
                child: AdWidget(ad: _bannerAd!),
              ),
            ),
          );
        },
      ),
    );
  }
}
