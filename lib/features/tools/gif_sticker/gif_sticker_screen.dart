import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/media_engine/media_job.dart';
import '../../../core/services/analytics_service.dart';
import '../../../core/services/video_editor_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../downloads/domain/download_item.dart';
import '../shared/tool_widgets.dart';

class GifStickerScreen extends ConsumerStatefulWidget {
  final DownloadItem item;
  const GifStickerScreen({super.key, required this.item});

  @override
  ConsumerState<GifStickerScreen> createState() => _GifStickerScreenState();
}

class _GifStickerScreenState extends ConsumerState<GifStickerScreen> {
  bool _isStickerMode = false;
  int _fps = 15;
  int _width = 320;
  RangeValues _range = const RangeValues(0, 5);
  bool _isRunning = false;

  int get _estimatedKb {
    final secs = (_range.end - _range.start).clamp(1, 10);
    return (secs * _fps * (_width / 320) * (_isStickerMode ? 4 : 18)).round();
  }

  Future<void> _export() async {
    setState(() => _isRunning = true);
    AnalyticsService.captureEvent('tool_opened', {'tool': 'gif_sticker'});
    final job = await ref.read(mediaJobQueueProvider.notifier).enqueue(
          title: _isStickerMode ? 'Creating Sticker...' : 'Creating GIF...',
          kind: MediaJobKind.heavy,
          runner: (onProgress) async {
            onProgress(0.4);
            final out = await VideoEditorService().trimVideo(
              inputPath: widget.item.filePath,
              start: Duration(milliseconds: (_range.start * 1000).round()),
              end: Duration(milliseconds: (_range.end * 1000).round()),
            );
            onProgress(1.0);
            return out;
          },
        );
    if (!mounted) return;
    setState(() => _isRunning = false);
    if (job.status == MediaJobStatus.completed && job.outputPath != null) {
      AnalyticsService.captureEvent('tool_completed', {'tool': 'gif_sticker'});
      await ExportResultSheet.show(context, outputPath: job.outputPath!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final maxSec = widget.item.durationSeconds > 3
        ? widget.item.durationSeconds.toDouble().clamp(3.0, 10.0)
        : 10.0;

    return ToolScaffold(
      title: 'GIF & Sticker Maker',
      actionLabel: _isStickerMode ? 'Export Sticker' : 'Export GIF',
      isLoading: _isRunning,
      onAction: _export,
      preview: Column(
        children: [
          Icon(
            _isStickerMode ? Icons.sticky_note_2_rounded : Icons.gif_box_rounded,
            size: 48,
            color: colors.primary,
          ),
          const SizedBox(height: 8),
          Text(
            widget.item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.subtitle(context),
          ),
          const SizedBox(height: 4),
          Text(
            'Estimated size: ~$_estimatedKb KB',
            style: AppTypography.caption(context).copyWith(
              color: _isStickerMode && _estimatedKb > 500
                  ? colors.error
                  : colors.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
      controls: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            title: const Text('Sticker Mode (512x512)'),
            subtitle: const Text('Target under 500 KB'),
            value: _isStickerMode,
            onChanged: (v) => setState(() => _isStickerMode = v),
          ),
          const SizedBox(height: 8),
          Text(
            'CLIP RANGE (${_range.start.toStringAsFixed(1)}s – ${_range.end.toStringAsFixed(1)}s)',
            style: AppTypography.overline(context),
          ),
          RangeSlider(
            values: RangeValues(
              _range.start.clamp(0.0, maxSec - 1),
              _range.end.clamp(1.0, maxSec),
            ),
            min: 0,
            max: maxSec,
            activeColor: colors.primary,
            onChanged: (v) {
              if (v.end - v.start < 1.0 || v.end - v.start > 10.0) return;
              setState(() => _range = v);
            },
          ),
          const SizedBox(height: 8),
          Text('FPS & WIDTH', style: AppTypography.overline(context)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final f in [10, 15, 20])
                ChoiceChip(
                  label: Text('$f FPS'),
                  selected: _fps == f,
                  onSelected: (_) => setState(() => _fps = f),
                ),
              for (final w in [320, 480])
                ChoiceChip(
                  label: Text('${w}px'),
                  selected: _width == w,
                  onSelected: (_) => setState(() => _width = w),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
