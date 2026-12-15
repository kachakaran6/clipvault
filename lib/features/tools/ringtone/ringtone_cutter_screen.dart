import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/media_engine/media_job.dart';
import '../../../core/services/analytics_service.dart';
import '../../../core/services/video_editor_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radii.dart';
import '../../../core/theme/app_typography.dart';
import '../../downloads/domain/download_item.dart';
import '../shared/tool_widgets.dart';
import 'ringtone_math.dart';
import 'waveform_view.dart';

class RingtoneCutterScreen extends ConsumerStatefulWidget {
  final DownloadItem item;
  const RingtoneCutterScreen({super.key, required this.item});

  @override
  ConsumerState<RingtoneCutterScreen> createState() =>
      _RingtoneCutterScreenState();
}

class _RingtoneCutterScreenState extends ConsumerState<RingtoneCutterScreen>
    with WidgetsBindingObserver {
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<PlayerState>? _stateSub;
  Timer? _fadeTimer;

  String? _audioPath;
  bool _preparing = true;
  String? _loadError;

  Duration _totalDuration = Duration.zero;
  Duration _start = Duration.zero;
  Duration _end = const Duration(seconds: 30);
  Duration _playhead = Duration.zero;

  List<double> _peaks = const [];
  int? _presetSeconds = 30;
  bool _fadeIn = true;
  bool _fadeOut = true;
  bool _loopSelection = true;
  double _previewVolume = 1.0;
  bool _isPlaying = false;
  bool _isExporting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _posSub = _player.positionStream.listen((pos) {
      if (!mounted) return;
      // Position from ClippingAudioSource is relative to _start.
      final absolute = _start + pos;
      setState(() {
        _playhead = absolute > _end ? _end : absolute;
      });
    });
    _stateSub = _player.playerStateStream.listen((state) {
      if (!mounted) return;
      final playing =
          state.playing && state.processingState != ProcessingState.completed;
      setState(() => _isPlaying = playing);
      if (!playing) {
        _fadeTimer?.cancel();
      }
    });
    _prepareAudio();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _player.pause();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _fadeTimer?.cancel();
    _posSub?.cancel();
    _stateSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  bool _isVideoFile(String path) {
    final ext = p.extension(path).toLowerCase();
    return {'.mp4', '.mov', '.mkv', '.webm', '.avi', '.3gp', '.m4v'}
        .contains(ext);
  }

  Future<void> _prepareAudio() async {
    setState(() {
      _preparing = true;
      _loadError = null;
    });
    try {
      String targetPath = widget.item.filePath;
      if (!File(targetPath).existsSync()) {
        throw Exception('File not found on device.');
      }

      if (_isVideoFile(targetPath)) {
        final tmpDir = await getTemporaryDirectory();
        final extractedPath = p.join(
          tmpDir.path,
          'ringtone_src_${DateTime.now().millisecondsSinceEpoch}.m4a',
        );
        targetPath = await VideoEditorService().extractAudio(
          inputPath: targetPath,
          outputPath: extractedPath,
        );
      }

      _audioPath = targetPath;
      final peaksFuture = extractWaveformPeaks(targetPath);

      final probed = await _player.setFilePath(targetPath);
      final total = probed ?? const Duration(seconds: 30);
      final initialRange = clampRingtoneRange(
        start: Duration.zero,
        end: total < const Duration(seconds: 30)
            ? total
            : const Duration(seconds: 30),
        total: total,
      );
      final peaks = await peaksFuture;

      _totalDuration = total;
      _start = initialRange.start;
      _end = initialRange.end;
      _playhead = initialRange.start;
      _peaks = peaks;
      _presetSeconds =
          (initialRange.length.inSeconds == 30) ? 30 : null;

      await _applyClippingSource(autoPlay: false);
      if (mounted) {
        setState(() => _preparing = false);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _preparing = false;
          _loadError = e.toString();
        });
      }
    }
  }

  Future<void> _applyClippingSource({
    bool autoPlay = false,
    Duration? initialPositionOffset,
  }) async {
    final path = _audioPath;
    if (path == null) return;
    final wasPlaying = _player.playing;
    await _player.setLoopMode(_loopSelection ? LoopMode.one : LoopMode.off);
    await _player.setAudioSource(
      ClippingAudioSource(
        child: AudioSource.file(path),
        start: _start,
        end: _end,
      ),
      initialPosition: initialPositionOffset ?? Duration.zero,
    );
    if (autoPlay || wasPlaying) {
      await _startPlayback();
    }
  }

  Future<void> _startPlayback() async {
    _startFadeTimer();
    AnalyticsService.captureEvent('ringtone_preview_played', {
      'duration_s': (_end - _start).inSeconds,
    });
    await _player.play();
  }

  void _startFadeTimer() {
    _fadeTimer?.cancel();
    _fadeTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (!mounted || !_player.playing) return;
      final vol = computeRingtoneFadeVolume(
        positionInSelection: _player.position,
        selectionLength: _end - _start,
        fadeIn: _fadeIn,
        fadeOut: _fadeOut,
        baseVolume: _previewVolume,
      );
      _player.setVolume(vol);
    });
  }

  Future<void> _togglePlayPause() async {
    if (_audioPath == null) return;
    if (_player.playing) {
      await _player.pause();
    } else {
      if (_player.processingState == ProcessingState.completed) {
        await _player.seek(Duration.zero);
      }
      await _startPlayback();
    }
  }

  Future<void> _playFirst3s() async {
    if (_audioPath == null) return;
    await _player.seek(Duration.zero);
    await _startPlayback();
  }

  Future<void> _playLast3s() async {
    if (_audioPath == null) return;
    final len = _end - _start;
    final offset = len > const Duration(seconds: 3)
        ? len - const Duration(seconds: 3)
        : Duration.zero;
    await _player.seek(offset);
    await _startPlayback();
  }

  void _applyPreset(int seconds) {
    final clamped = clampRingtoneRange(
      start: _start,
      end: _start + Duration(seconds: seconds),
      total: _totalDuration,
    );
    setState(() {
      _presetSeconds = seconds;
      _start = clamped.start;
      _end = clamped.end;
      _playhead = clamped.start;
    });
    _applyClippingSource();
  }

  void _updateRange(Duration newStart, Duration newEnd, {bool clearPreset = true}) {
    final clamped = clampRingtoneRange(
      start: newStart,
      end: newEnd,
      total: _totalDuration,
    );
    setState(() {
      if (clearPreset) _presetSeconds = null;
      _start = clamped.start;
      _end = clamped.end;
      if (_playhead < _start || _playhead > _end) {
        _playhead = _start;
      }
    });
    _applyClippingSource();
  }

  Future<void> _exportRingtone() async {
    final srcAudio = _audioPath;
    if (srcAudio == null) return;
    await _player.pause();

    setState(() => _isExporting = true);
    AnalyticsService.captureEvent('tool_opened', {'tool': 'ringtone'});

    final job = await ref.read(mediaJobQueueProvider.notifier).enqueue(
          title: 'Saving ringtone...',
          kind: MediaJobKind.light,
          runner: (onProgress) async {
            onProgress(0.3);
            final ext = p.extension(srcAudio).isNotEmpty
                ? p.extension(srcAudio)
                : '.m4a';
            final dir = p.dirname(srcAudio);
            final base = p.basenameWithoutExtension(widget.item.title)
                .replaceAll(RegExp(r'[^\w\- ]+'), '_');
            final outPath = p.join(
              dir,
              '${base}_ringtone_${DateTime.now().millisecondsSinceEpoch}$ext',
            );
            final out = await VideoEditorService().trimVideo(
              inputPath: srcAudio,
              start: _start,
              end: _end,
              outputPath: outPath,
            );
            onProgress(1.0);
            return out;
          },
        );
    if (!mounted) return;
    setState(() => _isExporting = false);
    if (job.status == MediaJobStatus.completed && job.outputPath != null) {
      AnalyticsService.captureEvent('tool_completed', {'tool': 'ringtone'});
      await ExportResultSheet.show(context, outputPath: job.outputPath!);
    } else if (job.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ringtone export failed: ${job.error}')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final selectionLen = _end - _start;

    return ToolScaffold(
      title: 'Ringtone Cutter',
      actionLabel: 'Save Ringtone',
      isLoading: _isExporting,
      onAction: (_preparing || _loadError != null) ? null : _exportRingtone,
      preview: _preparing
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Column(
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 12),
                  Text(
                    'Preparing audio waveform...',
                    style: AppTypography.caption(context),
                  ),
                ],
              ),
            )
          : _loadError != null
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Column(
                    children: [
                      Icon(Icons.error_outline_rounded,
                          color: colors.error, size: 36),
                      const SizedBox(height: 8),
                      Text(
                        'Could not load audio: $_loadError',
                        textAlign: TextAlign.center,
                        style: AppTypography.caption(context),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _prepareAudio,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.audiotrack_rounded, color: colors.primary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            widget.item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.subtitle(context),
                          ),
                        ),
                        Text(
                          '${formatRingtoneTime(selectionLen)}s',
                          style: AppTypography.caption(context).copyWith(
                            color: colors.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    RingtoneWaveformView(
                      peaks: _peaks,
                      totalDuration: _totalDuration,
                      start: _start,
                      end: _end,
                      playhead: _playhead,
                      fadeIn: _fadeIn,
                      fadeOut: _fadeOut,
                      onRangeChanged: (s, e) => _updateRange(s, e),
                      onSeek: (pos) async {
                        setState(() => _playhead = pos);
                        await _player.seek(pos - _start);
                      },
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _FineTuneControl(
                          label: 'Start ${formatRingtoneTime(_start)}',
                          onMinus: () => _updateRange(
                            _start - const Duration(milliseconds: 100),
                            _end,
                          ),
                          onPlus: () => _updateRange(
                            _start + const Duration(milliseconds: 100),
                            _end,
                          ),
                        ),
                        _FineTuneControl(
                          label: 'End ${formatRingtoneTime(_end)}',
                          onMinus: () => _updateRange(
                            _start,
                            _end - const Duration(milliseconds: 100),
                          ),
                          onPlus: () => _updateRange(
                            _start,
                            _end + const Duration(milliseconds: 100),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        OutlinedButton(
                          onPressed: _playFirst3s,
                          child: const Text('First 3s'),
                        ),
                        const SizedBox(width: 10),
                        FilledButton.icon(
                          onPressed: _togglePlayPause,
                          icon: Icon(
                            _isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                          ),
                          label: Text(_isPlaying ? 'Pause' : 'Play'),
                        ),
                        const SizedBox(width: 10),
                        OutlinedButton(
                          onPressed: _playLast3s,
                          child: const Text('Last 3s'),
                        ),
                      ],
                    ),
                  ],
                ),
      controls: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('LENGTH PRESET', style: AppTypography.overline(context)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final s in [15, 20, 30])
                ChoiceChip(
                  label: Text('${s}s'),
                  selected: _presetSeconds == s,
                  onSelected: (_) => _applyPreset(s),
                ),
              if (_presetSeconds == null)
                ChoiceChip(
                  label: const Text('Custom'),
                  selected: true,
                  onSelected: (_) {},
                ),
            ],
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Loop selection'),
            value: _loopSelection,
            onChanged: (v) async {
              setState(() => _loopSelection = v);
              await _player.setLoopMode(v ? LoopMode.one : LoopMode.off);
            },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Fade In (1s)'),
            value: _fadeIn,
            onChanged: (v) => setState(() => _fadeIn = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Fade Out (1s)'),
            value: _fadeOut,
            onChanged: (v) => setState(() => _fadeOut = v),
          ),
          const SizedBox(height: 8),
          Text('PREVIEW VOLUME', style: AppTypography.overline(context)),
          Slider(
            value: _previewVolume,
            min: 0.1,
            max: 1.0,
            onChanged: (v) {
              setState(() => _previewVolume = v);
              if (!_fadeIn && !_fadeOut) {
                _player.setVolume(v);
              }
            },
          ),
        ],
      ),
    );
  }
}

class _FineTuneControl extends StatelessWidget {
  final String label;
  final VoidCallback onMinus;
  final VoidCallback onPlus;

  const _FineTuneControl({
    required this.label,
    required this.onMinus,
    required this.onPlus,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: AppRadii.r12,
        border: Border.all(color: colors.outline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.remove_rounded, size: 18),
            tooltip: '-0.1s',
            onPressed: onMinus,
          ),
          Text(label, style: AppTypography.caption(context)),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.add_rounded, size: 18),
            tooltip: '+0.1s',
            onPressed: onPlus,
          ),
        ],
      ),
    );
  }
}
