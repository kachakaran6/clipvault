import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../domain/download_item.dart';
import 'download_controller.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/ads/widgets/banner_ad_widget.dart';
import '../../../core/services/video_editor_service.dart';
import '../../../core/utils/media_launcher.dart';
import '../../editor/presentation/video_trim_screen.dart';
import '../../../core/services/media_export_service.dart';
import '../../../core/ads/widgets/native_ad_card.dart';

class DownloadDetailScreen extends ConsumerWidget {
  final DownloadItem? item;
  const DownloadDetailScreen({super.key, this.item});

  static void show(BuildContext context, [DownloadItem? item]) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => DownloadDetailScreen(item: item)),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final downloadState = ref.watch(downloadControllerProvider);
    final item = this.item ?? downloadState.item;
    final progress = downloadState.progress;

    if (item == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Download Status')),
        body: const Center(child: Text('No active download.')),
      );
    }

    final isDone = downloadState.isCompleted;
    final isDownloading = downloadState.isDownloading;
    final hasError = downloadState.errorMessage != null && !isDownloading;
    final colors = AppColors.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Download Status'),
        actions: [
          if (isDone)
            IconButton(
              icon: const Icon(Icons.share_outlined),
              tooltip: 'Share',
              onPressed: () {
                MediaLauncher.shareFiles([item.filePath], text: item.title);
              },
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Media Header Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: colors.outline),
                  boxShadow: [
                    BoxShadow(
                      color: Theme.of(context).brightness == Brightness.dark
                          ? Colors.black.withValues(alpha: 0.25)
                          : colors.primary.withValues(alpha: 0.05),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    // Thumbnail
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        width: 100,
                        height: 65,
                        child: item.thumbnailUrl.isNotEmpty
                            ? CachedNetworkImage(
                                imageUrl: item.thumbnailUrl,
                                fit: BoxFit.cover,
                                errorWidget: (_, _, _) => Container(
                                  color: colors.surfaceAlt,
                                  child: Icon(Icons.movie_outlined, color: colors.primary),
                                ),
                              )
                            : Container(
                                color: colors.surfaceAlt,
                                child: Icon(Icons.movie_outlined, color: colors.primary),
                              ),
                      ),
                    ),
                    const SizedBox(width: 14),

                    // Title, Author, and Quality badge
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: colors.textPrimary,
                              height: 1.3,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: colors.primary.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    item.qualityLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: colors.primary,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  item.author,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: colors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // ─── Prominent Top Native Ad (Visible across all states) ───────
              const NativeAdCard(height: 260),

              const SizedBox(height: 24),

              // Progress Section
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                    children: [
                      // Status Icon / Visual
                      if (isDownloading)
                        Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: colors.primaryContainer,
                          ),
                          child: Icon(
                            Icons.arrow_downward_rounded,
                            size: 36,
                            color: colors.primary,
                          ),
                        )
                      else if (isDone)
                        Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: colors.success.withValues(alpha: 0.15),
                          ),
                          child: Icon(
                            Icons.check_rounded,
                            size: 40,
                            color: colors.success,
                          ),
                        )
                      else
                        Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: colors.error.withValues(alpha: 0.15),
                          ),
                          child: Icon(
                            Icons.error_outline_rounded,
                            size: 38,
                            color: colors.error,
                          ),
                        ),

                      const SizedBox(height: 24),

                      // Stage Title — neutral, no brand name
                      Text(
                        isDone
                            ? 'Ready for Offline Use'
                            : (hasError
                                ? 'Download Failed'
                                : (progress?.stage ?? 'Preparing...')),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),

                      // Percentage or Error message
                      if (isDownloading && progress != null) ...[
                        Text(
                          '${(progress.progress * 100).toStringAsFixed(1)}%',
                          style: TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.w900,
                            color: colors.primary,
                            letterSpacing: -1,
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Progress Bar
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: LinearProgressIndicator(
                            value: progress.progress,
                            minHeight: 10,
                            backgroundColor: colors.surfaceAlt,
                            valueColor: AlwaysStoppedAnimation(colors.primary),
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Metrics Grid: Downloaded/Total, Speed, ETA
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                          decoration: BoxDecoration(
                            color: colors.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: colors.outline),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              _buildMetric(
                                context,
                                'Downloaded',
                                '${Formatters.formatBytes(progress.downloadedBytes)} / ${Formatters.formatBytes(progress.totalBytes)}',
                              ),
                              _buildMetric(
                                context,
                                'Speed',
                                Formatters.formatSpeed(progress.speedBytesPerSecond),
                              ),
                              _buildMetric(
                                context,
                                'ETA',
                                Formatters.formatEta(progress.etaSeconds),
                              ),
                            ],
                          ),
                        ),
                      ] else if (hasError) ...[
                        Text(
                          downloadState.errorMessage ?? 'An error occurred during download.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            color: colors.error,
                          ),
                        ),
                      ] else if (isDone) ...[
                        Text(
                          'Saved: ${Formatters.formatBytes(item.fileSizeBytes)}',
                          style: TextStyle(
                            fontSize: 14,
                            color: colors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: colors.success.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: colors.success.withValues(alpha: 0.35)),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                item.isImage ? Icons.photo_library_rounded : Icons.folder_special_rounded,
                                size: 20,
                                color: colors.success,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  item.isImage
                                      ? 'Saved to Gallery & Downloads folder. Visible in your Photos & File Manager.'
                                      : (item.isAudio
                                          ? 'Saved to Internal Storage (Download & Music). Visible in your Music & File Manager.'
                                          : 'Saved to Internal Storage (Download & Movies). Visible in your File Manager & Gallery.'),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: colors.success,
                                    height: 1.3,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

              const SizedBox(height: 20),

              // Bottom Actions
              if (isDownloading)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.error,
                    side: BorderSide(color: colors.error),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  icon: const Icon(Icons.close_rounded, size: 18),
                  label: const Text('Cancel Download'),
                  onPressed: () {
                    ref.read(downloadControllerProvider.notifier).cancelDownload();
                  },
                )
              else if (isDone)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: 50,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: colors.primary,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: Icon(
                          item.isImage
                              ? Icons.image_rounded
                              : (item.isAudio ? Icons.audiotrack_rounded : Icons.play_circle_fill_rounded),
                          size: 20,
                        ),
                        label: Text(
                          item.isImage
                              ? 'View Photo'
                              : (item.isAudio ? 'Play Audio' : 'Play Video'),
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                        ),
                        onPressed: () {
                          MediaLauncher.openMedia(context, item.filePath, title: item.title);
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.folder_open_rounded, size: 18, color: Color(0xFF10B981)),
                            label: const Text('Open in Files'),
                            onPressed: () async {
                              final messenger = ScaffoldMessenger.of(context);
                              final opened = await MediaExportService.openInFileManager(item.filePath);
                              if (!opened) {
                                messenger.showSnackBar(
                                  const SnackBar(
                                    content: Text('Saved in: Internal Storage > Download'),
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.share_outlined, size: 18),
                            label: const Text('Share'),
                            onPressed: () {
                              ref.read(downloadControllerProvider.notifier).shareFile(item.filePath, item.title);
                            },
                          ),
                        ),
                      ],
                    ),
                    if (!item.filePath.toLowerCase().endsWith('.mp3') &&
                        !item.filePath.toLowerCase().endsWith('.m4a') &&
                        !item.filePath.toLowerCase().endsWith('.wav')) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              icon: const Icon(Icons.content_cut_rounded, size: 18),
                              label: const Text('Trim Video'),
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => VideoTrimScreen(
                                      filePath: item.filePath,
                                      title: item.title,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: OutlinedButton.icon(
                              icon: const Icon(Icons.audiotrack_rounded, size: 18),
                              label: const Text('Extract Audio'),
                              onPressed: () async {
                                final messenger = ScaffoldMessenger.of(context);
                                messenger.showSnackBar(
                                  const SnackBar(content: Text('Extracting audio...')),
                                );
                                try {
                                  final outPath = await VideoEditorService()
                                      .extractAudio(inputPath: item.filePath);
                                  if (!context.mounted) return;
                                  messenger.showSnackBar(
                                    SnackBar(
                                      content: const Text('Audio extracted!'),
                                      action: SnackBarAction(
                                        label: 'Open',
                                        onPressed: () => MediaLauncher.openFile(outPath),
                                      ),
                                    ),
                                  );
                                } catch (e) {
                                  if (!context.mounted) return;
                                  messenger.showSnackBar(
                                    SnackBar(content: Text('Extract failed: $e')),
                                  );
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.speed_rounded, size: 18),
                        label: const Text('Change Speed (0.5x / 1.5x / 2x)'),
                        onPressed: () async {
                          final speed = await showModalBottomSheet<double>(
                            context: context,
                            builder: (ctx) => SafeArea(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const ListTile(
                                    title: Text('Select Playback Speed'),
                                  ),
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
                          if (speed == null || !context.mounted) return;
                          final messenger = ScaffoldMessenger.of(context);
                          messenger.showSnackBar(
                            SnackBar(content: Text('Applying ${speed}x speed...')),
                          );
                          try {
                            final outPath = await VideoEditorService().changeSpeed(
                              inputPath: item.filePath,
                              speed: speed,
                            );
                            if (!context.mounted) return;
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text('Saved ${speed}x video!'),
                                action: SnackBarAction(
                                  label: 'Open',
                                  onPressed: () => MediaLauncher.openFile(outPath),
                                ),
                              ),
                            );
                          } catch (e) {
                            if (!context.mounted) return;
                            messenger.showSnackBar(
                              SnackBar(content: Text('Speed change failed: $e')),
                            );
                          }
                        },
                      ),
                    ],
                  ],
                )
              else
                ElevatedButton.icon(
                  icon: const Icon(Icons.arrow_back_rounded),
                  label: const Text('Back to Home'),
                  onPressed: () {
                    Navigator.of(context).pop();
                  },
                ),
              const SizedBox(height: 16),
              const BannerAdWidget(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMetric(BuildContext context, String label, String value) {
    final colors = AppColors.of(context);
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: colors.textTertiary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: colors.textPrimary,
          ),
        ),
      ],
    );
  }
}
