import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Prompts Google Play's native In-App Review dialog only after a genuine
/// success milestone (completed sine sweep or exported PNG/CSV/FRD), never on launch.
class ReviewService {
  ReviewService._();

  static const _promptedKey = 'spectral_scan_pro_review_prompted_v1';
  static const _actionsKey = 'spectral_scan_pro_success_actions_v1';

  static Future<void> recordSuccessAction() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_promptedKey) == true) return;

      final count = (prefs.getInt(_actionsKey) ?? 0) + 1;
      await prefs.setInt(_actionsKey, count);
      if (count < 2) return;

      final review = InAppReview.instance;
      if (await review.isAvailable()) {
        await review.requestReview();
        await prefs.setBool(_promptedKey, true);
      }
    } catch (_) {}
  }
}
