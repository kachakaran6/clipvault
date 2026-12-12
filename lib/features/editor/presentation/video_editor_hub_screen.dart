import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';

import '../../../core/services/video_editor_service.dart';
import '../../../core/storage/history_repository.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radii.dart';
import '../../../core/theme/app_typography.dart';
import '../../downloads/domain/download_item.dart';
import 'video_trim_screen.dart';

class VideoEditorHubScreen extends ConsumerStatefulWidget {
  const VideoEditorHubScreen({super.key});

  @override
  ConsumerState<VideoEditorHubScreen> createState() =>
      _VideoEditorHubScreenState();
}

class _VideoEditorHubScreenState extends ConsumerState<VideoEditorHubScreen> {
  final VideoEditorService _editorService = VideoEditorService();
  bool _isProcessing = false;

  List<DownloadItem> _getCompletedVideos() {
    final items = ref.read(historyRepositoryProvider).getHistory();
    return items.where((item) {
      if (item.status != DownloadStatus.completed) return false;
      final lower = item.filePath.toLowerCase();
      return !lower.endsWith('.mp3') &&
          !lower.endsWith('.m4a') &&
          !lower.endsWith('.wav') &&
          !lower.endsWith('.jpg') &&
          !lower.endsWith('.png') &&
          File(item.filePath).existsSync();
    }).toList();
  }

  Future<void> _pickVideoAndRun(
    String actionTitle,
    Future<void> Function(DownloadItem item) onPicked,
  ) async {
    final videos = _getCompletedVideos();
    if (videos.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Download a video first to edit it.'),
        ),
      );
      return;
    }

    final picked = await showModalBottomSheet<DownloadItem>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Select Video for $actionTitle',
                style: AppTypography.title(ctx),
              ),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: videos.length,
                itemBuilder: (_, i) {
                  final v = videos[i];
                  return ListTile(
                    leading: const Icon(Icons.video_file_rounded),
                    title: Text(
                      v.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(v.qualityLabel),
                    onTap: () => Navigator.pop(ctx, v),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );

    if (picked != null && mounted) {
      await onPicked(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Video Editor'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_isProcessing) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: 16),
            ],
            _EditorToolCard(
              icon: Icons.content_cut_rounded,
              title: 'Trim & Cut',
              subtitle: 'Cut unwanted start or end parts losslessly',
              color: colors.primary,
              onTap: () => _pickVideoAndRun('Trim & Cut', (item) async {
                await Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => VideoTrimScreen(
                      filePath: item.filePath,
                      title: item.title,
                    ),
                  ),
                );
              }),
            ),
            const SizedBox(height: 12),
            _EditorToolCard(
              icon: Icons.audiotrack_rounded,
              title: 'Extract Audio (M4A)',
              subtitle: 'Save the audio track from any downloaded video',
              color: colors.primary,
              onTap: () => _pickVideoAndRun('Extract Audio', (item) async {
                setState(() => _isProcessing = true);
                try {
                  final out = await _editorService.extractAudio(
                    inputPath: item.filePath,
                  );
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: const Text('Audio extracted!'),
                      action: SnackBarAction(
                        label: 'Open',
                        onPressed: () => OpenFilex.open(out),
                      ),
                    ),
                  );
                } catch (e) {
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Extract failed: $e')),
                  );
                } finally {
                  if (mounted) setState(() => _isProcessing = false);
                }
              }),
            ),
            const SizedBox(height: 12),
            _EditorToolCard(
              icon: Icons.speed_rounded,
              title: 'Speed Control',
              subtitle: 'Slow motion (0.5x) or fast forward (1.5x, 2x)',
              color: colors.primary,
              onTap: () => _pickVideoAndRun('Speed Control', (item) async {
                final speed = await showModalBottomSheet<double>(
                  context: context,
                  builder: (ctx) => SafeArea(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const ListTile(title: Text('Select Playback Speed')),
                        for (final s in [0.5, 1.25, 1.5, 2.0])
                          ListTile(
                            leading: const Icon(Icons.speed_rounded),
                            title: Text('${s}x'),
                            onTap: () => Navigator.pop(ctx, s),
                          ),
                      ],
                    ),
                  ),
                );
                if (speed == null || !mounted) return;
                setState(() => _isProcessing = true);
                try {
                  final out = await _editorService.changeSpeed(
                    inputPath: item.filePath,
                    speed: speed,
                  );
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Saved ${speed}x video!'),
                      action: SnackBarAction(
                        label: 'Open',
                        onPressed: () => OpenFilex.open(out),
                      ),
                    ),
                  );
                } catch (e) {
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Speed change failed: $e')),
                  );
                } finally {
                  if (mounted) setState(() => _isProcessing = false);
                }
              }),
            ),
          ],
        ),
      ),
    );
  }
}

class _EditorToolCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  const _EditorToolCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadii.r16,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: AppRadii.r16,
          border: Border.all(color: colors.outline),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: AppRadii.r12,
              ),
              child: Icon(icon, color: color, size: 26),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.body(context)
                        .copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: AppTypography.caption(context)
                        .copyWith(color: colors.textSecondary),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: colors.textSecondary),
          ],
        ),
      ),
    );
  }
}
