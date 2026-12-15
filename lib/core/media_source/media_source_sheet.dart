import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

import '../../features/downloads/domain/download_item.dart';
import '../services/analytics_service.dart';
import '../storage/history_repository.dart';
import '../theme/app_colors.dart';
import '../theme/app_radii.dart';
import '../theme/app_typography.dart';
import '../utils/formatters.dart';

enum MediaToolFilter {
  video,
  gifSticker,
  audioOrVideo,
  videoOrImage,
  any,
}

bool matchesToolFilter(String filePath, MediaToolFilter filter) {
  final lower = filePath.toLowerCase();
  final ext = p.extension(lower).replaceFirst('.', '');
  const videoExts = {'mp4', 'mov', 'mkv', 'webm', 'avi', '3gp', 'm4v'};
  const audioExts = {'mp3', 'm4a', 'wav', 'aac', 'ogg', 'flac', 'opus'};
  const imageExts = {'jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp', 'heic'};

  switch (filter) {
    case MediaToolFilter.video:
      return videoExts.contains(ext);
    case MediaToolFilter.gifSticker:
      return videoExts.contains(ext) || ext == 'gif' || ext == 'webp';
    case MediaToolFilter.audioOrVideo:
      return audioExts.contains(ext) || videoExts.contains(ext);
    case MediaToolFilter.videoOrImage:
      return videoExts.contains(ext) || imageExts.contains(ext);
    case MediaToolFilter.any:
      return true;
  }
}

class MediaSourceSheet {
  static Future<DownloadItem?> pickFile(
    BuildContext context,
    WidgetRef ref, {
    required String title,
    MediaToolFilter filter = MediaToolFilter.video,
    String toolName = 'tool',
  }) async {
    final all = ref.read(historyRepositoryProvider).getHistory();
    final libraryItems = all.where((item) {
      if (item.status != DownloadStatus.completed) return false;
      if (!File(item.filePath).existsSync()) return false;
      return matchesToolFilter(item.filePath, filter);
    }).toList();

    return showModalBottomSheet<DownloadItem>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _MediaSourceSheetBody(
        title: title,
        filter: filter,
        toolName: toolName,
        libraryItems: libraryItems,
      ),
    );
  }

  static DownloadItem itemFromFilePath(String filePath, {String? displayName}) {
    final file = File(filePath);
    final size = file.existsSync() ? file.lengthSync() : 0;
    final name = (displayName != null && displayName.trim().isNotEmpty)
        ? displayName.trim()
        : p.basenameWithoutExtension(filePath);
    final now = DateTime.now();
    return DownloadItem(
      id: 'local_${now.microsecondsSinceEpoch}',
      videoId: 'local_${filePath.hashCode}',
      title: name,
      author: 'Device file',
      thumbnailUrl: '',
      durationSeconds: 0,
      qualityLabel: p.extension(filePath).replaceFirst('.', '').toUpperCase(),
      filePath: filePath,
      fileSizeBytes: size,
      status: DownloadStatus.completed,
      createdAt: now,
      completedAt: now,
      platform: 'local',
    );
  }
}

class _MediaSourceSheetBody extends StatefulWidget {
  final String title;
  final MediaToolFilter filter;
  final String toolName;
  final List<DownloadItem> libraryItems;

  const _MediaSourceSheetBody({
    required this.title,
    required this.filter,
    required this.toolName,
    required this.libraryItems,
  });

  @override
  State<_MediaSourceSheetBody> createState() => _MediaSourceSheetBodyState();
}

class _MediaSourceSheetBodyState extends State<_MediaSourceSheetBody> {
  bool _libraryExpanded = false;
  bool _picking = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _libraryExpanded = widget.libraryItems.isNotEmpty;
  }

  Future<void> _pickFromGallery() async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final picker = ImagePicker();
      XFile? picked;
      switch (widget.filter) {
        case MediaToolFilter.video:
        case MediaToolFilter.gifSticker:
        case MediaToolFilter.audioOrVideo:
          picked = await picker.pickVideo(source: ImageSource.gallery);
          break;
        case MediaToolFilter.videoOrImage:
        case MediaToolFilter.any:
          picked = await picker.pickMedia();
          break;
      }
      if (picked != null && mounted) {
        AnalyticsService.captureEvent('tool_source_selected', {
          'source': 'gallery',
          'tool': widget.toolName,
        });
        Navigator.of(context).pop(
          MediaSourceSheet.itemFromFilePath(picked.path, displayName: picked.name),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open Gallery: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _pickFromFiles() async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      List<PlatformFile> files;
      switch (widget.filter) {
        case MediaToolFilter.video:
          files = await FilePicker.pickFiles(type: FileType.video);
          break;
        case MediaToolFilter.gifSticker:
          files = await FilePicker.pickFiles(
            type: FileType.custom,
            allowedExtensions: ['mp4', 'mov', 'mkv', 'webm', 'avi', 'gif', 'webp'],
          );
          break;
        case MediaToolFilter.audioOrVideo:
          files = await FilePicker.pickFiles(
            type: FileType.custom,
            allowedExtensions: [
              'mp3',
              'm4a',
              'wav',
              'aac',
              'ogg',
              'flac',
              'mp4',
              'mov',
              'mkv',
              'webm',
            ],
          );
          break;
        case MediaToolFilter.videoOrImage:
          files = await FilePicker.pickFiles(
            type: FileType.custom,
            allowedExtensions: [
              'mp4',
              'mov',
              'mkv',
              'webm',
              'jpg',
              'jpeg',
              'png',
              'webp',
            ],
          );
          break;
        case MediaToolFilter.any:
          files = await FilePicker.pickFiles(type: FileType.any);
          break;
      }

      final file = files.firstOrNull;
      final path = file?.path;
      if (path != null && path.isNotEmpty && mounted) {
        AnalyticsService.captureEvent('tool_source_selected', {
          'source': 'files',
          'tool': widget.toolName,
        });
        Navigator.of(context).pop(
          MediaSourceSheet.itemFromFilePath(path, displayName: file?.name),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open Files: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final filteredLib = widget.libraryItems
        .where((i) =>
            _query.isEmpty ||
            i.title.toLowerCase().contains(_query.toLowerCase()))
        .toList();

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          16 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(widget.title, style: AppTypography.title(context)),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // 1. From Gallery
              _SourceOptionCard(
                icon: Icons.photo_library_rounded,
                title: 'From Gallery',
                subtitle: widget.filter == MediaToolFilter.audioOrVideo
                    ? 'Pick a video to extract audio from'
                    : 'Pick from your phone photos & videos',
                onTap: _picking ? null : _pickFromGallery,
              ),
              const SizedBox(height: 10),

              // 2. From Files
              _SourceOptionCard(
                icon: Icons.folder_open_rounded,
                title: 'From Files',
                subtitle: 'Browse Downloads, Music, SD card & storage',
                onTap: _picking ? null : _pickFromFiles,
              ),
              const SizedBox(height: 10),

              // 3. From Library
              Container(
                decoration: BoxDecoration(
                  color: colors.surfaceAlt,
                  borderRadius: AppRadii.r16,
                  border: Border.all(color: colors.outline),
                ),
                child: Column(
                  children: [
                    InkWell(
                      borderRadius: AppRadii.r16,
                      onTap: widget.libraryItems.isEmpty
                          ? null
                          : () => setState(
                                () => _libraryExpanded = !_libraryExpanded,
                              ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 14,
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: colors.surface,
                                borderRadius: AppRadii.r12,
                                border: Border.all(color: colors.outline),
                              ),
                              child: Icon(
                                Icons.video_library_rounded,
                                color: colors.primary,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'From Library',
                                    style: AppTypography.subtitle(context),
                                  ),
                                  Text(
                                    widget.libraryItems.isEmpty
                                        ? 'Nothing here yet'
                                        : '${widget.libraryItems.length} compatible saved file(s)',
                                    style: AppTypography.caption(context),
                                  ),
                                ],
                              ),
                            ),
                            if (widget.libraryItems.isNotEmpty)
                              Icon(
                                _libraryExpanded
                                    ? Icons.expand_less_rounded
                                    : Icons.expand_more_rounded,
                                color: colors.textSecondary,
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (_libraryExpanded && widget.libraryItems.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                        child: TextField(
                          decoration: const InputDecoration(
                            hintText: 'Search Library...',
                            prefixIcon: Icon(Icons.search_rounded),
                            isDense: true,
                          ),
                          onChanged: (v) => setState(() => _query = v),
                        ),
                      ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 220),
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: filteredLib.length,
                          itemBuilder: (_, idx) {
                            final item = filteredLib[idx];
                            return ListTile(
                              dense: true,
                              leading: Icon(
                                Icons.perm_media_rounded,
                                color: colors.primary,
                              ),
                              title: Text(
                                item.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                '${item.qualityLabel} • ${Formatters.formatBytes(item.fileSizeBytes)}',
                                style: AppTypography.caption(context),
                              ),
                              onTap: () {
                                AnalyticsService.captureEvent(
                                  'tool_source_selected',
                                  {
                                    'source': 'library',
                                    'tool': widget.toolName,
                                  },
                                );
                                Navigator.of(context).pop(item);
                              },
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                  ],
                ),
              ),
              if (_picking) ...[
                const SizedBox(height: 12),
                const LinearProgressIndicator(),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SourceOptionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  const _SourceOptionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Material(
      color: colors.surfaceAlt,
      borderRadius: AppRadii.r16,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadii.r16,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: AppRadii.r16,
            border: Border.all(color: colors.outline),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: AppRadii.r12,
                  border: Border.all(color: colors.outline),
                ),
                child: Icon(icon, color: colors.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppTypography.subtitle(context)),
                    Text(subtitle, style: AppTypography.caption(context)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: colors.textTertiary),
            ],
          ),
        ),
      ),
    );
  }
}
