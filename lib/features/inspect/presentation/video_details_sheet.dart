import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../core/compliance/content_authorization.dart';
import '../../../core/storage/preferences_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radii.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/category_badge.dart';
import '../../compliance/presentation/authorization_selector_sheet.dart';
import '../../compliance/presentation/policy_consent_dialog.dart';
import '../../downloads/presentation/download_controller.dart';
import '../data/video_inspector.dart';
import '../../../core/ads/widgets/rewarded_zen_boost.dart';
import '../../../core/ads/interstitial_manager.dart';

/// Modal Preview Sheet (draggable) for Media Downloader.
///
/// Features:
/// - Draggable modal sheet with 28dp top radius
/// - Large thumbnail with 14dp rounded corners
/// - Soft gradient header derived from category color
/// - 2-line title wrap, duration, author
/// - Format toggle (Video / Audio)
/// - Quality selector segmented chips (360p, 480p, 720p, 1080p, Audio only + size)
/// - Amber full-width "Save" button with estimated size
/// - Secondary "Add to queue" action
class VideoDetailsSheet extends ConsumerStatefulWidget {
  final VideoInspectionResult video;

  const VideoDetailsSheet({super.key, required this.video});

  static Future<void> show(BuildContext context, VideoInspectionResult video) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => VideoDetailsSheet(video: video),
      ),
    );
  }

  @override
  ConsumerState<VideoDetailsSheet> createState() => _VideoDetailsSheetState();
}

class _VideoDetailsSheetState extends ConsumerState<VideoDetailsSheet> {
  late StreamOption _selectedOption;
  late ContentAuthorizationType _authorizationType;
  bool _isAudioMode = false;
  bool _clipEnabled = false;
  RangeValues _clipRange = const RangeValues(0, 1);

  @override
  void initState() {
    super.initState();
    _isAudioMode = widget.video.isSpotify;

    final initialList = _getFilteredOptions(_isAudioMode);
    _selectedOption = initialList.firstWhere(
      (o) => o.isRecommended,
      orElse: () => initialList.isNotEmpty ? initialList.first : widget.video.options.first,
    );

    final lastAuth = ref.read(preferencesServiceProvider).lastAuthorizationType;
    _authorizationType = ContentAuthorizationType.fromId(lastAuth);

    final totalMs = widget.video.duration.inMilliseconds;
    if (totalMs > 2000) {
      _clipRange = RangeValues(0, totalMs.toDouble());
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(interstitialManagerProvider).setModalOrSheetOpen(true);
    });
  }

  @override
  void dispose() {
    ref.read(interstitialManagerProvider).setModalOrSheetOpen(false);
    super.dispose();
  }

  bool get _hasAudioAvailable {
    return widget.video.options.any((o) => o.isAudioOnly || o.hasAudio);
  }

  List<StreamOption> _getFilteredOptions(bool audioOnly) {
    if (audioOnly) {
      final audios = widget.video.options.where((o) => o.isAudioOnly).toList();
      if (audios.isNotEmpty) return audios;

      // Fallback: derive audio options from any stream with audio
      final withAudio = widget.video.options
          .where((o) => o.hasAudio && !o.label.toLowerCase().contains('photo'))
          .toList();
      if (withAudio.isNotEmpty) {
        final base = withAudio.first;
        final estSize = base.fileSizeBytes != null ? (base.fileSizeBytes! * 0.25).round() : null;
        return [
          StreamOption(
            id: '${base.id}_audio_m4a',
            label: 'Audio (M4A High Quality)',
            container: 'm4a',
            hasAudio: true,
            fileSizeBytes: estSize,
            isRecommended: true,
            isAudioOnly: true,
            directUrl: base.directUrl,
            streamInfo: base.streamInfo,
            audioStreamInfo: base.audioStreamInfo,
          ),
          StreamOption(
            id: '${base.id}_audio_mp3',
            label: 'Audio (Original M4A / AAC)',
            container: 'm4a',
            hasAudio: true,
            fileSizeBytes: estSize,
            isRecommended: false,
            isAudioOnly: true,
            directUrl: base.directUrl,
            streamInfo: base.streamInfo,
            audioStreamInfo: base.audioStreamInfo,
          ),
        ];
      }
      return const [];
    } else {
      return widget.video.options.where((o) => !o.isAudioOnly).toList();
    }
  }

  MediaCategory _getCategory() {
    if (widget.video.isSpotify) return MediaCategory.music;
    if (widget.video.isInstagram) return MediaCategory.clips;
    return MediaCategory.video;
  }

  Future<void> _startDownload({bool queueOnly = false}) async {
    HapticFeedback.lightImpact();
    final prefs = ref.read(preferencesServiceProvider);

    // Verify compliance policy acceptance
    if (!prefs.hasAcceptedPolicy) {
      final accepted = await PolicyConsentDialog.show(context);
      if (accepted != true || !mounted) return;
    }

    final downloadController = ref.read(downloadControllerProvider.notifier);

    Navigator.of(context).pop();

    await downloadController.startDownload(
      video: widget.video,
      option: _selectedOption,
      authorizationType: _authorizationType,
      clipStart: _clipEnabled && !_isAudioMode
          ? Duration(milliseconds: _clipRange.start.round())
          : null,
      clipEnd: _clipEnabled && !_isAudioMode
          ? Duration(milliseconds: _clipRange.end.round())
          : null,
    );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(queueOnly ? 'Added to download queue' : 'Download started'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final category = _getCategory();
    final categoryColor = CategoryBadge.getColor(context, category);
    final filteredOptions = _getFilteredOptions(_isAudioMode);

    final sizeText = _selectedOption.fileSizeBytes != null
        ? Formatters.formatBytes(_selectedOption.fileSizeBytes!)
        : null;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.background,
        elevation: 0,
        title: Text(
          'Media Options',
          style: AppTypography.title(context),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: Stack(
          children: [
            // Soft gradient behind header
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 180,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      categoryColor.withValues(alpha: 0.14),
                      categoryColor.withValues(alpha: 0.02),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),

            ListView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                        // Media Header: Thumbnail + Title + Author + Duration
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ClipRRect(
                              borderRadius: AppRadii.r14,
                              child: Stack(
                                children: [
                                  SizedBox(
                                    width: 120,
                                    height: 80,
                                    child: widget.video.thumbnailUrl.isNotEmpty
                                        ? CachedNetworkImage(
                                            imageUrl: widget.video.thumbnailUrl,
                                            fit: BoxFit.cover,
                                            errorWidget: (context, url, error) => Container(
                                              color: colors.surfaceAlt,
                                              child: Icon(CategoryBadge.getIcon(category), color: categoryColor),
                                            ),
                                          )
                                        : Container(
                                            color: colors.surfaceAlt,
                                            child: Icon(CategoryBadge.getIcon(category), color: categoryColor),
                                          ),
                                  ),
                                  if (widget.video.duration != Duration.zero)
                                    Positioned(
                                      bottom: 4,
                                      right: 4,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(alpha: 0.75),
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          Formatters.formatDuration(widget.video.duration),
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  CategoryBadge(category: category, compact: true),
                                  const SizedBox(height: 6),
                                  Text(
                                    widget.video.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.subtitle(context).copyWith(
                                      fontSize: 15,
                                      height: 1.25,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    widget.video.author,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.caption(context),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 20),

                        // Format Toggle: Video / Audio
                        if (!widget.video.isSpotify && _hasAudioAvailable) ...[
                          Container(
                            height: 44,
                            decoration: BoxDecoration(
                              color: colors.surfaceAlt,
                              borderRadius: AppRadii.rPill,
                              border: Border.all(color: colors.outline),
                            ),
                            padding: const EdgeInsets.all(3),
                            child: Row(
                              children: [
                                Expanded(
                                  child: InkWell(
                                    onTap: () {
                                      HapticFeedback.lightImpact();
                                      setState(() {
                                        _isAudioMode = false;
                                        final list = _getFilteredOptions(false);
                                        if (list.isNotEmpty) {
                                          _selectedOption = list.firstWhere(
                                            (o) => o.isRecommended,
                                            orElse: () => list.first,
                                          );
                                        }
                                      });
                                    },
                                    borderRadius: AppRadii.rPill,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: !_isAudioMode ? colors.surface : Colors.transparent,
                                        borderRadius: AppRadii.rPill,
                                        boxShadow: !_isAudioMode
                                            ? [
                                                BoxShadow(
                                                  color: Colors.black.withValues(alpha: 0.05),
                                                  blurRadius: 4,
                                                ),
                                              ]
                                            : null,
                                      ),
                                      alignment: Alignment.center,
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.videocam_outlined,
                                            size: 16,
                                            color: !_isAudioMode ? colors.primary : colors.textSecondary,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            'Video',
                                            style: AppTypography.caption(context).copyWith(
                                              fontWeight: !_isAudioMode ? FontWeight.w700 : FontWeight.w500,
                                              color: !_isAudioMode ? colors.primary : colors.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: InkWell(
                                    onTap: () {
                                      HapticFeedback.lightImpact();
                                      setState(() {
                                        _isAudioMode = true;
                                        final list = _getFilteredOptions(true);
                                        if (list.isNotEmpty) {
                                          _selectedOption = list.firstWhere(
                                            (o) => o.isRecommended,
                                            orElse: () => list.first,
                                          );
                                        }
                                      });
                                    },
                                    borderRadius: AppRadii.rPill,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: _isAudioMode ? colors.surface : Colors.transparent,
                                        borderRadius: AppRadii.rPill,
                                        boxShadow: _isAudioMode
                                            ? [
                                                BoxShadow(
                                                  color: Colors.black.withValues(alpha: 0.05),
                                                  blurRadius: 4,
                                                ),
                                              ]
                                            : null,
                                      ),
                                      alignment: Alignment.center,
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.music_note_outlined,
                                            size: 16,
                                            color: _isAudioMode ? colors.primary : colors.textSecondary,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            'Audio Only',
                                            style: AppTypography.caption(context).copyWith(
                                              fontWeight: _isAudioMode ? FontWeight.w700 : FontWeight.w500,
                                              color: _isAudioMode ? colors.primary : colors.textSecondary,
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
                          const SizedBox(height: 20),
                        ],

                        // Quality Selector Section
                        Text(
                          'SELECT QUALITY',
                          style: AppTypography.overline(context),
                        ),
                        const SizedBox(height: 10),

                        if (filteredOptions.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 20),
                            child: Center(
                              child: Text(
                                _isAudioMode
                                    ? 'No audio track available for this media.'
                                    : 'No video streams available for this media.',
                                style: AppTypography.caption(context).copyWith(color: colors.textSecondary),
                              ),
                            ),
                          )
                        else
                          _QualityTierSelector(
                            options: filteredOptions,
                            isAudioMode: _isAudioMode,
                            selectedOption: _selectedOption,
                            onSelected: (opt) {
                              HapticFeedback.lightImpact();
                              setState(() => _selectedOption = opt);
                            },
                          ),

                        if (!_isAudioMode &&
                            widget.video.duration.inSeconds > 2) ...[
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: colors.surface,
                              borderRadius: AppRadii.r14,
                              border: Border.all(color: colors.outline),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(Icons.content_cut_rounded,
                                        size: 18, color: colors.primary),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Download Specific Clip',
                                        style: AppTypography.body(context)
                                            .copyWith(
                                                fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                    Switch.adaptive(
                                      value: _clipEnabled,
                                      activeTrackColor: colors.primary,
                                      onChanged: (v) =>
                                          setState(() => _clipEnabled = v),
                                    ),
                                  ],
                                ),
                                if (_clipEnabled) ...[
                                  const SizedBox(height: 8),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'Start: ${Formatters.formatDuration(Duration(milliseconds: _clipRange.start.round()))}',
                                        style: AppTypography.caption(context),
                                      ),
                                      Text(
                                        'Clip: ${Formatters.formatDuration(Duration(milliseconds: (_clipRange.end - _clipRange.start).round()))}',
                                        style: AppTypography.caption(context)
                                            .copyWith(
                                          fontWeight: FontWeight.w700,
                                          color: colors.primary,
                                        ),
                                      ),
                                      Text(
                                        'End: ${Formatters.formatDuration(Duration(milliseconds: _clipRange.end.round()))}',
                                        style: AppTypography.caption(context),
                                      ),
                                    ],
                                  ),
                                  RangeSlider(
                                    values: _clipRange,
                                    min: 0,
                                    max: widget.video.duration.inMilliseconds
                                        .toDouble(),
                                    activeColor: colors.primary,
                                    onChanged: (values) {
                                      if (values.end - values.start < 1000) {
                                        return;
                                      }
                                      setState(() => _clipRange = values);
                                    },
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],

                        const SizedBox(height: 24),

                        // Authorization declaration row
                        InkWell(
                          onTap: () async {
                            final selected = await AuthorizationSelectorSheet.show(context);
                            if (selected != null && mounted) {
                              setState(() => _authorizationType = selected);
                            }
                          },
                          borderRadius: AppRadii.r12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: colors.surfaceAlt,
                              borderRadius: AppRadii.r12,
                              border: Border.all(color: colors.outline),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.shield_outlined, size: 18, color: colors.primary),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Authorization: ${_authorizationType.label}',
                                        style: AppTypography.caption(context).copyWith(fontWeight: FontWeight.w600),
                                      ),
                                      Text(
                                        'Tap to change declaration',
                                        style: AppTypography.overline(context).copyWith(fontSize: 10),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(Icons.chevron_right_rounded, size: 18, color: colors.textTertiary),
                              ],
                            ),
                          ),
                        ),

                        const SizedBox(height: 24),

                        // Primary Action: Amber "Save" Button
                        AppButton.accent(
                          label: _isAudioMode
                              ? (sizeText != null ? 'Save Audio ($sizeText)' : 'Save Audio')
                              : (sizeText != null ? 'Save ($sizeText)' : 'Save Media'),
                          icon: _isAudioMode ? Icons.music_note_rounded : Icons.download_rounded,
                          isFullWidth: true,
                          onPressed: filteredOptions.isNotEmpty ? () => _startDownload(queueOnly: false) : null,
                        ),

                        const SizedBox(height: 10),

                        // Secondary Action: Add to Queue
                        AppButton.outlined(
                          label: 'Add to queue',
                          icon: Icons.playlist_add_rounded,
                          isFullWidth: true,
                          onPressed: filteredOptions.isNotEmpty ? () => _startDownload(queueOnly: true) : null,
                        ),

                        // Opt-in Zen Boost Card: 2h ad-free
                        const SizedBox(height: 12),
                        const RewardedZenBoostCard(isCompact: true),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }
        }

class _QualityTier {
  final String title;
  final String badge;
  final StreamOption option;

  const _QualityTier({
    required this.title,
    required this.badge,
    required this.option,
  });
}

class _QualityTierSelector extends StatelessWidget {
  final List<StreamOption> options;
  final bool isAudioMode;
  final StreamOption selectedOption;
  final ValueChanged<StreamOption> onSelected;

  const _QualityTierSelector({
    required this.options,
    required this.isAudioMode,
    required this.selectedOption,
    required this.onSelected,
  });

  int _parseHeight(String label) {
    final lower = label.toLowerCase();
    if (lower.contains('4k') || lower.contains('2160')) return 2160;
    if (lower.contains('2k') || lower.contains('1440')) return 1440;
    final match = RegExp(r'(\d{3,4})p').firstMatch(lower);
    if (match != null) {
      return int.tryParse(match.group(1)!) ?? 0;
    }
    return 0;
  }

  String _formatBadge(StreamOption opt) {
    final h = _parseHeight(opt.label);
    if (h >= 2160) return '4K';
    if (h >= 1440) return '2K';
    if (h > 0) return '${h}p';
    return opt.container.toUpperCase();
  }

  List<_QualityTier> _buildTiers() {
    if (isAudioMode) {
      return options.take(3).map((opt) {
        return _QualityTier(
          title: opt.label.split(' ').first,
          badge: opt.container.toUpperCase(),
          option: opt,
        );
      }).toList();
    }

    final sorted = [...options]
      ..sort((a, b) => _parseHeight(b.label).compareTo(_parseHeight(a.label)));

    // Deduplicate by resolution height so High / Medium / Low never pick the same quality
    final uniqueByHeight = <int, StreamOption>{};
    for (final opt in sorted) {
      final h = _parseHeight(opt.label);
      uniqueByHeight.putIfAbsent(h, () => opt);
    }
    final distinct = uniqueByHeight.values.toList();

    if (distinct.length == 1) {
      return [
        _QualityTier(title: 'High', badge: _formatBadge(distinct.first), option: distinct.first),
      ];
    }
    if (distinct.length == 2) {
      return [
        _QualityTier(title: 'High', badge: _formatBadge(distinct.first), option: distinct.first),
        _QualityTier(title: 'Low', badge: _formatBadge(distinct.last), option: distinct.last),
      ];
    }

    final high = distinct.first;
    final low = distinct.last;
    final medium = distinct.firstWhere(
      (o) {
        final h = _parseHeight(o.label);
        return h >= 480 && h <= 720 && o.id != high.id && o.id != low.id;
      },
      orElse: () => distinct[distinct.length ~/ 2],
    );

    return [
      _QualityTier(title: 'High', badge: _formatBadge(high), option: high),
      _QualityTier(title: 'Medium', badge: _formatBadge(medium), option: medium),
      _QualityTier(title: 'Low', badge: _formatBadge(low), option: low),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final tiers = _buildTiers();

    return Row(
      children: [
        for (int i = 0; i < tiers.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: _QualityTierCard(
              tier: tiers[i],
              isSelected: tiers[i].option.id == selectedOption.id ||
                  (!tiers.any((t) => t.option.id == selectedOption.id) && i == 0),
              onTap: () => onSelected(tiers[i].option),
            ),
          ),
        ],
      ],
    );
  }
}

class _QualityTierCard extends StatelessWidget {
  final _QualityTier tier;
  final bool isSelected;
  final VoidCallback onTap;

  const _QualityTierCard({
    required this.tier,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final sizeStr = tier.option.fileSizeBytes != null
        ? Formatters.formatBytes(tier.option.fileSizeBytes!)
        : 'Auto';

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
          color: isSelected ? colors.primary.withValues(alpha: 0.14) : colors.surface,
          borderRadius: AppRadii.r14,
          border: Border.all(
            color: isSelected ? colors.primary : colors.outline,
            width: isSelected ? 1.8 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              tier.title,
              style: AppTypography.body(context).copyWith(
                fontWeight: FontWeight.w700,
                color: isSelected ? colors.primary : colors.textPrimary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: isSelected
                    ? colors.primary.withValues(alpha: 0.2)
                    : colors.surfaceAlt,
                borderRadius: AppRadii.r8,
              ),
              child: Text(
                tier.badge,
                style: AppTypography.caption(context).copyWith(
                  fontWeight: FontWeight.w600,
                  color: isSelected ? colors.primary : colors.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              sizeStr,
              style: AppTypography.caption(context).copyWith(
                fontSize: 11,
                color: colors.textSecondary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
