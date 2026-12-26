import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_saver/core/theme/app_colors.dart';
import 'package:media_saver/core/theme/app_theme.dart';
import 'package:media_saver/core/theme/theme_controller.dart';
import 'package:media_saver/core/widgets/save_orb.dart';
import 'package:media_saver/features/inspect/presentation/widgets/editorial_dropzone_card.dart';
import 'package:media_saver/features/inspect/presentation/widgets/editorial_tools_grid.dart';

void main() {
  group('Editorial UI Light & Dark parity', () {
    for (final accent in AppAccentTheme.values) {
      testWidgets('${accent.key} renders Editorial UI cleanly in Light & Dark at 200% text scale',
          (tester) async {
        for (final isDark in [false, true]) {
          final controller = TextEditingController();
          final focusNode = FocusNode();

          await tester.pumpWidget(
            ProviderScope(
              child: MaterialApp(
                theme: AppTheme.lightTheme(accent),
                darkTheme: AppTheme.darkTheme(accent, true),
                themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
                home: MediaQuery(
                  data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
                  child: Scaffold(
                    body: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          EditorialDropzoneCard(
                            urlController: controller,
                            focusNode: focusNode,
                            orbState: SaveOrbState.idle,
                            downloadProgress: 0.0,
                            onPaste: () {},
                            onClear: () {},
                            onPrimaryAction: () {},
                          ),
                          const SizedBox(height: 20),
                          EditorialToolsGrid(onSeeAllTools: () {}),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('SMART LINK DROPZONE'), findsOneWidget);
          expect(find.text('Paste & Inspect'), findsOneWidget);
          expect(find.text('Tools Shortcut'), findsOneWidget);
          expect(find.text('Compressor'), findsOneWidget);
          expect(find.text('Ringtone Cutter'), findsOneWidget);
          expect(find.text('GIF & Sticker'), findsOneWidget);
          expect(find.text('Private Vault'), findsOneWidget);

          final ctx = tester.element(find.text('SMART LINK DROPZONE'));
          final colors = AppColors.of(ctx);
          expect(
            colors.accent,
            equals(isDark ? const Color(0xFFFFC24D) : const Color(0xFFFFAA1D)),
          );
          expect(
            colors.surface,
            equals(isDark ? const Color(0xFF141415) : const Color(0xFFFFFFFF)),
          );

          controller.dispose();
          focusNode.dispose();
        }
      });
    }
  });
}
