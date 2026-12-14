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
  final bool inline;
  final EdgeInsetsGeometry margin;

  const BannerAdWidget({
    super.key,
    this.inline = false,
    this.margin = const EdgeInsets.symmetric(vertical: 8),
  });

  @override
  ConsumerState<BannerAdWidget> createState() => _BannerAdWidgetState();
}

class _BannerAdWidgetState extends ConsumerState<BannerAdWidget> {
  static DateTime? _globalBlockedUntil;
  static bool _globalLoading = false;

  BannerAd? _bannerAd;
  AdSize? _adSize;
  bool _isLoaded = false;
  bool _isLoading = false;
  int _retryAttempt = 0;
  int? _lastWidth;
  Timer? _retryTimer;
  Timer? _refreshTimer;

  @override
  void dispose() {
    _retryTimer?.cancel();
    _refreshTimer?.cancel();
    _bannerAd?.dispose();
    super.dispose();
  }

  void _disposeAd() {
    _retryTimer?.cancel();
    _refreshTimer?.cancel();
    _bannerAd?.dispose();
    _bannerAd = null;
    _isLoaded = false;
    _isLoading = false;
  }

  Future<void> _loadAd(int width) async {
    if (_isLoading || !mounted) return;
    _lastWidth = width;

    if (_globalLoading) {
      _retryTimer?.cancel();
      _retryTimer = Timer(const Duration(seconds: 2), () {
        if (mounted && _lastWidth != null) _loadAd(_lastWidth!);
      });
      return;
    }

    if (_globalBlockedUntil != null &&
        DateTime.now().isBefore(_globalBlockedUntil!)) {
      final wait = _globalBlockedUntil!.difference(DateTime.now());
      _retryTimer?.cancel();
      _retryTimer = Timer(wait + const Duration(milliseconds: 200), () {
        if (mounted && _lastWidth != null) _loadAd(_lastWidth!);
      });
      return;
    }

    setState(() => _isLoading = true);
    _globalLoading = true;

    await AdService.instance.ensureInitialized();
    if (!mounted) return;

    final size = widget.inline
        ? AdSize.getCurrentOrientationInlineAdaptiveBannerAdSize(width)
        : await AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize(width);

    if (size == null || !mounted) {
      _isLoading = false;
      _globalLoading = false;
      return;
    }

    _bannerAd?.dispose();
    final unitId = AdConfig.bannerAdUnitId;

    final ad = BannerAd(
      adUnitId: unitId,
      size: size,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          _globalLoading = false;
          _globalBlockedUntil = null;
          AdLogger.instance.onAdLoaded(AdFormatType.banner, adUnitId: unitId);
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
          _globalLoading = false;
          _globalBlockedUntil =
              DateTime.now().add(const Duration(seconds: 20));
          AdLogger.instance.onAdFailedToLoad(
            AdFormatType.banner,
            code: error.code,
            message: error.message,
            adUnitId: unitId,
          );
          if (!mounted) return;
          setState(() {
            _bannerAd = null;
            _isLoaded = false;
            _isLoading = false;
          });
          _scheduleRetry();
        },
        onAdImpression: (_) =>
            AdLogger.instance.onAdImpression(AdFormatType.banner),
        onAdClicked: (_) =>
            AdLogger.instance.onAdClicked(AdFormatType.banner),
      ),
    );

    await ad.load();
  }

  void _scheduleRetry() {
    if (_retryAttempt >= 3) return;
    final delaySec = 2 << _retryAttempt; // 2s, 4s, 8s
    _retryAttempt++;
    _retryTimer?.cancel();
    _retryTimer = Timer(Duration(seconds: delaySec), () {
      if (mounted && _lastWidth != null) {
        _loadAd(_lastWidth!);
      }
    });
  }

  void _scheduleRefresh() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer(AdConfig.nativeAdRefreshInterval, () {
      if (mounted && _lastWidth != null) {
        _loadAd(_lastWidth!);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final adsEnabled = ref.watch(adsEnabledProvider);
    if (!adsEnabled) {
      AnalyticsService.captureEvent('ad_debug', {
        'step': 'banner_skipped_ads_disabled',
        'promo_unlocked': ref.read(promoStateProvider).isUnlocked,
        'zen_active': ref.read(zenBoostProvider).isActive,
      });
      _disposeAd();
      return const SizedBox.shrink();
    }

    if (!_isLoaded && _retryAttempt >= 3) {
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
              _bannerAd == null &&
              !_isLoading &&
              _retryAttempt < 3) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _loadAd(width);
            });
          }

          if (!_isLoaded || _bannerAd == null || _adSize == null) {
            if (!_isLoading) {
              return const SizedBox.shrink();
            }
            final colors = AppColors.of(context);
            return Padding(
              padding: widget.margin,
              child: Container(
                height: 60,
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
            child: SizedBox(
              width: _adSize!.width.toDouble(),
              height: _adSize!.height.toDouble(),
              child: AdWidget(ad: _bannerAd!),
            ),
          );
        },
      ),
    );
  }
}
