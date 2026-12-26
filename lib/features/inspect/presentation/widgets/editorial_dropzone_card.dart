import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radii.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/save_orb.dart';

/// Editorial Command Center hero card featuring subtle concentric rings,
/// an embedded URL paste bar, and a fixed-Amber "Inspect & Save" CTA.
class EditorialDropzoneCard extends StatelessWidget {
  final TextEditingController urlController;
  final FocusNode focusNode;
  final SaveOrbState orbState;
  final double downloadProgress;
  final double? speedBytesPerSecond;
  final String? errorText;
  final Widget? detectedCategoryBadge;
  final VoidCallback onPaste;
  final VoidCallback onClear;
  final VoidCallback onPrimaryAction;

  const EditorialDropzoneCard({
    super.key,
    required this.urlController,
    required this.focusNode,
    required this.orbState,
    required this.downloadProgress,
    this.speedBytesPerSecond,
    this.errorText,
    this.detectedCategoryBadge,
    required this.onPaste,
    required this.onClear,
    required this.onPrimaryAction,
  });

  String _ctaLabel() {
    switch (orbState) {
      case SaveOrbState.analyzing:
        return 'Inspecting Link...';
      case SaveOrbState.downloading:
        final pct = (downloadProgress * 100).clamp(0, 100).toInt();
        final spd = speedBytesPerSecond != null && speedBytesPerSecond! > 0
            ? ' • ${Formatters.formatSpeed(speedBytesPerSecond!)}'
            : '';
        return 'Saving $pct%$spd';
      case SaveOrbState.done:
        return 'Saved! Tap to Open';
      case SaveOrbState.ready:
      case SaveOrbState.linkDetected:
        return 'Inspect & Save';
      case SaveOrbState.idle:
        return urlController.text.trim().isNotEmpty
            ? 'Inspect & Save'
            : 'Paste & Inspect';
    }
  }

  IconData _ctaIcon() {
    switch (orbState) {
      case SaveOrbState.analyzing:
        return Icons.search_rounded;
      case SaveOrbState.downloading:
        return Icons.downloading_rounded;
      case SaveOrbState.done:
        return Icons.check_circle_rounded;
      case SaveOrbState.ready:
      case SaveOrbState.linkDetected:
      case SaveOrbState.idle:
        return Icons.arrow_downward_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final isDark = AppColors.isDark(context);

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: AppRadii.r24,
        border: Border.all(
          color: errorText != null ? colors.error : colors.outline,
          width: 1.0,
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
      ),
      child: ClipRRect(
        borderRadius: AppRadii.r24,
        child: CustomPaint(
          painter: _ConcentricRingsPainter(
            ringColor: colors.primary.withValues(alpha: isDark ? 0.12 : 0.08),
            secondaryRingColor:
                colors.accent.withValues(alpha: isDark ? 0.08 : 0.06),
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top label row
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: colors.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'SMART LINK DROPZONE',
                        style: AppTypography.overline(context).copyWith(
                          color: colors.textSecondary,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ),
                    if (detectedCategoryBadge != null) ?detectedCategoryBadge,
                  ],
                ),
                const SizedBox(height: 14),

                // Embedded URL input bar
                Container(
                  constraints: const BoxConstraints(minHeight: 54),
                  decoration: BoxDecoration(
                    color: colors.surfaceAlt,
                    borderRadius: AppRadii.r16,
                    border: Border.all(
                      color: errorText != null ? colors.error : colors.outline,
                      width: 1.0,
                    ),
                  ),
                  padding: const EdgeInsets.only(left: 14, right: 6),
                  child: Row(
                    children: [
                      Icon(Icons.link_rounded, color: colors.primary, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: urlController,
                          focusNode: focusNode,
                          style: AppTypography.body(context),
                          decoration: InputDecoration(
                            filled: false,
                            fillColor: Colors.transparent,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            errorBorder: InputBorder.none,
                            focusedErrorBorder: InputBorder.none,
                            isDense: true,
                            contentPadding:
                                const EdgeInsets.symmetric(vertical: 12),
                            hintText: 'Paste a video, clip, or music link...',
                            hintStyle: AppTypography.body(
                              context,
                              color: colors.textTertiary,
                            ),
                          ),
                          onSubmitted: (_) => onPrimaryAction(),
                        ),
                      ),
                      if (urlController.text.isNotEmpty)
                        IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 20),
                          color: colors.textSecondary,
                          tooltip: 'Clear',
                          onPressed: onClear,
                        )
                      else
                        Material(
                          color: colors.primaryContainer,
                          borderRadius: AppRadii.r12,
                          child: InkWell(
                            onTap: onPaste,
                            borderRadius: AppRadii.r12,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 9,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.content_paste_rounded,
                                    size: 16,
                                    color: colors.primary,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    'Paste',
                                    style: AppTypography.caption(context)
                                        .copyWith(
                                      color: colors.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                if (errorText != null && errorText!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        size: 16,
                        color: colors.error,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          errorText!,
                          style: AppTypography.caption(context).copyWith(
                            color: colors.error,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],

                const SizedBox(height: 16),

                // Primary Fixed-Amber CTA button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: orbState == SaveOrbState.analyzing
                        ? null
                        : onPrimaryAction,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.accent,
                      foregroundColor: colors.onAccent,
                      disabledBackgroundColor:
                          colors.accent.withValues(alpha: 0.65),
                      disabledForegroundColor: colors.onAccent,
                      minimumSize: const Size(double.infinity, 52),
                      shape: const RoundedRectangleBorder(
                        borderRadius: AppRadii.r16,
                      ),
                      elevation: 0,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (orbState == SaveOrbState.analyzing)
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: colors.onAccent,
                            ),
                          )
                        else
                          Icon(_ctaIcon(), size: 20),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            _ctaLabel(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                if (orbState == SaveOrbState.downloading) ...[
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: AppRadii.rPill,
                    child: LinearProgressIndicator(
                      value: downloadProgress.clamp(0.0, 1.0),
                      minHeight: 6,
                      backgroundColor: colors.surfaceAlt,
                      color: colors.primary,
                    ),
                  ),
                ],

                const SizedBox(height: 14),

                // Ready format capability badges
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  alignment: WrapAlignment.center,
                  children: [
                    _FormatPill(
                      icon: Icons.hd_rounded,
                      label: '4K & HD Video',
                      color: colors.categoryVideo,
                    ),
                    _FormatPill(
                      icon: Icons.bolt_rounded,
                      label: 'Original Clips',
                      color: colors.categoryClips,
                    ),
                    _FormatPill(
                      icon: Icons.graphic_eq_rounded,
                      label: 'Hi-Res Audio',
                      color: colors.categoryMusic,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FormatPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _FormatPill({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: AppRadii.rPill,
        border: Border.all(color: colors.outline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: AppTypography.caption(context).copyWith(
              color: colors.textSecondary,
              fontWeight: FontWeight.w600,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}

class _ConcentricRingsPainter extends CustomPainter {
  final Color ringColor;
  final Color secondaryRingColor;

  _ConcentricRingsPainter({
    required this.ringColor,
    required this.secondaryRingColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.88, size.height * 0.16);
    final p1 = Paint()
      ..color = ringColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final p2 = Paint()
      ..color = secondaryRingColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    canvas.drawCircle(center, 44, p1);
    canvas.drawCircle(center, 78, p2);
    canvas.drawCircle(center, 114, p1);
  }

  @override
  bool shouldRepaint(covariant _ConcentricRingsPainter oldDelegate) {
    return oldDelegate.ringColor != ringColor ||
        oldDelegate.secondaryRingColor != secondaryRingColor;
  }
}
