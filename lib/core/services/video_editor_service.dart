import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'analytics_service.dart';

class VideoEditorService {
  static const MethodChannel _channel =
      MethodChannel('app.mediaurl.applicaiton/editor');

  /// Losslessly trims [inputPath] between [start] and [end].
  /// Returns the output file path.
  Future<String> trimVideo({
    required String inputPath,
    required Duration start,
    required Duration end,
    String? outputPath,
  }) async {
    final targetPath = outputPath ?? _buildTrimmedPath(inputPath);
    final result = await _channel.invokeMethod<String>('trimVideo', {
      'inputPath': inputPath,
      'outputPath': targetPath,
      'startMs': start.inMilliseconds,
      'endMs': end.inMilliseconds,
    });
    if (result == null || result.isEmpty) {
      AnalyticsService.captureError('video_editor_trim', 'Empty result');
      throw PlatformException(
        code: 'EMPTY_RESULT',
        message: 'Trimmed video path was empty.',
      );
    }
    AnalyticsService.captureEvent('editor_trim_success', {
      'duration_ms': (end - start).inMilliseconds,
    });
    return result;
  }

  String _buildTrimmedPath(String inputPath) {
    final dir = p.dirname(inputPath);
    final base = p.basenameWithoutExtension(inputPath);
    final ext = p.extension(inputPath).isNotEmpty ? p.extension(inputPath) : '.mp4';
    final ts = DateTime.now().millisecondsSinceEpoch;
    return p.join(dir, '${base}_trimmed_$ts$ext');
  }

  /// Losslessly extracts the audio track from [inputPath] into an `.m4a` file.
  Future<String> extractAudio({
    required String inputPath,
    String? outputPath,
  }) async {
    final dir = p.dirname(inputPath);
    final base = p.basenameWithoutExtension(inputPath);
    final ts = DateTime.now().millisecondsSinceEpoch;
    final targetPath = outputPath ?? p.join(dir, '${base}_audio_$ts.m4a');

    final result = await _channel.invokeMethod<String>('extractAudio', {
      'inputPath': inputPath,
      'outputPath': targetPath,
    });
    if (result == null || result.isEmpty) {
      AnalyticsService.captureError('video_editor_extract_audio', 'Empty result');
      throw PlatformException(
        code: 'EMPTY_RESULT',
        message: 'Extracted audio path was empty.',
      );
    }
    AnalyticsService.captureEvent('editor_extract_audio_success');
    return result;
  }

  /// Merges [inputPaths] sequentially into a single MP4 file.
  Future<String> mergeVideos({
    required List<String> inputPaths,
    String? outputPath,
  }) async {
    final dir = p.dirname(inputPaths.first);
    final ts = DateTime.now().millisecondsSinceEpoch;
    final targetPath = outputPath ?? p.join(dir, 'merged_$ts.mp4');

    final result = await _channel.invokeMethod<String>('mergeVideos', {
      'inputPaths': inputPaths,
      'outputPath': targetPath,
    });
    if (result == null || result.isEmpty) {
      throw PlatformException(
        code: 'EMPTY_RESULT',
        message: 'Merged video path was empty.',
      );
    }
    return result;
  }

  /// Adjusts playback speed of [inputPath] by [speed] (e.g. 0.5, 1.5, 2.0).
  Future<String> changeSpeed({
    required String inputPath,
    required double speed,
    String? outputPath,
  }) async {
    final dir = p.dirname(inputPath);
    final base = p.basenameWithoutExtension(inputPath);
    final ts = DateTime.now().millisecondsSinceEpoch;
    final targetPath = outputPath ?? p.join(dir, '${base}_${speed}x_$ts.mp4');

    final result = await _channel.invokeMethod<String>('changeSpeed', {
      'inputPath': inputPath,
      'outputPath': targetPath,
      'speed': speed,
    });
    if (result == null || result.isEmpty) {
      AnalyticsService.captureError('video_editor_speed', 'Empty result');
      throw PlatformException(
        code: 'EMPTY_RESULT',
        message: 'Speed-adjusted video path was empty.',
      );
    }
    AnalyticsService.captureEvent('editor_speed_success', {'speed': speed});
    return result;
  }
}
