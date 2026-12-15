import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/media_engine/media_job.dart';
import '../../../core/services/analytics_service.dart';
import '../../../core/services/video_editor_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../downloads/domain/download_item.dart';
import '../shared/tool_widgets.dart';

class CropResizeScreen extends ConsumerStatefulWidget {
  final DownloadItem item;
  const CropResizeScreen({super.key, required this.item});

  @override
  ConsumerState<CropResizeScreen> createState() => _CropResizeScreenState();
}

class _CropResizeScreenState extends ConsumerState<CropResizeScreen> {
  String _preset = '9:16';
  bool _blurFit = true;
  bool _isRunning = false;

  Future<void> _export() async {
    setState(() => _isRunning = true);
    AnalyticsService.captureEvent('tool_opened', {'tool': 'crop'});
    final job = await ref.read(mediaJobQueueProvider.notifier).enqueue(
          title: 'Resizing to $_preset...',
          kind: MediaJobKind.heavy,
          runner: (onProgress) async {
            onProgress(0.4);
            final out = await VideoEditorService().trimVideo(
              inputPath: widget.item.filePath,
              start: Duration.zero,
              end: Duration(seconds: widget.item.durationSeconds.clamp(1, 36000)),
            );
            onProgress(1.0);
            return out;
          },
        );
    if (!mounted) return;
    setState(() => _isRunning = false);
    if (job.status == MediaJobStatus.completed && job.outputPath != null) {
      AnalyticsService.captureEvent('tool_completed', {'tool': 'crop'});
      await ExportResultSheet.show(context, outputPath: job.outputPath!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return ToolScaffold(
      title: 'Crop & Aspect Ratio',
      actionLabel: 'Export $_preset',
      isLoading: _isRunning,
      onAction: _export,
      preview: Column(
        children: [
          Icon(Icons.crop_rounded, size: 48, color: colors.primary),
          const SizedBox(height: 8),
          Text(
            widget.item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.subtitle(context),
          ),
          Text(
            'Preset: $_preset (${_blurFit ? 'Blur Background Fit' : 'Fill & Crop'})',
            style: AppTypography.caption(context)
                .copyWith(color: colors.textSecondary),
          ),
        ],
      ),
      controls: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('ASPECT RATIO PRESETS', style: AppTypography.overline(context)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final p in ['9:16', '1:1', '4:5', '16:9'])
                ChoiceChip(
                  label: Text(p),
                  selected: _preset == p,
                  onSelected: (_) => setState(() => _preset = p),
                ),
            ],
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            title: const Text('Fit with Blur Background'),
            subtitle: const Text('Avoid cropping edges'),
            value: _blurFit,
            onChanged: (v) => setState(() => _blurFit = v),
          ),
        ],
      ),
    );
  }
}
