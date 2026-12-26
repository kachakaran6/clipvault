import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/media_source/media_source_sheet.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radii.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../tools/compressor/compressor_screen.dart';
import '../../../tools/gif_sticker/gif_sticker_screen.dart';
import '../../../tools/ringtone/ringtone_cutter_screen.dart';
import '../../../vault/presentation/vault_screen.dart';

/// Compact 2x2 Editorial Tools Shortcut grid on the Home screen.
class EditorialToolsGrid extends ConsumerWidget {
  final VoidCallback? onSeeAllTools;

  const EditorialToolsGrid({super.key, this.onSeeAllTools});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);

    final shortcuts = [
      _ShortcutSpec(
        icon: Icons.compress_rounded,
        title: 'Compressor',
        subtitle: 'Shrink video size',
        iconColor: colors.categoryVideo,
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
      _ShortcutSpec(
        icon: Icons.music_note_rounded,
        title: 'Ringtone Cutter',
        subtitle: 'Cut & preview audio',
        iconColor: colors.categoryMusic,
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
      _ShortcutSpec(
        icon: Icons.gif_box_rounded,
        title: 'GIF & Sticker',
        subtitle: 'Looping clips & WebP',
        iconColor: colors.categoryClips,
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
      _ShortcutSpec(
        icon: Icons.lock_rounded,
        title: 'Private Vault',
        subtitle: 'PIN-locked storage',
        iconColor: colors.primary,
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const VaultScreen()),
          );
        },
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Tools Shortcut',
              style: AppTypography.subtitle(context).copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (onSeeAllTools != null)
              TextButton(
                onPressed: onSeeAllTools,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  'All Tools',
                  style: AppTypography.caption(context).copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final itemWidth = (constraints.maxWidth - 10) / 2;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: shortcuts.map((spec) {
                return SizedBox(
                  width: itemWidth,
                  child: Material(
                    color: colors.surface,
                    borderRadius: AppRadii.r16,
                    child: InkWell(
                      borderRadius: AppRadii.r16,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        spec.onTap();
                      },
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          borderRadius: AppRadii.r16,
                          border: Border.all(color: colors.outline),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: colors.surfaceAlt,
                                borderRadius: AppRadii.r12,
                              ),
                              child: Icon(
                                spec.icon,
                                color: spec.iconColor,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    spec.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.caption(context)
                                        .copyWith(
                                      color: colors.textPrimary,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                  Text(
                                    spec.subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.caption(context)
                                        .copyWith(
                                      color: colors.textSecondary,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }
}

class _ShortcutSpec {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color iconColor;
  final VoidCallback onTap;

  const _ShortcutSpec({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.iconColor,
    required this.onTap,
  });
}
