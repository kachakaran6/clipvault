import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ads/feature_gate.dart';
import '../../../core/ads/widgets/unlock_button.dart';
import '../../../core/services/analytics_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radii.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/url_validator.dart';
import '../../../core/widgets/app_button.dart';
import '../../inspect/presentation/inspect_controller.dart';

class BatchQueueScreen extends ConsumerStatefulWidget {
  const BatchQueueScreen({super.key});

  @override
  ConsumerState<BatchQueueScreen> createState() => _BatchQueueScreenState();
}

class _BatchQueueScreenState extends ConsumerState<BatchQueueScreen> {
  final TextEditingController _controller = TextEditingController();
  List<String> _links = [];
  final Set<String> _selected = {};
  bool _audioOnly = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _parseLinks() {
    final lines = _controller.text
        .split(RegExp(r'[\r\n]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty && UrlValidator.isValidUrl(s))
        .toSet()
        .toList();
    setState(() {
      _links = lines;
      _selected
        ..clear()
        ..addAll(lines);
    });
  }

  Future<void> _startBatch() async {
    if (_selected.isEmpty) return;
    final unlocked =
        ref.read(featureGateProvider.notifier).isUnlocked(GatedFeature.batchDownload);
    if (_selected.length > 5 && !unlocked) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Free limit is 5 items. Unlock unlimited below.'),
        ),
      );
      return;
    }

    AnalyticsService.captureEvent('batch_started', {
      'count': _selected.length,
      'audio_only': _audioOnly,
    });

    final first = _selected.first;
    Navigator.of(context).pop();
    await ref.read(inspectControllerProvider.notifier).inspectUrl(first);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final unlocked =
        ref.read(featureGateProvider.notifier).isUnlocked(GatedFeature.batchDownload);

    return Scaffold(
      appBar: AppBar(title: const Text('Batch Queue')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              controller: _controller,
              maxLines: 5,
              decoration: InputDecoration(
                hintText: 'Paste multiple links (one per line)...',
                filled: true,
                fillColor: colors.surface,
                border: OutlineInputBorder(borderRadius: AppRadii.r14),
              ),
              onChanged: (_) => _parseLinks(),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              title: const Text('Audio Only (M4A)'),
              value: _audioOnly,
              onChanged: (v) => setState(() => _audioOnly = v),
            ),
            if (_links.isNotEmpty) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${_selected.length} of ${_links.length} selected',
                    style: AppTypography.caption(context),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        if (_selected.length == _links.length) {
                          _selected.clear();
                        } else {
                          _selected.addAll(_links);
                        }
                      });
                    },
                    child: Text(
                      _selected.length == _links.length
                          ? 'Select None'
                          : 'Select All',
                    ),
                  ),
                ],
              ),
              for (final link in _links)
                CheckboxListTile(
                  value: _selected.contains(link),
                  title: Text(
                    link,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onChanged: (v) {
                    setState(() {
                      if (v == true) {
                        _selected.add(link);
                      } else {
                        _selected.remove(link);
                      }
                    });
                  },
                ),
            ],
            if (_selected.length > 5 && !unlocked) ...[
              const SizedBox(height: 12),
              UnlockButton(
                feature: GatedFeature.batchDownload,
                label: 'Watch ad to unlock unlimited batch (1h)',
                onUnlocked: () => setState(() {}),
              ),
            ],
            const SizedBox(height: 16),
            AppButton(
              label: 'Start Batch (${_selected.length})',
              isFullWidth: true,
              onPressed: _selected.isEmpty ? null : _startBatch,
            ),
          ],
        ),
      ),
    );
  }
}
