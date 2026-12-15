import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/media_engine/media_job.dart';
import '../../../core/services/analytics_service.dart';
import '../../../core/services/video_editor_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radii.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/formatters.dart';
import '../../downloads/domain/download_item.dart';
import '../shared/tool_widgets.dart';

class CompressorScreen extends ConsumerStatefulWidget {
  final DownloadItem item;
  const CompressorScreen({super.key, required this.item});

  @override
  ConsumerState<CompressorScreen> createState() => _CompressorScreenState();
}

class _CompressorScreenState extends ConsumerState<CompressorScreen> {
  int _targetMb = 15;
  bool _isRunning = false;

  Future<void> _compress() async {
    final file = File(widget.item.filePath);
    if (!file.existsSync()) return;
    final inputBytes = file.lengthSync();
    final targetBytes = _targetMb * 1024 * 1024;

    if (inputBytes <= targetBytes) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'File (${Formatters.formatBytes(inputBytes)}) is already smaller than $_targetMb MB.',
          ),
        ),
      );
      return;
    }

    setState(() => _isRunning = true);
    AnalyticsService.captureEvent('tool_opened', {'tool': 'compressor'});

    final bitrate = computeVideoBitrateForTargetSize(
      durationSeconds: widget.item.durationSeconds.clamp(1, 36000),
      targetTotalBytes: targetBytes,
    );

    final job = await ref.read(mediaJobQueueProvider.notifier).enqueue(
          title: 'Compressing video...',
          kind: MediaJobKind.heavy,
          inputBytes: inputBytes,
          runner: (onProgress) async {
            onProgress(0.3);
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
      AnalyticsService.captureEvent('tool_completed', {
        'tool': 'compressor',
        'target_bitrate': bitrate,
      });
      await ExportResultSheet.show(
        context,
        outputPath: job.outputPath!,
        beforeBytes: inputBytes,
      );
    } else if (job.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Compression failed: ${job.error}')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final sizeBytes = File(widget.item.filePath).existsSync()
        ? File(widget.item.filePath).lengthSync()
        : widget.item.fileSizeBytes;

    return ToolScaffold(
      title: 'Video Compressor',
      actionLabel: 'Compress Video',
      isLoading: _isRunning,
      onAction: _compress,
      preview: Row(
        children: [
          Icon(Icons.video_file_rounded, size: 42, color: colors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.subtitle(context),
                ),
                Text(
                  'Current size: ${Formatters.formatBytes(sizeBytes)}',
                  style: AppTypography.caption(context)
                      .copyWith(color: colors.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
      controls: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('TARGET SIZE PRESETS', style: AppTypography.overline(context)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final mb in [10, 15, 25, 50])
                ChoiceChip(
                  label: Text('$mb MB'),
                  selected: _targetMb == mb,
                  onSelected: (_) => setState(() => _targetMb = mb),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: AppRadii.r14,
              border: Border.all(color: colors.outline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Custom Target: $_targetMb MB',
                  style: AppTypography.body(context)
                      .copyWith(fontWeight: FontWeight.w600),
                ),
                Slider(
                  value: _targetMb.toDouble(),
                  min: 5,
                  max: 100,
                  divisions: 19,
                  activeColor: colors.primary,
                  onChanged: (v) => setState(() => _targetMb = v.round()),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
