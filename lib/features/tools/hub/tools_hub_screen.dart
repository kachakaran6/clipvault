import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/media_source/media_source_sheet.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radii.dart';
import '../../../core/theme/app_typography.dart';
import '../../batch/presentation/batch_queue_screen.dart';
import '../../vault/presentation/vault_screen.dart';
import '../compressor/compressor_screen.dart';
import '../crop/crop_resize_screen.dart';
import '../gif_sticker/gif_sticker_screen.dart';
import '../merge/merge_clips_screen.dart';
import '../ringtone/ringtone_cutter_screen.dart';

class ToolsHubScreen extends ConsumerWidget {
  final bool isEmbedded;

  const ToolsHubScreen({super.key, this.isEmbedded = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);

    final tools = [
      _ToolSpec(
        icon: Icons.compress_rounded,
        title: 'Compressor',
        subtitle: 'Shrink video size for sharing',
        tint: colors.categoryVideo,
        onTap: () async {
          final item = await MediaSourceSheet.pickFile(
            context,
            ref,
            title: 'Pick Video to Compress',
            filter: MediaToolFilter.video,
            toolName: 'compressor',
          );
          if (item != null && context.mounted) {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => CompressorScreen(item: item)),
            );
          }
        },
      ),
      _ToolSpec(
        icon: Icons.gif_box_rounded,
        title: 'GIF & Sticker',
        subtitle: 'Create looping GIFs & stickers',
        tint: colors.categoryClips,
        onTap: () async {
          final item = await MediaSourceSheet.pickFile(
            context,
            ref,
            title: 'Pick Video for GIF / Sticker',
            filter: MediaToolFilter.gifSticker,
            toolName: 'gif_sticker',
          );
          if (item != null && context.mounted) {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => GifStickerScreen(item: item)),
            );
          }
        },
      ),
      _ToolSpec(
        icon: Icons.music_note_rounded,
        title: 'Ringtone Cutter',
        subtitle: 'Cut & set custom ringtones',
        tint: colors.categoryMusic,
        onTap: () async {
          final item = await MediaSourceSheet.pickFile(
            context,
            ref,
            title: 'Pick Audio or Video',
            filter: MediaToolFilter.audioOrVideo,
            toolName: 'ringtone',
          );
          if (item != null && context.mounted) {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => RingtoneCutterScreen(item: item),
              ),
            );
          }
        },
      ),
      _ToolSpec(
        icon: Icons.merge_type_rounded,
        title: 'Merge Clips',
        subtitle: 'Combine multiple videos into one',
        tint: colors.primary,
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const MergeClipsScreen()),
          );
        },
      ),
      _ToolSpec(
        icon: Icons.crop_rounded,
        title: 'Crop & Resize',
        subtitle: '9:16, 1:1, 4:5, 16:9 presets',
        tint: colors.categoryStatus,
        onTap: () async {
          final item = await MediaSourceSheet.pickFile(
            context,
            ref,
            title: 'Pick Video or Image to Crop',
            filter: MediaToolFilter.videoOrImage,
            toolName: 'crop',
          );
          if (item != null && context.mounted) {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => CropResizeScreen(item: item)),
            );
          }
        },
      ),
      _ToolSpec(
        icon: Icons.lock_rounded,
        title: 'Private Vault',
        subtitle: 'PIN-locked encrypted storage',
        tint: colors.primary,
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const VaultScreen()),
          );
        },
      ),
      _ToolSpec(
        icon: Icons.playlist_play_rounded,
        title: 'Batch Queue',
        subtitle: 'Download many links at once',
        tint: colors.primary,
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const BatchQueueScreen()),
          );
        },
      ),
    ];

    return Scaffold(
      appBar: isEmbedded
          ? null
          : AppBar(title: Text('Tools', style: AppTypography.title(context))),
      body: SafeArea(
        top: !isEmbedded,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
          children: [
            Text('Tools', style: AppTypography.title(context)),
            const SizedBox(height: 4),
            Text(
              'Edit, shrink and share your saves',
              style: AppTypography.body(context)
                  .copyWith(color: colors.textSecondary),
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (ctx, constraints) {
                final cardWidth = (constraints.maxWidth - 12) / 2;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final tool in tools)
                      SizedBox(
                        width: cardWidth,
                        child: _ToolCard(spec: tool),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ToolSpec {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color tint;
  final VoidCallback onTap;

  const _ToolSpec({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.tint,
    required this.onTap,
  });
}

class _ToolCard extends StatelessWidget {
  final _ToolSpec spec;
  const _ToolCard({required this.spec});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return InkWell(
      onTap: spec.onTap,
      borderRadius: AppRadii.r20,
      child: Container(
        constraints: const BoxConstraints(minHeight: 132),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: AppRadii.r20,
          border: Border.all(color: colors.outline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.surfaceAlt,
                borderRadius: AppRadii.r12,
              ),
              child: Icon(spec.icon, color: spec.tint, size: 24),
            ),
            const SizedBox(height: 14),
            Text(
              spec.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.subtitle(context)
                  .copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            Text(
              spec.subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.caption(context)
                  .copyWith(color: colors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
