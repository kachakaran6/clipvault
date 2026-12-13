import 'package:flutter_test/flutter_test.dart';
import 'package:media_saver/core/ads/ad_config.dart';
import 'package:media_saver/core/ads/ad_logger.dart';

void main() {
  group('AdConfig', () {
    test('returns test ad unit IDs in debug mode', () {
      expect(AdConfig.bannerAdUnitId, contains('3940256099942544'));
      expect(AdConfig.nativeAdUnitId, contains('3940256099942544'));
      expect(AdConfig.interstitialAdUnitId, contains('3940256099942544'));
      expect(AdConfig.rewardedAdUnitId, contains('3940256099942544'));
    });

    test('frequency cap constants match policy', () {
      expect(AdConfig.interstitialCooldown, const Duration(minutes: 4));
      expect(AdConfig.maxInterstitialsPerDay, 6);
      expect(AdConfig.maxRewardedPerDay, 3);
      expect(AdConfig.enableRewardedInterstitial, isFalse);
    });
  });

  group('AdLogger', () {
    test('tracks load, failure, impression, and click counts', () {
      final logger = AdLogger.instance;
      final before = logger.statusFor(AdFormatType.banner);

      logger.onAdLoaded(AdFormatType.banner, adUnitId: 'test-unit');
      expect(
        logger.statusFor(AdFormatType.banner).loadCount,
        before.loadCount + 1,
      );
      expect(logger.statusFor(AdFormatType.banner).lastResult, 'Loaded');

      logger.onAdFailedToLoad(
        AdFormatType.banner,
        code: 3,
        message: 'No fill',
        adUnitId: 'test-unit',
      );
      expect(
        logger.statusFor(AdFormatType.banner).failCount,
        before.failCount + 1,
      );
      expect(logger.statusFor(AdFormatType.banner).lastErrorCode, 3);

      logger.onAdImpression(AdFormatType.banner);
      expect(
        logger.statusFor(AdFormatType.banner).impressionCount,
        before.impressionCount + 1,
      );

      logger.onAdClicked(AdFormatType.banner);
      expect(
        logger.statusFor(AdFormatType.banner).clickCount,
        before.clickCount + 1,
      );
    });
  });
}
