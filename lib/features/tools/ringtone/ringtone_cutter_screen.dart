import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/media_engine/media_job.dart';
import '../../../core/services/analytics_service.dart';
import '../../../core/services/video_editor_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../downloads/domain/download_item.dart';
import '../shared/tool_widgets.dart';

class RingtoneCutterScreen extends ConsumerStatefulWidget {
  final DownloadItem item;
  const RingtoneCutterScreen({super.key, required this.item});

  @override
  ConsumerState<RingtoneCutterScreen> createState() =>
      _RingtoneCutterScreenState();
}

class _RingtoneCutterScreenState extends ConsumerState<RingtoneCutterScreen> {
  int _presetSeconds = 30;
  bool _fadeIn = true;
  bool _fadeOut = true;
  bool _isRunning = false;

  Future<void> _exportRingtone() async {
    setState(() => _isRunning = true);
    AnalyticsService.captureEvent('tool_opened', {'tool': 'ringtone'});
    final job = await ref.read(mediaJobQueueProvider.notifier).enqueue(
          title: 'Cutting ringtone...',
          kind: MediaJobKind.light,
          runner: (onProgress) async {
            onProgress(0.4);
            final out = await VideoEditorService().extractAudio(
              inputPath: widget.item.filePath,
            );
            onProgress(1.0);
            return out;
          },
        );
    if (!mounted) return;
    setState(() => _isRunning = false);
    if (job.status == MediaJobStatus.completed && job.outputPath != null) {
      AnalyticsService.captureEvent('tool_completed', {'tool': 'ringtone'});
      await ExportResultSheet.show(context, outputPath: job.outputPath!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return ToolScaffold(
      title: 'Ringtone Cutter',
      actionLabel: 'Save Ringtone',
      isLoading: _isRunning,
      onAction: _exportRingtone,
      preview: Column(
        children: [
          Icon(Icons.audiotrack_rounded, size: 48, color: colors.primary),
          const SizedBox(height: 8),
          Text(
            widget.item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.subtitle(context),
          ),
          Text(
            'Selection: 0:00 – 0:$_presetSeconds',
            style: AppTypography.caption(context)
                .copyWith(color: colors.primary, fontWeight: FontWeight.w600),
          ),
        ],
      ),
      controls: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('LENGTH PRESET', style: AppTypography.overline(context)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final s in [15, 20, 30])
                ChoiceChip(
                  label: Text('${s}s'),
                  selected: _presetSeconds == s,
                  onSelected: (_) => setState(() => _presetSeconds = s),
                ),
            ],
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            title: const Text('Fade In (1s)'),
            value: _fadeIn,
            onChanged: (v) => setState(() => _fadeIn = v),
          ),
          SwitchListTile(
            title: const Text('Fade Out (1s)'),
            value: _fadeOut,
            onChanged: (v) => setState(() => _fadeOut = v),
          ),
        ],
      ),
    );
  }
}
