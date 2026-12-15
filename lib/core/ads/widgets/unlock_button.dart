import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ad_service.dart';
import '../feature_gate.dart';

class UnlockButton extends ConsumerStatefulWidget {
  final GatedFeature feature;
  final String label;
  final VoidCallback onUnlocked;

  const UnlockButton({
    super.key,
    required this.feature,
    required this.label,
    required this.onUnlocked,
  });

  @override
  ConsumerState<UnlockButton> createState() => _UnlockButtonState();
}

class _UnlockButtonState extends ConsumerState<UnlockButton> {
  bool _isLoading = false;

  Future<void> _watchToUnlock() async {
    if (_isLoading) return;
    setState(() => _isLoading = true);

    if (!AdService.instance.isRewardedReady) {
      AdService.instance.preloadRewarded();
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No ad available right now, try again in a minute.'),
          ),
        );
      }
      return;
    }

    AdService.instance.showRewarded(
      onUserEarnedReward: (_) async {
        await ref
            .read(featureGateProvider.notifier)
            .unlockForDuration(widget.feature);
        if (mounted) widget.onUnlocked();
      },
    );

    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: _isLoading ? null : _watchToUnlock,
      icon: _isLoading
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.lock_open_rounded, size: 18),
      label: Text(_isLoading ? 'Loading ad...' : widget.label),
    );
  }
}
