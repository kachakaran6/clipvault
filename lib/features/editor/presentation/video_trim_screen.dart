import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';

import '../../../core/services/video_editor_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radii.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/app_button.dart';

class VideoTrimScreen extends StatefulWidget {
  final String filePath;
  final String title;

  const VideoTrimScreen({
    super.key,
    required this.filePath,
    required this.title,
  });

  @override
  State<VideoTrimScreen> createState() => _VideoTrimScreenState();
}

class _VideoTrimScreenState extends State<VideoTrimScreen> {
  late VideoPlayerController _controller;
  final VideoEditorService _editorService = VideoEditorService();

  bool _isInitialized = false;
  bool _isTrimming = false;
  String? _error;
  String? _savedPath;

  Duration _totalDuration = Duration.zero;
  RangeValues _range = const RangeValues(0, 1);

  @override
  void initState() {
    super.initState();
    _initPlayer();
  }

  Future<void> _initPlayer() async {
    _controller = VideoPlayerController.file(File(widget.filePath));
    try {
      await _controller.initialize();
      if (!mounted) return;
      final duration = _controller.value.duration;
      setState(() {
        _totalDuration = duration.inMilliseconds > 0
            ? duration
            : const Duration(seconds: 1);
        _range = RangeValues(0, _totalDuration.inMilliseconds.toDouble());
        _isInitialized = true;
      });
      _controller.addListener(_onPlayerTick);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not load video: $e');
    }
  }

  void _onPlayerTick() {
    if (!mounted || !_controller.value.isInitialized) return;
    final posMs = _controller.value.position.inMilliseconds.toDouble();
    if (_controller.value.isPlaying && posMs >= _range.end) {
      _controller.pause();
      _controller.seekTo(Duration(milliseconds: _range.start.round()));
    }
    setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_onPlayerTick);
    _controller.dispose();
    super.dispose();
  }

  String _formatDuration(Duration d) {
    final mins = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final secs = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (d.inHours > 0) {
      return '${d.inHours}:$mins:$secs';
    }
    return '$mins:$secs';
  }

  Future<void> _trimAndSave() async {
    setState(() {
      _isTrimming = true;
      _error = null;
    });
    try {
      final start = Duration(milliseconds: _range.start.round());
      final end = Duration(milliseconds: _range.end.round());
      final outPath = await _editorService.trimVideo(
        inputPath: widget.filePath,
        start: start,
        end: end,
      );
      if (!mounted) return;
      setState(() {
        _isTrimming = false;
        _savedPath = outPath;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Video trimmed and saved!')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isTrimming = false;
        _error = 'Trim failed: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final startDur = Duration(milliseconds: _range.start.round());
    final endDur = Duration(milliseconds: _range.end.round());
    final selectedDur = endDur - startDur;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Trim Video'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.title,
                style: AppTypography.title(context),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Center(
                  child: _error != null
                      ? Text(
                          _error!,
                          style: AppTypography.body(context).copyWith(
                              color: Theme.of(context).colorScheme.error),
                          textAlign: TextAlign.center,
                        )
                      : !_isInitialized
                          ? const CircularProgressIndicator()
                          : Stack(
                              alignment: Alignment.center,
                              children: [
                                ClipRRect(
                                  borderRadius: AppRadii.r16,
                                  child: AspectRatio(
                                    aspectRatio:
                                        _controller.value.aspectRatio,
                                    child: VideoPlayer(_controller),
                                  ),
                                ),
                                IconButton(
                                  onPressed: () {
                                    if (_controller.value.isPlaying) {
                                      _controller.pause();
                                    } else {
                                      if (_controller.value.position <
                                              startDur ||
                                          _controller.value.position >=
                                              endDur) {
                                        _controller.seekTo(startDur);
                                      }
                                      _controller.play();
                                    }
                                    setState(() {});
                                  },
                                  icon: Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: Colors.black54,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      _controller.value.isPlaying
                                          ? Icons.pause_rounded
                                          : Icons.play_arrow_rounded,
                                      color: Colors.white,
                                      size: 32,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                ),
              ),
              const SizedBox(height: 16),
              if (_isInitialized) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Start: ${_formatDuration(startDur)}',
                      style: AppTypography.caption(context),
                    ),
                    Text(
                      'Clip: ${_formatDuration(selectedDur)}',
                      style: AppTypography.caption(context).copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.primary,
                      ),
                    ),
                    Text(
                      'End: ${_formatDuration(endDur)}',
                      style: AppTypography.caption(context),
                    ),
                  ],
                ),
                RangeSlider(
                  values: _range,
                  min: 0,
                  max: _totalDuration.inMilliseconds.toDouble(),
                  activeColor: colors.primary,
                  onChanged: (values) {
                    if (values.end - values.start < 500) return;
                    setState(() => _range = values);
                    _controller.seekTo(
                      Duration(milliseconds: values.start.round()),
                    );
                  },
                ),
                const SizedBox(height: 12),
                AppButton(
                  label: _isTrimming ? 'Trimming...' : 'Trim & Save',
                  icon: Icons.content_cut_rounded,
                  isFullWidth: true,
                  isLoading: _isTrimming,
                  onPressed: _isTrimming ? null : _trimAndSave,
                ),
                if (_savedPath != null) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: AppButton(
                          label: 'Open',
                          icon: Icons.play_circle_outline_rounded,
                          variant: AppButtonVariant.secondary,
                          onPressed: () => OpenFilex.open(_savedPath!),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: AppButton(
                          label: 'Share',
                          icon: Icons.share_rounded,
                          variant: AppButtonVariant.secondary,
                          onPressed: () => SharePlus.instance.share(
                            ShareParams(files: [XFile(_savedPath!)]),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
