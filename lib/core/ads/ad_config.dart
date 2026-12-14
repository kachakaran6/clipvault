import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

enum AdProfile { balanced, highYield }

class AdFrequencyTable {
  final Duration bannerRefreshInterval;
  final int nativeListInterval;
  final int nativePoolSize;
  final Duration interstitialCooldown;
  final int maxInterstitialsPerDay;
  final int tabSwitchInterval;
  final int libraryOpenInterval;
  final Duration appOpenBackgroundCooldown;
  final int maxAppOpensPerDay;
  final Duration appOpenExpiry;
  final Duration fullScreenGap;
  final int maxRewardedPerDay;
  final Duration zenBoostDuration;
  final Duration zenBoostMaxStack;
  final Duration featureUnlockDuration;
  final int largeFileThresholdMb;
  final double estimatedEcpmUsd;

  const AdFrequencyTable({
    required this.bannerRefreshInterval,
    required this.nativeListInterval,
    required this.nativePoolSize,
    required this.interstitialCooldown,
    required this.maxInterstitialsPerDay,
    required this.tabSwitchInterval,
    required this.libraryOpenInterval,
    required this.appOpenBackgroundCooldown,
    required this.maxAppOpensPerDay,
    required this.appOpenExpiry,
    required this.fullScreenGap,
    required this.maxRewardedPerDay,
    required this.zenBoostDuration,
    required this.zenBoostMaxStack,
    required this.featureUnlockDuration,
    required this.largeFileThresholdMb,
    required this.estimatedEcpmUsd,
  });
}

/// Defines the duration type for a promo code.
enum PromoDurationType {
  lifetime,
  days,
}

/// Represents a secure, hashed promo code rule.
class PromoCodeEntry {
  final String sha256Hash;
  final PromoDurationType type;
  final int days;
  final String label;

  const PromoCodeEntry({
    required this.sha256Hash,
    required this.type,
    this.days = 0,
    required this.label,
  });

  const PromoCodeEntry.lifetime(this.sha256Hash, this.label)
      : type = PromoDurationType.lifetime,
        days = 0;

  const PromoCodeEntry.days(this.sha256Hash, this.days, this.label)
      : type = PromoDurationType.days;

  bool get isLifetime => type == PromoDurationType.lifetime;
}

/// Central configuration for all monetization, AdMob ad units, safety policies,
/// frequency caps, and promo code verification.
class AdConfig {
  AdConfig._();

  // ─── Salt for Promo Code Offline Hashing ──────────────────────────────────
  static const String promoCodeSalt =
      'ClipVault_AdFree_Monetization_Salt_2026_SecureKey';

  // ─── Native Ad Factory Identifier ─────────────────────────────────────────
  static const String nativeAdFactoryId = 'clipvault_native_card';

  // ─── Pre-configured Valid Promo Codes (SHA-256 Hashes) ────────────────────
  // Generated via `dart run tool/hash_promo.dart` (do not store plaintext VIP codes here):
  static const List<PromoCodeEntry> validPromoCodes = [
    PromoCodeEntry.lifetime(
      '8c4062b8ec7af0207e17d0473da03c3b528e94819b67f3f007bea62f560c7590',
      'VIP Lifetime Pass',
    ),
    PromoCodeEntry.days(
      '709a283f4207a5a4b87e14f1152e10f4ae732095ba6ee38fffd85ea852934932',
      30,
      'Zen Pass (30 Days)',
    ),
    PromoCodeEntry.days(
      'ab2aea1a359fdee536ddf1e9cd216b347717df51aefa3d582a049e9246436c7d',
      7,
      'Trial Pass (7 Days)',
    ),
    PromoCodeEntry.days(
      '9ed3562883ec3579db61b2d44113e45f5a4ce4a32584794c776e6f410f328ad2',
      30,
      '30-Day Ad-Free Pass',
    ),
    PromoCodeEntry.days(
      'e77c46201a496ec0c80f08fe24db98cf994cbfbe7674063f9cf4c1a7ccb7d261',
      7,
      '7-Day Trial',
    ),
  ];

  // ─── AdMob App ID ─────────────────────────────────────────────────────────
  // Configured in AndroidManifest.xml:
  // Sample Test App ID: ca-app-pub-3940256099942544~3347511713
  // Replace in release with: ca-app-pub-YOUR_PUBLISHER_ID~YOUR_APP_ID

  // ─── Ad Unit IDs ──────────────────────────────────────────────────────────
  // Google Official Test IDs used in Debug; Real IDs plugged in for Release.
  // --------------------------------------------------------------------------

  static const AdProfile activeProfile = AdProfile.highYield;

  /// Compile-time flag (`--dart-define=FORCE_TEST_ADS=true`) or runtime Ad Doctor override.
  static const bool _envForceTestAds =
      bool.fromEnvironment('FORCE_TEST_ADS', defaultValue: false);
  static bool forceTestAdsOverride = false;
  static bool get forceTestAds => _envForceTestAds || forceTestAdsOverride;
  static bool get useTestAds => kDebugMode || forceTestAds;

  static const AdFrequencyTable highYieldTable = AdFrequencyTable(
    bannerRefreshInterval: Duration(seconds: 30),
    nativeListInterval: 4,
    nativePoolSize: 3,
    interstitialCooldown: Duration(seconds: 90),
    maxInterstitialsPerDay: 20,
    tabSwitchInterval: 4,
    libraryOpenInterval: 3,
    appOpenBackgroundCooldown: Duration(seconds: 30),
    maxAppOpensPerDay: 4,
    appOpenExpiry: Duration(hours: 4),
    fullScreenGap: Duration(seconds: 60),
    maxRewardedPerDay: 6,
    zenBoostDuration: Duration(hours: 2),
    zenBoostMaxStack: Duration(hours: 6),
    featureUnlockDuration: Duration(hours: 1),
    largeFileThresholdMb: 200,
    estimatedEcpmUsd: 2.50,
  );

  static AdFrequencyTable get frequency => highYieldTable;

  // 0. Banner Ad Unit IDs
  static const String _androidBannerTest = 'ca-app-pub-3940256099942544/9214589741';
  static const String _androidBannerRelease = 'ca-app-pub-6721729055053884/4573620389';
  static const String _iosBannerTest = 'ca-app-pub-3940256099942544/2435281174';
  static const String _iosBannerRelease = 'ca-app-pub-6721729055053884/4573620389';

  static String bannerUnitFor(String placement) {
    // Separate placement keys allow per-placement AdMob IDs & per-unit rate-limit guards.
    return bannerAdUnitId;
  }

  static String get bannerAdUnitId {
    if (useTestAds) {
      return defaultTargetPlatform == TargetPlatform.iOS
          ? _iosBannerTest
          : _androidBannerTest;
    }
    return defaultTargetPlatform == TargetPlatform.iOS
        ? _iosBannerRelease
        : _androidBannerRelease;
  }

  // 1. Native Ad Unit IDs
  static const String _androidNativeTest = 'ca-app-pub-3940256099942544/2247696110';
  static const String _androidNativeRelease = 'ca-app-pub-6721729055053884/6587366634';
  static const String _iosNativeTest = 'ca-app-pub-3940256099942544/3986624511';
  static const String _iosNativeRelease = 'ca-app-pub-6721729055053884/6587366634';

  static String get nativeAdUnitId {
    if (useTestAds) {
      return defaultTargetPlatform == TargetPlatform.iOS
          ? _iosNativeTest
          : _androidNativeTest;
    }
    return defaultTargetPlatform == TargetPlatform.iOS
        ? _iosNativeRelease
        : _androidNativeRelease;
  }

  // 2. Interstitial Ad Unit IDs
  static const String _androidInterstitialTest = 'ca-app-pub-3940256099942544/1033173712';
  static const String _androidInterstitialRelease = 'ca-app-pub-6721729055053884/2600467279';
  static const String _iosInterstitialTest = 'ca-app-pub-3940256099942544/4411468910';
  static const String _iosInterstitialRelease = 'ca-app-pub-6721729055053884/2600467279';

  static String get interstitialAdUnitId {
    if (useTestAds) {
      return defaultTargetPlatform == TargetPlatform.iOS
          ? _iosInterstitialTest
          : _androidInterstitialTest;
    }
    return defaultTargetPlatform == TargetPlatform.iOS
        ? _iosInterstitialRelease
        : _androidInterstitialRelease;
  }

  // 3. Rewarded "Zen Boost" Ad Unit IDs
  static const String _androidRewardedTest = 'ca-app-pub-3940256099942544/5224354917';
  static const String _androidRewardedRelease = 'ca-app-pub-6721729055053884/1172543374';
  static const String _iosRewardedTest = 'ca-app-pub-3940256099942544/1712485313';
  static const String _iosRewardedRelease = 'ca-app-pub-6721729055053884/1172543374';

  static String get rewardedAdUnitId {
    if (useTestAds) {
      return defaultTargetPlatform == TargetPlatform.iOS
          ? _iosRewardedTest
          : _androidRewardedTest;
    }
    return defaultTargetPlatform == TargetPlatform.iOS
        ? _iosRewardedRelease
        : _androidRewardedRelease;
  }

  static String? get fallbackNativeAdUnitId =>
      kDebugMode ? (defaultTargetPlatform == TargetPlatform.iOS ? _iosNativeTest : _androidNativeTest) : null;

  static String? get fallbackInterstitialAdUnitId =>
      kDebugMode ? (defaultTargetPlatform == TargetPlatform.iOS ? _iosInterstitialTest : _androidInterstitialTest) : null;

  static String? get fallbackRewardedAdUnitId =>
      kDebugMode ? (defaultTargetPlatform == TargetPlatform.iOS ? _iosRewardedTest : _androidRewardedTest) : null;

  static const String _androidAppOpenTest = 'ca-app-pub-3940256099942544/9257395921';
  static const String _androidAppOpenRelease = 'ca-app-pub-6721729055053884/2600467279';
  static const String _iosAppOpenTest = 'ca-app-pub-3940256099942544/5575463023';
  static const String _iosAppOpenRelease = 'ca-app-pub-6721729055053884/2600467279';

  static String get appOpenAdUnitId {
    if (useTestAds) {
      return defaultTargetPlatform == TargetPlatform.iOS
          ? _iosAppOpenTest
          : _androidAppOpenTest;
    }
    return defaultTargetPlatform == TargetPlatform.iOS
        ? _iosAppOpenRelease
        : _androidAppOpenRelease;
  }

  static const bool debugBypassCaps = kDebugMode;
  static const bool enableRewardedInterstitial = false;
  static const int maxInterstitialsPerDay = 6;
  static const int maxRewardedPerDay = 3;
  static const List<String> testDeviceIds = <String>[];

  // ─── Target & Privacy RequestConfiguration ────────────────────────────────
  static RequestConfiguration get requestConfiguration => RequestConfiguration(
        maxAdContentRating: MaxAdContentRating.pg,
        tagForChildDirectedTreatment: TagForChildDirectedTreatment.no,
        testDeviceIds: kDebugMode ? testDeviceIds : const <String>[],
      );

  // ─── Frequency Caps & Timing Rules ────────────────────────────────────────
  /// Refresh visible native ad at most once every 60 seconds
  static const Duration nativeAdRefreshInterval = Duration(seconds: 60);

  /// Interstitial: minimum cooldown between consecutive interstitials (4 minutes)
  static const Duration interstitialCooldown = Duration(minutes: 4);

  /// Interstitial: minimum time since app installation before any interstitial can appear (24 hours)
  static const Duration interstitialInstallCooldown = Duration(hours: 24);

  /// Interstitial: minimum session count before interstitials can appear
  static const int interstitialMinSessions = 3;

  /// Interstitial: only eligible after every 3rd completed download
  static const int interstitialDownloadFrequency = 3;

  /// Interstitial: maximum interstitials shown per calendar day
  static const int interstitialDailyCap = 3;

  /// Interstitial: idle duration after download completion before pre-notice appears
  static const Duration interstitialPostDownloadIdle = Duration(seconds: 2);

  /// Interstitial: soft pre-notice display duration before ad presentation
  static const Duration interstitialPreNoticeDuration = Duration(milliseconds: 1200);

  /// Rewarded Zen Boost: maximum rewarded ads per calendar day
  static const int rewardedDailyCap = 3;

  /// Rewarded Zen Boost: ad-free time awarded per completed ad
  static const Duration zenBoostAdFreeDuration = Duration(hours: 2);

  /// Rewarded Zen Boost: maximum total stackable ad-free time (6 hours)
  static const Duration zenBoostMaxStackDuration = Duration(hours: 6);

  /// Rewarded Zen Boost: priority queue downloads granted (optional)
  static const int zenBoostPriorityDownloads = 3;

  /// Promo code: wrong attempts threshold triggering lockout
  static const int promoMaxFailedAttempts = 5;

  /// Promo code: lockout duration after 5 failed attempts (5 minutes)
  static const Duration promoLockoutDuration = Duration(minutes: 5);

  // ─── Blocked Sensitive Categories (for AdMob Console Blocking Controls) ────
  // Configure these in Google AdMob Console > Blocking controls > Sensitive categories:
  // 1. Alcohol & Tobacco
  // 2. Gambling & Betting
  // 3. Dating & Personal Relationships
  // 4. Politics, Elections & Activism
  // 5. Religion & Belief Systems
  // 6. Weight Loss, Diets & Supplements
  // 7. Get-Rich-Quick, Crypto Speculation & Work-From-Home schemes
  // 8. Adult, Sexual Content & Suggestive Themes
}
