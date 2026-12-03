import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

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
      throw PlatformException(
        code: 'EMPTY_RESULT',
        message: 'Trimmed video path was empty.',
      );
    }
    return result;
  }

  String _buildTrimmedPath(String inputPath) {
    final dir = p.dirname(inputPath);
    final base = p.basenameWithoutExtension(inputPath);
    final ext = p.extension(inputPath).isNotEmpty ? p.extension(inputPath) : '.mp4';
    final ts = DateTime.now().millisecondsSinceEpoch;
    return p.join(dir, '${base}_trimmed_$ts$ext');
  }
}
