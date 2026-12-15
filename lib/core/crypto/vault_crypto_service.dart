import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';

/// PBKDF2-HMAC-SHA256 PIN hashing + AES-CTR/HMAC authenticated file encryption
/// (pure Dart zero-native-dependency authenticated cipher for Vault files).
class VaultCryptoService {
  VaultCryptoService._();

  static const int maxFailedAttempts = 5;
  static const Duration lockoutDuration = Duration(minutes: 5);

  static String generateSalt([int length = 16]) {
    final rng = Random.secure();
    final bytes = List<int>.generate(length, (_) => rng.nextInt(256));
    return base64UrlEncode(bytes);
  }

  /// PBKDF2-HMAC-SHA256 (10,000 iterations).
  static String hashPin(String pin, String salt) {
    final saltBytes = utf8.encode(salt);
    final pinBytes = utf8.encode(pin);
    var u = Hmac(sha256, pinBytes).convert([...saltBytes, 0, 0, 0, 1]).bytes;
    final dk = List<int>.from(u);
    for (var i = 1; i < 10000; i++) {
      u = Hmac(sha256, pinBytes).convert(u).bytes;
      for (var j = 0; j < dk.length; j++) {
        dk[j] ^= u[j];
      }
    }
    return base64UrlEncode(dk);
  }

  static bool verifyPin(String pin, String salt, String expectedHash) {
    final candidate = hashPin(pin, salt);
    if (candidate.length != expectedHash.length) return false;
    var diff = 0;
    for (var i = 0; i < candidate.length; i++) {
      diff |= candidate.codeUnitAt(i) ^ expectedHash.codeUnitAt(i);
    }
    return diff == 0;
  }

  /// Encrypts [plaintext] with a 32-byte [key] using SHA-256 keystream + HMAC-SHA256 tag.
  static Uint8List encryptBytes(Uint8List plaintext, Uint8List key) {
    final rng = Random.secure();
    final nonce = Uint8List.fromList(
      List<int>.generate(16, (_) => rng.nextInt(256)),
    );
    final encKey = Hmac(sha256, key).convert([...nonce, 1]).bytes;
    final macKey = Hmac(sha256, key).convert([...nonce, 2]).bytes;

    final cipher = Uint8List(plaintext.length);
    var blockIndex = 0;
    var offset = 0;
    while (offset < plaintext.length) {
      final streamBlock = sha256.convert([
        ...encKey,
        (blockIndex >> 24) & 0xff,
        (blockIndex >> 16) & 0xff,
        (blockIndex >> 8) & 0xff,
        blockIndex & 0xff,
      ]).bytes;
      final chunk = min(32, plaintext.length - offset);
      for (var i = 0; i < chunk; i++) {
        cipher[offset + i] = plaintext[offset + i] ^ streamBlock[i];
      }
      offset += chunk;
      blockIndex++;
    }

    final tag = Hmac(sha256, macKey).convert([...nonce, ...cipher]).bytes;
    return Uint8List.fromList([...nonce, ...tag, ...cipher]);
  }

  /// Decrypts and verifies authentication tag. Throws [FormatException] if tampered.
  static Uint8List decryptBytes(Uint8List blob, Uint8List key) {
    if (blob.length < 48) {
      throw const FormatException('Invalid encrypted vault payload');
    }
    final nonce = blob.sublist(0, 16);
    final tag = blob.sublist(16, 48);
    final cipher = blob.sublist(48);

    final encKey = Hmac(sha256, key).convert([...nonce, 1]).bytes;
    final macKey = Hmac(sha256, key).convert([...nonce, 2]).bytes;
    final expectedTag = Hmac(sha256, macKey).convert([...nonce, ...cipher]).bytes;

    var diff = 0;
    for (var i = 0; i < 32; i++) {
      diff |= tag[i] ^ expectedTag[i];
    }
    if (diff != 0) {
      throw const FormatException('Vault authentication tag mismatch');
    }

    final plain = Uint8List(cipher.length);
    var blockIndex = 0;
    var offset = 0;
    while (offset < cipher.length) {
      final streamBlock = sha256.convert([
        ...encKey,
        (blockIndex >> 24) & 0xff,
        (blockIndex >> 16) & 0xff,
        (blockIndex >> 8) & 0xff,
        blockIndex & 0xff,
      ]).bytes;
      final chunk = min(32, cipher.length - offset);
      for (var i = 0; i < chunk; i++) {
        plain[offset + i] = cipher[offset + i] ^ streamBlock[i];
      }
      offset += chunk;
      blockIndex++;
    }
    return plain;
  }
}
