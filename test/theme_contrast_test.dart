import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_saver/core/theme/app_colors.dart';
import 'package:media_saver/core/theme/theme_controller.dart';

double _relativeLuminance(Color c) {
  double channel(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  final r = channel(c.r);
  final g = channel(c.g);
  final b = channel(c.b);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

double _contrastRatio(Color a, Color b) {
  final l1 = _relativeLuminance(a);
  final l2 = _relativeLuminance(b);
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('WCAG AA Contrast across all 5 accents x 2 modes', () {
    for (final accent in AppAccentTheme.values) {
      test('${accent.key} light meets >= 4.5:1', () {
        final c = AppColors.lightOf(accent);
        expect(_contrastRatio(c.textPrimary, c.background), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.textPrimary, c.surface), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.onPrimary, c.primary), greaterThanOrEqualTo(4.5));
      });

      test('${accent.key} dark meets >= 4.5:1', () {
        final c = AppColors.darkOf(accent);
        expect(_contrastRatio(c.textPrimary, c.background), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.textPrimary, c.surface), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.onPrimary, c.primary), greaterThanOrEqualTo(4.5));
      });
    }
  });

  group('Neutral-surface & Amber CTA invariance across all 5 accents', () {
    test('light mode backgrounds, surfaces, and Amber CTA stay identical', () {
      final baseline = AppColors.lightOf(AppAccentTheme.lagoon);
      for (final accent in AppAccentTheme.values) {
        final c = AppColors.lightOf(accent);
        expect(c.background, equals(baseline.background));
        expect(c.surface, equals(baseline.surface));
        expect(c.surfaceAlt, equals(baseline.surfaceAlt));
        expect(c.outline, equals(baseline.outline));
        expect(c.textPrimary, equals(baseline.textPrimary));
        expect(c.textSecondary, equals(baseline.textSecondary));
        expect(c.textTertiary, equals(baseline.textTertiary));
        expect(c.accent, equals(baseline.accent));
        expect(c.onAccent, equals(baseline.onAccent));
      }
    });

    test('dark mode backgrounds, surfaces, and Amber CTA stay identical', () {
      final baseline = AppColors.darkOf(AppAccentTheme.lagoon, true);
      final nonPureBaseline = AppColors.darkOf(AppAccentTheme.lagoon, false);
      expect(baseline.background, equals(const Color(0xFF000000)));
      expect(nonPureBaseline.background, equals(const Color(0xFF0A0A0B)));

      for (final accent in AppAccentTheme.values) {
        final c = AppColors.darkOf(accent, true);
        expect(c.background, equals(baseline.background));
        expect(c.surface, equals(baseline.surface));
        expect(c.surfaceAlt, equals(baseline.surfaceAlt));
        expect(c.outline, equals(baseline.outline));
        expect(c.textPrimary, equals(baseline.textPrimary));
        expect(c.textSecondary, equals(baseline.textSecondary));
        expect(c.textTertiary, equals(baseline.textTertiary));
        expect(c.accent, equals(baseline.accent));
        expect(c.onAccent, equals(baseline.onAccent));
      }
    });
  });
}
