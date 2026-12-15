import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';

import '../../../core/media_engine/media_job.dart';
import '../../../core/share/share_intent_service.dart';
import '../../../core/storage/history_repository.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radii.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_button.dart';
import '../../downloads/domain/download_item.dart';

class ToolScaffold extends StatelessWidget {
  final String title;
  final Widget preview;
  final Widget controls;
  final String actionLabel;
  final VoidCallback? onAction;
  final bool isLoading;

  const ToolScaffold({
    super.key,
    required this.title,
    required this.preview,
    required this.controls,
    required this.actionLabel,
    this.onAction,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: AppRadii.r16,
                      border: Border.all(color: colors.outline),
                    ),
                    padding: const EdgeInsets.all(12),
                    child: preview,
                  ),
                  const SizedBox(height: 16),
                  controls,
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              decoration: BoxDecoration(
                color: colors.surface,
                border: Border(top: BorderSide(color: colors.outline)),
              ),
              child: AppButton(
                label: actionLabel,
                isFullWidth: true,
                isLoading: isLoading,
                onPressed: isLoading ? null : onAction,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ProcessingSheet extends ConsumerWidget {
  final String jobId;
  final String title;

  const ProcessingSheet({
    super.key,
    required this.jobId,
    required this.title,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final jobs = ref.watch(mediaJobQueueProvider);
    final job = jobs.firstWhere(
      (j) => j.id == jobId,
      orElse: () => MediaJob(
        id: jobId,
        title: title,
        kind: MediaJobKind.heavy,
        status: MediaJobStatus.running,
      ),
    );

    final pct = (job.progress * 100).round();

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 64,
              height: 64,
              child: CircularProgressIndicator(
                value: job.progress > 0 ? job.progress : null,
                strokeWidth: 5,
                color: colors.primary,
              ),
            ),
            const SizedBox(height: 16),
            Text(title, style: AppTypography.title(context)),
            const SizedBox(height: 6),
            Text(
              '$pct% complete',
              style: AppTypography.body(context)
                  .copyWith(color: colors.textSecondary),
            ),
            const SizedBox(height: 20),
            OutlinedButton(
              onPressed: () {
                ref.read(mediaJobQueueProvider.notifier).cancelJob(jobId);
                Navigator.of(context).pop();
              },
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    );
  }
}

class ExportResultSheet extends StatelessWidget {
  final String outputPath;
  final int? beforeBytes;
  final int? afterBytes;
  final VoidCallback? onSaveToVault;

  const ExportResultSheet({
    super.key,
    required this.outputPath,
    this.beforeBytes,
    this.afterBytes,
    this.onSaveToVault,
  });

  static Future<void> show(
    BuildContext context, {
    required String outputPath,
    int? beforeBytes,
    int? afterBytes,
    VoidCallback? onSaveToVault,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ExportResultSheet(
        outputPath: outputPath,
        beforeBytes: beforeBytes,
        afterBytes: afterBytes,
        onSaveToVault: onSaveToVault,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final actualAfter = afterBytes ??
        (File(outputPath).existsSync() ? File(outputPath).lengthSync() : null);

    String sizeSummary = 'Saved successfully';
    if (beforeBytes != null && actualAfter != null && beforeBytes! > 0) {
      final savedPct =
          (((beforeBytes! - actualAfter) / beforeBytes!) * 100).round();
      sizeSummary =
          '${Formatters.formatBytes(beforeBytes!)} → ${Formatters.formatBytes(actualAfter)}'
          '${savedPct > 0 ? ' ($savedPct% smaller)' : ''}';
    } else if (actualAfter != null) {
      sizeSummary = 'Size: ${Formatters.formatBytes(actualAfter)}';
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.check_circle_rounded,
                    color: colors.success, size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Export Ready', style: AppTypography.title(context)),
                      Text(
                        sizeSummary,
                        style: AppTypography.caption(context)
                            .copyWith(color: colors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: 'Open',
                    icon: Icons.play_arrow_rounded,
                    onPressed: () => OpenFilex.open(outputPath),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppButton(
                    label: 'Share',
                    icon: Icons.share_rounded,
                    variant: AppButtonVariant.secondary,
                    onPressed: () => ShareIntentService.shareFile(outputPath),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        ShareIntentService.shareToStatus(outputPath),
                    icon: const Icon(Icons.bolt_rounded, size: 18),
                    label: const Text('Share to Status'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        ShareIntentService.shareToStories(outputPath),
                    icon: const Icon(Icons.auto_stories_rounded, size: 18),
                    label: const Text('Share to Stories'),
                  ),
                ),
              ],
            ),
            if (onSaveToVault != null) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: onSaveToVault,
                icon: const Icon(Icons.lock_rounded, size: 18),
                label: const Text('Save to Vault'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class LibraryFilePickerSheet {
  static Future<DownloadItem?> pickFile(
    BuildContext context,
    WidgetRef ref, {
    required String title,
    bool videoOnly = false,
    bool audioOnly = false,
  }) async {
    final all = ref.read(historyRepositoryProvider).getHistory();
    final filtered = all.where((item) {
      if (item.status != DownloadStatus.completed) return false;
      if (!File(item.filePath).existsSync()) return false;
      final lower = item.filePath.toLowerCase();
      final isAudio = lower.endsWith('.mp3') ||
          lower.endsWith('.m4a') ||
          lower.endsWith('.wav');
      final isImage = lower.endsWith('.jpg') ||
          lower.endsWith('.png') ||
          lower.endsWith('.webp');
      if (videoOnly) return !isAudio && !isImage;
      if (audioOnly) return isAudio;
      return !isImage;
    }).toList();

    if (filtered.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No compatible files in Library yet.')),
        );
      }
      return null;
    }

    String query = '';
    return showModalBottomSheet<DownloadItem>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final visible = filtered
              .where((i) =>
                  query.isEmpty ||
                  i.title.toLowerCase().contains(query.toLowerCase()))
              .toList();
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: AppTypography.title(ctx)),
                  const SizedBox(height: 10),
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search Library...',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                    onChanged: (v) => setModalState(() => query = v),
                  ),
                  const SizedBox(height: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 360),
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: visible.length,
                      itemBuilder: (_, idx) {
                        final item = visible[idx];
                        return ListTile(
                          leading: const Icon(Icons.perm_media_rounded),
                          title: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            '${item.qualityLabel} • ${Formatters.formatBytes(item.fileSizeBytes)}',
                          ),
                          onTap: () => Navigator.pop(ctx, item),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
