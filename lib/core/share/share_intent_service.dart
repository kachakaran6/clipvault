import 'package:share_plus/share_plus.dart';

/// Brand-free sharing helpers ("Share to Status", "Share to Stories", generic Share).
class ShareIntentService {
  ShareIntentService._();

  static Future<void> shareFile(
    String filePath, {
    String? subject,
    String? text,
  }) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(filePath)],
        subject: subject,
        text: text,
      ),
    );
  }

  static Future<void> shareToStatus(String filePath) async {
    await shareFile(filePath);
  }

  static Future<void> shareToStories(String filePath) async {
    await shareFile(filePath);
  }
}
