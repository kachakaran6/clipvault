import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum MediaJobKind { heavy, light }

enum MediaJobStatus { queued, running, completed, failed, cancelled }

class MediaJob {
  final String id;
  final String title;
  final MediaJobKind kind;
  final double progress;
  final MediaJobStatus status;
  final String? outputPath;
  final String? error;
  final int? inputBytes;
  final int? outputBytes;

  const MediaJob({
    required this.id,
    required this.title,
    required this.kind,
    this.progress = 0,
    this.status = MediaJobStatus.queued,
    this.outputPath,
    this.error,
    this.inputBytes,
    this.outputBytes,
  });

  MediaJob copyWith({
    double? progress,
    MediaJobStatus? status,
    String? outputPath,
    String? error,
    int? inputBytes,
    int? outputBytes,
  }) {
    return MediaJob(
      id: id,
      title: title,
      kind: kind,
      progress: progress ?? this.progress,
      status: status ?? this.status,
      outputPath: outputPath ?? this.outputPath,
      error: error ?? this.error,
      inputBytes: inputBytes ?? this.inputBytes,
      outputBytes: outputBytes ?? this.outputBytes,
    );
  }
}

/// Computes target video bitrate (bps) for a given [durationSeconds] and
/// [targetTotalBytes], reserving [audioBitrateBps] (default 96 kbps).
int computeVideoBitrateForTargetSize({
  required int durationSeconds,
  required int targetTotalBytes,
  int audioBitrateBps = 96000,
}) {
  if (durationSeconds <= 0) return 800000;
  final totalBits = targetTotalBytes * 8;
  final totalBps = (totalBits / durationSeconds).round();
  final videoBps = totalBps - audioBitrateBps;
  return videoBps.clamp(150000, 12000000);
}

class MediaJobQueueNotifier extends Notifier<List<MediaJob>> {
  final Set<String> _cancelledIds = {};

  @override
  List<MediaJob> build() => const [];

  bool isCancelled(String id) => _cancelledIds.contains(id);

  void cancelJob(String id) {
    _cancelledIds.add(id);
    state = [
      for (final j in state)
        if (j.id == id) j.copyWith(status: MediaJobStatus.cancelled) else j,
    ];
  }

  Future<MediaJob> enqueue({
    required String title,
    required MediaJobKind kind,
    required Future<String> Function(void Function(double) onProgress) runner,
    int? inputBytes,
  }) async {
    final id = 'job_${DateTime.now().microsecondsSinceEpoch}';
    var job = MediaJob(
      id: id,
      title: title,
      kind: kind,
      status: MediaJobStatus.running,
      inputBytes: inputBytes,
    );
    state = [job, ...state];

    try {
      final outPath = await runner((p) {
        if (_cancelledIds.contains(id)) return;
        _updateJob(id, (j) => j.copyWith(progress: p.clamp(0.0, 1.0)));
      });
      if (_cancelledIds.contains(id)) {
        job = job.copyWith(status: MediaJobStatus.cancelled);
      } else {
        job = job.copyWith(
          progress: 1.0,
          status: MediaJobStatus.completed,
          outputPath: outPath,
        );
      }
    } catch (e) {
      job = job.copyWith(
        status: _cancelledIds.contains(id)
            ? MediaJobStatus.cancelled
            : MediaJobStatus.failed,
        error: e.toString(),
      );
    }
    _updateJob(id, (_) => job);
    return job;
  }

  void _updateJob(String id, MediaJob Function(MediaJob) transform) {
    state = [
      for (final j in state)
        if (j.id == id) transform(j) else j,
    ];
  }
}

final mediaJobQueueProvider =
    NotifierProvider<MediaJobQueueNotifier, List<MediaJob>>(
  MediaJobQueueNotifier.new,
);
