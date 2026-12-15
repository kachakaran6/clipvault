import 'package:crypto/crypto.dart';
import 'dart:convert';

/// Anti-fraud referral attribution helper (feature-flagged when backend is off).
class ReferralService {
  static const int dailyCap = 5;
  static const int maxStackDays = 7;

  static String hashDeviceId(String rawDeviceId) {
    return sha256.convert(utf8.encode(rawDeviceId)).toString();
  }

  static bool canGrantReward({
    required String inviterDeviceHash,
    required String friendDeviceHash,
    required bool friendCompletedFirstSave,
    required int rewardsGrantedToday,
    required Set<String> alreadyRewardedDeviceHashes,
  }) {
    if (inviterDeviceHash == friendDeviceHash) return false; // No self-referral
    if (!friendCompletedFirstSave) return false;
    if (rewardsGrantedToday >= dailyCap) return false;
    if (alreadyRewardedDeviceHashes.contains(friendDeviceHash)) return false;
    return true;
  }
}
