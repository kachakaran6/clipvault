import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_saver/core/crypto/vault_crypto_service.dart';
import 'package:media_saver/core/media_engine/media_job.dart';
import 'package:media_saver/core/media_source/media_source_sheet.dart';
import 'package:media_saver/features/clipboard/clipboard_watcher.dart';
import 'package:media_saver/features/referral/referral_service.dart';
import 'package:media_saver/features/tools/ringtone/ringtone_math.dart';

void main() {
  group('MediaJobQueue & Bitrate Math', () {
    test('computes bitrate within bounds for target size', () {
      final bps = computeVideoBitrateForTargetSize(
        durationSeconds: 60,
        targetTotalBytes: 15 * 1024 * 1024,
      );
      expect(bps, greaterThan(150000));
      expect(bps, lessThanOrEqualTo(12000000));
    });
  });

  group('VaultCryptoService', () {
    test('PIN hashing and verification work with salt', () {
      final salt = VaultCryptoService.generateSalt();
      final hash = VaultCryptoService.hashPin('2580', salt);
      expect(VaultCryptoService.verifyPin('2580', salt, hash), isTrue);
      expect(VaultCryptoService.verifyPin('0000', salt, hash), isFalse);
    });

    test('encryptBytes and decryptBytes round-trip and detect tampering', () {
      final key = Uint8List.fromList(List.generate(32, (i) => i + 1));
      final plain = Uint8List.fromList([10, 20, 30, 40, 50, 60]);
      final encrypted = VaultCryptoService.encryptBytes(plain, key);
      final decrypted = VaultCryptoService.decryptBytes(encrypted, key);
      expect(decrypted, equals(plain));

      final tampered = Uint8List.fromList(encrypted);
      tampered[tampered.length - 1] ^= 0xff;
      expect(
        () => VaultCryptoService.decryptBytes(tampered, key),
        throwsFormatException,
      );
    });
  });

  group('ReferralService Anti-Fraud', () {
    test('enforces self-referral, first save, daily cap, and duplicate device', () {
      final h1 = ReferralService.hashDeviceId('dev-1');
      final h2 = ReferralService.hashDeviceId('dev-2');

      expect(
        ReferralService.canGrantReward(
          inviterDeviceHash: h1,
          friendDeviceHash: h1,
          friendCompletedFirstSave: true,
          rewardsGrantedToday: 0,
          alreadyRewardedDeviceHashes: {},
        ),
        isFalse,
      );
      expect(
        ReferralService.canGrantReward(
          inviterDeviceHash: h1,
          friendDeviceHash: h2,
          friendCompletedFirstSave: false,
          rewardsGrantedToday: 0,
          alreadyRewardedDeviceHashes: {},
        ),
        isFalse,
      );
      expect(
        ReferralService.canGrantReward(
          inviterDeviceHash: h1,
          friendDeviceHash: h2,
          friendCompletedFirstSave: true,
          rewardsGrantedToday: 5,
          alreadyRewardedDeviceHashes: {},
        ),
        isFalse,
      );
      expect(
        ReferralService.canGrantReward(
          inviterDeviceHash: h1,
          friendDeviceHash: h2,
          friendCompletedFirstSave: true,
          rewardsGrantedToday: 1,
          alreadyRewardedDeviceHashes: {h2},
        ),
        isFalse,
      );
      expect(
        ReferralService.canGrantReward(
          inviterDeviceHash: h1,
          friendDeviceHash: h2,
          friendCompletedFirstSave: true,
          rewardsGrantedToday: 1,
          alreadyRewardedDeviceHashes: {},
        ),
        isTrue,
      );
    });
  });

  group('ClipboardWatcherService', () {
    test('detects valid URLs and deduplicates dismissed links', () {
      final watcher = ClipboardWatcherService();
      const url = 'https://www.youtube.com/watch?v=KBIq11mNB0I';
      expect(watcher.detectNewLink(url), equals(url));
      watcher.dismissLink(url);
      expect(watcher.detectNewLink(url), isNull);
    });
  });

  group('RingtoneMath & MediaToolFilter', () {
    test('clampRingtoneRange enforces min length and total bounds', () {
      final r = clampRingtoneRange(
        start: const Duration(seconds: 25),
        end: const Duration(seconds: 40),
        total: const Duration(seconds: 30),
      );
      expect(r.start, equals(const Duration(seconds: 25)));
      expect(r.end, equals(const Duration(seconds: 30)));
      expect(r.length, equals(const Duration(seconds: 5)));
    });

    test('computeRingtoneFadeVolume ramps in and out smoothly', () {
      const len = Duration(seconds: 10);
      expect(
        computeRingtoneFadeVolume(
          positionInSelection: Duration.zero,
          selectionLength: len,
          fadeIn: true,
          fadeOut: true,
        ),
        equals(0.0),
      );
      expect(
        computeRingtoneFadeVolume(
          positionInSelection: const Duration(milliseconds: 500),
          selectionLength: len,
          fadeIn: true,
          fadeOut: true,
        ),
        closeTo(0.5, 0.01),
      );
      expect(
        computeRingtoneFadeVolume(
          positionInSelection: const Duration(seconds: 5),
          selectionLength: len,
          fadeIn: true,
          fadeOut: true,
        ),
        equals(1.0),
      );
      expect(
        computeRingtoneFadeVolume(
          positionInSelection: const Duration(milliseconds: 9500),
          selectionLength: len,
          fadeIn: true,
          fadeOut: true,
        ),
        closeTo(0.5, 0.01),
      );
    });

    test('matchesToolFilter filters video, audio, image, and any accurately', () {
      expect(matchesToolFilter('/tmp/clip.mp4', MediaToolFilter.video), isTrue);
      expect(matchesToolFilter('/tmp/song.mp3', MediaToolFilter.video), isFalse);
      expect(matchesToolFilter('/tmp/song.mp3', MediaToolFilter.audioOrVideo), isTrue);
      expect(matchesToolFilter('/tmp/clip.mp4', MediaToolFilter.audioOrVideo), isTrue);
      expect(matchesToolFilter('/tmp/pic.jpg', MediaToolFilter.videoOrImage), isTrue);
      expect(matchesToolFilter('/tmp/doc.pdf', MediaToolFilter.any), isTrue);
    });
  });
}
