import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

class RingtoneRange {
  final Duration start;
  final Duration end;

  const RingtoneRange({required this.start, required this.end});

  Duration get length => end - start;
}

RingtoneRange clampRingtoneRange({
  required Duration start,
  required Duration end,
  required Duration total,
  Duration minLength = const Duration(seconds: 1),
}) {
  if (total <= Duration.zero) {
    return const RingtoneRange(start: Duration.zero, end: Duration.zero);
  }
  final effectiveMin = total < minLength ? total : minLength;
  var s = start < Duration.zero ? Duration.zero : start;
  var e = end > total ? total : end;

  if (s > total - effectiveMin) {
    s = total - effectiveMin;
  }
  if (e < s + effectiveMin) {
    e = s + effectiveMin;
    if (e > total) {
      e = total;
      s = total - effectiveMin;
    }
  }
  return RingtoneRange(start: s, end: e);
}

double computeRingtoneFadeVolume({
  required Duration positionInSelection,
  required Duration selectionLength,
  required bool fadeIn,
  required bool fadeOut,
  double baseVolume = 1.0,
  Duration fadeDuration = const Duration(seconds: 1),
}) {
  if (selectionLength <= Duration.zero || baseVolume <= 0) return 0.0;
  final posMs = positionInSelection.inMilliseconds.clamp(
    0,
    selectionLength.inMilliseconds,
  );
  final lenMs = selectionLength.inMilliseconds;
  final fadeMs = math.min(fadeDuration.inMilliseconds, lenMs ~/ 2);
  if (fadeMs <= 0) return baseVolume.clamp(0.0, 1.0);

  double multiplier = 1.0;
  if (fadeIn && posMs < fadeMs) {
    multiplier = math.min(multiplier, posMs / fadeMs);
  }
  if (fadeOut && (lenMs - posMs) < fadeMs) {
    multiplier = math.min(multiplier, (lenMs - posMs) / fadeMs);
  }
  return (baseVolume * multiplier).clamp(0.0, 1.0);
}

String formatRingtoneTime(Duration d) {
  final totalTenths = (d.inMilliseconds / 100).round();
  final mins = totalTenths ~/ 600;
  final secs = (totalTenths % 600) ~/ 10;
  final tenths = totalTenths % 10;
  return '$mins:${secs.toString().padLeft(2, '0')}.$tenths';
}

List<double> generateWaveformPeaksFromBytes(
  Uint8List bytes, {
  int barCount = 72,
}) {
  if (bytes.isEmpty || barCount <= 0) {
    return List<double>.filled(math.max(1, barCount), 0.25);
  }
  final peaks = List<double>.filled(barCount, 0.2);
  final bucketSize = math.max(1, bytes.length ~/ barCount);
  double maxAmp = 1.0;
  for (int i = 0; i < barCount; i++) {
    final start = i * bucketSize;
    final end = math.min(bytes.length, start + bucketSize);
    if (start >= end) break;
    double sum = 0;
    for (int j = start; j < end; j++) {
      // Signed deviation around 128 gives an audio-like energy envelope.
      sum += (bytes[j] - 128).abs();
    }
    final avg = sum / (end - start);
    peaks[i] = avg;
    if (avg > maxAmp) maxAmp = avg;
  }
  for (int i = 0; i < barCount; i++) {
    peaks[i] = (0.18 + 0.82 * (peaks[i] / maxAmp)).clamp(0.15, 1.0);
  }
  return peaks;
}

Future<List<double>> extractWaveformPeaks(
  String filePath, {
  int barCount = 72,
}) async {
  final file = File(filePath);
  if (!file.existsSync()) {
    return List<double>.filled(barCount, 0.25);
  }
  final length = await file.length();
  if (length <= 0) {
    return List<double>.filled(barCount, 0.25);
  }
  // Sample up to 256 KB evenly across the file so large files never block.
  const maxSampleBytes = 256 * 1024;
  if (length <= maxSampleBytes) {
    final bytes = await file.readAsBytes();
    return generateWaveformPeaksFromBytes(bytes, barCount: barCount);
  }
  final raf = await file.open();
  try {
    final chunkSize = maxSampleBytes ~/ barCount;
    final step = length ~/ barCount;
    final sampled = BytesBuilder(copy: false);
    for (int i = 0; i < barCount; i++) {
      await raf.setPosition(i * step);
      sampled.add(await raf.read(chunkSize));
    }
    return generateWaveformPeaksFromBytes(
      sampled.takeBytes(),
      barCount: barCount,
    );
  } finally {
    await raf.close();
  }
}
