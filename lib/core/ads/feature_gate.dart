import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'ad_config.dart';
import 'ad_gate.dart';

enum GatedFeature {
  hdQuality,
  batchDownload,
  speedBoost,
  priorityQueue,
  largeFile,
}

class FeatureGateNotifier extends Notifier<Map<GatedFeature, DateTime>> {
  static const _prefix = 'feature_unlock_';

  @override
  Map<GatedFeature, DateTime> build() {
    _load();
    return const {};
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final map = <GatedFeature, DateTime>{};
    for (final f in GatedFeature.values) {
      final ms = prefs.getInt('$_prefix${f.name}');
      if (ms != null) {
        final dt = DateTime.fromMillisecondsSinceEpoch(ms);
        if (dt.isAfter(now)) {
          map[f] = dt;
        }
      }
    }
    state = map;
  }

  bool isUnlocked(GatedFeature feature) {
    final adsEnabled = ref.read(adsEnabledProvider);
    if (!adsEnabled) return true; // Promo code or Zen Boost unlocks all
    final expiry = state[feature];
    return expiry != null && expiry.isAfter(DateTime.now());
  }

  Future<void> unlockForDuration(
    GatedFeature feature, [
    Duration? duration,
  ]) async {
    final prefs = await SharedPreferences.getInstance();
    final expiry =
        DateTime.now().add(duration ?? AdConfig.frequency.featureUnlockDuration);
    await prefs.setInt(
      '$_prefix${feature.name}',
      expiry.millisecondsSinceEpoch,
    );
    state = {...state, feature: expiry};
  }
}

final featureGateProvider =
    NotifierProvider<FeatureGateNotifier, Map<GatedFeature, DateTime>>(
  FeatureGateNotifier.new,
);
