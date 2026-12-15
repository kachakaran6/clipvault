import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/media_engine/media_job.dart';
import '../../../core/media_source/media_source_sheet.dart';
import '../../../core/services/analytics_service.dart';
import '../../../core/services/video_editor_service.dart';
import '../../../core/storage/history_repository.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../downloads/domain/download_item.dart';
import '../shared/tool_widgets.dart';

class MergeClipsScreen extends ConsumerStatefulWidget {
  final List<DownloadItem>? initialItems;
  const MergeClipsScreen({super.key, this.initialItems});

  @override
  ConsumerState<MergeClipsScreen> createState() => _MergeClipsScreenState();
}

class _MergeClipsScreenState extends ConsumerState<MergeClipsScreen> {
  late List<DownloadItem> _selected;
  bool _isRunning = false;

  @override
  void initState() {
    super.initState();
    _selected = [...(widget.initialItems ?? const [])];
  }

  Future<void> _addClip() async {
    final item = await MediaSourceSheet.pickFile(
      context,
      ref,
      title: 'Add Video Clip',
      filter: MediaToolFilter.video,
      toolName: 'merge',
    );
    if (item != null && mounted) {
      setState(() => _selected.add(item));
    }
  }

  Future<void> _merge() async {
    if (_selected.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pick at least 2 clips to merge.')),
      );
      return;
    }

    setState(() => _isRunning = true);
    AnalyticsService.captureEvent('tool_opened', {'tool': 'merge'});
    final paths = _selected.map((e) => e.filePath).toList();
    final job = await ref.read(mediaJobQueueProvider.notifier).enqueue(
          title: 'Merging ${_selected.length} clips...',
          kind: MediaJobKind.heavy,
          runner: (onProgress) async {
            onProgress(0.3);
            final out = await VideoEditorService().mergeVideos(inputPaths: paths);
            onProgress(1.0);
            return out;
          },
        );
    if (!mounted) return;
    setState(() => _isRunning = false);
    if (job.status == MediaJobStatus.completed && job.outputPath != null) {
      AnalyticsService.captureEvent('tool_completed', {'tool': 'merge'});
      await ExportResultSheet.show(context, outputPath: job.outputPath!);
    } else if (job.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Merge failed: ${job.error}')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final availableCount = ref
        .read(historyRepositoryProvider)
        .getHistory()
        .where((i) =>
            i.status == DownloadStatus.completed &&
            File(i.filePath).existsSync())
        .length;

    return ToolScaffold(
      title: 'Merge Clips',
      actionLabel: 'Merge ${_selected.length} Clips',
      isLoading: _isRunning,
      onAction: _merge,
      preview: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${_selected.length} clips selected ($availableCount in Library)',
                style: AppTypography.caption(context)
                    .copyWith(color: colors.textSecondary),
              ),
              TextButton.icon(
                onPressed: _addClip,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add Clip'),
              ),
            ],
          ),
          if (_selected.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Text('Tap "Add Clip" to pick 2 or more videos.'),
            )
          else
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _selected.length,
              onReorder: (oldIdx, newIdx) {
                setState(() {
                  if (newIdx > oldIdx) newIdx--;
                  final item = _selected.removeAt(oldIdx);
                  _selected.insert(newIdx, item);
                });
              },
              itemBuilder: (ctx, i) {
                final item = _selected[i];
                return ListTile(
                  key: ValueKey('${item.id}_$i'),
                  leading: const Icon(Icons.drag_handle_rounded),
                  title: Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => setState(() => _selected.removeAt(i)),
                  ),
                );
              },
            ),
        ],
      ),
      controls: const SizedBox.shrink(),
    );
  }
}
