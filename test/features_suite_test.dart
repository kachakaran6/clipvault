import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_saver/core/crypto/vault_crypto_service.dart';
import 'package:media_saver/core/media_engine/media_job.dart';
import 'package:media_saver/features/clipboard/clipboard_watcher.dart';
import 'package:media_saver/features/referral/referral_service.dart';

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
}
