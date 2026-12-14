import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_config.dart';
import 'ad_gate.dart';
import 'ad_logger.dart';
import 'ad_service.dart';
import 'app_open_manager.dart';
import 'widgets/banner_ad_widget.dart';

class AdDoctorScreen extends ConsumerWidget {
  const AdDoctorScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final adsEnabled = ref.watch(adsEnabledProvider);
    final promo = ref.watch(promoStateProvider);
    final zen = ref.watch(zenBoostProvider);
    final adService = AdService.instance;

    final reason = !adsEnabled
        ? (promo.isUnlocked
            ? 'Promo active (${promo.label ?? "VIP"})'
            : (zen.isActive ? 'Zen Boost active' : 'Disabled'))
        : 'Enabled';

    return Scaffold(
      appBar: AppBar(title: const Text('Ad Doctor (Debug)')),
      body: ValueListenableBuilder<int>(
        valueListenable: AdLogger.instance.revision,
        builder: (context, _, _) {
          final statuses = AdLogger.instance.allStatuses;
          final totalImpressions = statuses.values
              .fold<int>(0, (sum, s) => sum + s.impressionCount);
          final estRevenue = (totalImpressions / 1000.0) *
              AdConfig.frequency.estimatedEcpmUsd;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _InfoTile('Ad Profile', AdConfig.activeProfile.name),
              _InfoTile('Use Test Ads', '${AdConfig.useTestAds} (env/toggle)'),
              _InfoTile('Banner Unit', AdConfig.bannerAdUnitId),
              _InfoTile('SDK Initialized', '${adService.isInitialized}'),
              _InfoTile('Consent Checked', '${adService.isConsentChecked}'),
              _InfoTile('adsEnabled', '$adsEnabled ($reason)'),
              _InfoTile('debugBypassCaps', '${AdConfig.debugBypassCaps}'),
              _InfoTile(
                'Est. Revenue',
                '\$${estRevenue.toStringAsFixed(4)} ($totalImpressions imp @ \$${AdConfig.frequency.estimatedEcpmUsd} eCPM)',
              ),
              const Divider(height: 24),
              const Text(
                'Format Statuses',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 8),
              for (final entry in statuses.entries)
                _InfoTile(
                  entry.key.name.toUpperCase(),
                  '${entry.value.lastResult} | loads:${entry.value.loadCount} fails:${entry.value.failCount} imp:${entry.value.impressionCount}',
                ),
              const Divider(height: 24),
              SwitchListTile(
                title: const Text('Force Google Test Ads'),
                subtitle: const Text('Prove rendering using official test IDs'),
                value: AdConfig.forceTestAdsOverride,
                onChanged: (val) {
                  AdConfig.forceTestAdsOverride = val;
                  AdLogger.instance.revision.value++;
                },
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ElevatedButton(
                    onPressed: () => adService.preloadInterstitial(),
                    child: const Text('Load Interstitial'),
                  ),
                  ElevatedButton(
                    onPressed: () => adService.showInterstitial(),
                    child: const Text('Show Interstitial'),
                  ),
                  ElevatedButton(
                    onPressed: () => AppOpenManager.instance.showIfAvailable(),
                    child: const Text('Trigger App Open'),
                  ),
                  ElevatedButton(
                    onPressed: () => adService.preloadRewarded(),
                    child: const Text('Load Rewarded'),
                  ),
                  ElevatedButton(
                    onPressed: () => adService.showRewarded(
                      onUserEarnedReward: (_) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Reward earned!')),
                        );
                      },
                    ),
                    child: const Text('Show Rewarded'),
                  ),
                  OutlinedButton(
                    onPressed: () {
                      MobileAds.instance.openAdInspector((error) {
                        if (error != null && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Ad Inspector: ${error.message}'),
                            ),
                          );
                        }
                      });
                    },
                    child: const Text('Open Ad Inspector'),
                  ),
                  OutlinedButton(
                    onPressed: () {
                      ref.read(zenBoostProvider.notifier).refresh();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Caps refreshed!')),
                        );
                      }
                    },
                    child: const Text('Reset Caps'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const BannerAdWidget(),
            ],
          );
        },
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  final String label;
  final String value;
  const _InfoTile(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}
