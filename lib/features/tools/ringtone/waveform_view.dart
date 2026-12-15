import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radii.dart';

class RingtoneWaveformView extends StatefulWidget {
  final List<double> peaks;
  final Duration totalDuration;
  final Duration start;
  final Duration end;
  final Duration playhead;
  final bool fadeIn;
  final bool fadeOut;
  final void Function(Duration newStart, Duration newEnd) onRangeChanged;
  final ValueChanged<Duration> onSeek;

  const RingtoneWaveformView({
    super.key,
    required this.peaks,
    required this.totalDuration,
    required this.start,
    required this.end,
    required this.playhead,
    required this.fadeIn,
    required this.fadeOut,
    required this.onRangeChanged,
    required this.onSeek,
  });

  @override
  State<RingtoneWaveformView> createState() => _RingtoneWaveformViewState();
}

enum _DragTarget { none, start, end }

class _RingtoneWaveformViewState extends State<RingtoneWaveformView> {
  _DragTarget _dragTarget = _DragTarget.none;

  Duration _dxToDuration(double dx, double width) {
    if (width <= 0 || widget.totalDuration <= Duration.zero) {
      return Duration.zero;
    }
    final ratio = (dx / width).clamp(0.0, 1.0);
    final rawMs = (widget.totalDuration.inMilliseconds * ratio).round();
    // Snap to 0.1s (100ms).
    final snappedMs = (rawMs / 100).round() * 100;
    return Duration(milliseconds: snappedMs);
  }

  void _onPanStart(DragStartDetails details, double width) {
    if (widget.totalDuration <= Duration.zero) return;
    final startX = (widget.start.inMilliseconds / widget.totalDuration.inMilliseconds) * width;
    final endX = (widget.end.inMilliseconds / widget.totalDuration.inMilliseconds) * width;
    final touchX = details.localPosition.dx;

    final distStart = (touchX - startX).abs();
    final distEnd = (touchX - endX).abs();

    if (distStart <= 28 || distStart < distEnd) {
      _dragTarget = _DragTarget.start;
    } else {
      _dragTarget = _DragTarget.end;
    }
    HapticFeedback.selectionClick();
  }

  void _onPanUpdate(DragUpdateDetails details, double width) {
    if (_dragTarget == _DragTarget.none || widget.totalDuration <= Duration.zero) {
      return;
    }
    final pos = _dxToDuration(details.localPosition.dx, width);
    const minLen = Duration(seconds: 1);
    if (_dragTarget == _DragTarget.start) {
      final maxStart = widget.end - minLen;
      final clamped = pos < Duration.zero
          ? Duration.zero
          : (pos > maxStart ? maxStart : pos);
      if (clamped != widget.start) {
        widget.onRangeChanged(clamped, widget.end);
      }
    } else if (_dragTarget == _DragTarget.end) {
      final minEnd = widget.start + minLen;
      final clamped = pos > widget.totalDuration
          ? widget.totalDuration
          : (pos < minEnd ? minEnd : pos);
      if (clamped != widget.end) {
        widget.onRangeChanged(widget.start, clamped);
      }
    }
  }

  void _onPanEnd(DragEndDetails _) {
    _dragTarget = _DragTarget.none;
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      height: 120,
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: AppRadii.r16,
        border: Border.all(color: colors.outline),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (details) {
              if (widget.totalDuration <= Duration.zero) return;
              final tapped = _dxToDuration(details.localPosition.dx, width);
              final clamped = tapped < widget.start
                  ? widget.start
                  : (tapped > widget.end ? widget.end : tapped);
              widget.onSeek(clamped);
            },
            onHorizontalDragStart: (d) => _onPanStart(d, width),
            onHorizontalDragUpdate: (d) => _onPanUpdate(d, width),
            onHorizontalDragEnd: _onPanEnd,
            child: CustomPaint(
              size: Size(width, 120),
              painter: _WaveformPainter(
                peaks: widget.peaks,
                totalDuration: widget.totalDuration,
                start: widget.start,
                end: widget.end,
                playhead: widget.playhead,
                fadeIn: widget.fadeIn,
                fadeOut: widget.fadeOut,
                primaryColor: colors.primary,
                dimColor: colors.textTertiary.withValues(alpha: 0.35),
                playheadColor: colors.accent,
                handleColor: colors.primary,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  final List<double> peaks;
  final Duration totalDuration;
  final Duration start;
  final Duration end;
  final Duration playhead;
  final bool fadeIn;
  final bool fadeOut;
  final Color primaryColor;
  final Color dimColor;
  final Color playheadColor;
  final Color handleColor;

  _WaveformPainter({
    required this.peaks,
    required this.totalDuration,
    required this.start,
    required this.end,
    required this.playhead,
    required this.fadeIn,
    required this.fadeOut,
    required this.primaryColor,
    required this.dimColor,
    required this.playheadColor,
    required this.handleColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final totalMs = totalDuration.inMilliseconds.clamp(1, 1 << 30);
    final startFrac = (start.inMilliseconds / totalMs).clamp(0.0, 1.0);
    final endFrac = (end.inMilliseconds / totalMs).clamp(0.0, 1.0);
    final playFrac = (playhead.inMilliseconds / totalMs).clamp(0.0, 1.0);

    final startX = startFrac * size.width;
    final endX = endFrac * size.width;
    final playX = playFrac * size.width;

    // Selected region highlight band
    final selRect = Rect.fromLTRB(startX, 0, endX, size.height);
    canvas.drawRect(
      selRect,
      Paint()..color = primaryColor.withValues(alpha: 0.10),
    );

    // Fade-in / fade-out indicator triangles
    if (fadeIn && endX - startX > 12) {
      final fadeW = ((1000 / totalMs) * size.width).clamp(8.0, (endX - startX) / 2);
      final path = Path()
        ..moveTo(startX, size.height)
        ..lineTo(startX + fadeW, 0)
        ..lineTo(startX, 0)
        ..close();
      canvas.drawPath(
        path,
        Paint()..color = primaryColor.withValues(alpha: 0.14),
      );
    }
    if (fadeOut && endX - startX > 12) {
      final fadeW = ((1000 / totalMs) * size.width).clamp(8.0, (endX - startX) / 2);
      final path = Path()
        ..moveTo(endX, size.height)
        ..lineTo(endX - fadeW, 0)
        ..lineTo(endX, 0)
        ..close();
      canvas.drawPath(
        path,
        Paint()..color = primaryColor.withValues(alpha: 0.14),
      );
    }

    // Waveform bars
    final count = peaks.length;
    if (count > 0) {
      final slotW = size.width / count;
      final barW = (slotW * 0.56).clamp(2.0, 5.0);
      final centerY = size.height / 2;
      final maxBarH = size.height * 0.72;

      for (int i = 0; i < count; i++) {
        final barX = i * slotW + slotW / 2;
        final inside = barX >= startX && barX <= endX;
        final barH = (peaks[i] * maxBarH).clamp(6.0, maxBarH);
        final rect = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(barX, centerY), width: barW, height: barH),
          const Radius.circular(2),
        );
        canvas.drawRRect(
          rect,
          Paint()..color = inside ? primaryColor : dimColor,
        );
      }
    }

    // Playhead line
    if (totalDuration > Duration.zero) {
      canvas.drawLine(
        Offset(playX, 6),
        Offset(playX, size.height - 6),
        Paint()
          ..color = playheadColor
          ..strokeWidth = 2.5,
      );
    }

    // Start & End handles
    final handlePaint = Paint()
      ..color = handleColor
      ..strokeWidth = 3;
    canvas.drawLine(Offset(startX, 0), Offset(startX, size.height), handlePaint);
    canvas.drawLine(Offset(endX, 0), Offset(endX, size.height), handlePaint);
    canvas.drawCircle(Offset(startX, 12), 6, Paint()..color = handleColor);
    canvas.drawCircle(Offset(endX, size.height - 12), 6, Paint()..color = handleColor);
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter oldDelegate) {
    return oldDelegate.peaks != peaks ||
        oldDelegate.start != start ||
        oldDelegate.end != end ||
        oldDelegate.playhead != playhead ||
        oldDelegate.fadeIn != fadeIn ||
        oldDelegate.fadeOut != fadeOut ||
        oldDelegate.primaryColor != primaryColor;
  }
}
