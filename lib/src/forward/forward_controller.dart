/// Forward Controller (internal)
///
/// GPS location forwarding, notification push, navigation control,
/// reminder sync, and translation management.
library forward_controller;

import 'package:xos_glasses_sdk/src/models/models.dart';

/// Internal forwarding services interface.
abstract class ForwardController {
  /// Send GPS location data.
  Future<bool> sendGPS({
    required double lat,
    required double lng,
    double? accuracy,
    double? speed,
    double? bearing,
  });

  /// Push a notification to the glasses.
  Future<bool> sendNotification({
    required String title,
    required String content,
    String? appName,
    String? packageName,
  });

  /// Start navigation session.
  Future<bool> startNavigation();

  /// End navigation session.
  Future<bool> endNavigation();

  /// Set navigation display mode.
  Future<bool> setNavigationDisplayMode(NavigationMode mode);

  /// Sync reminders.
  Future<bool> syncReminders(List<Reminder> reminders);

  /// Start translation.
  Future<bool> startTranslation({
    String sourceLang = 'auto',
    String targetLang = 'en',
  });

  /// Stop translation.
  Future<bool> stopTranslation();

  /// Update translation display style.
  Future<bool> updateTranslationStyle({
    String? sourceTextColor,
    String? targetTextColor,
    int? sourceFontSize,
    int? targetFontSize,
  });

  /// Get translation status.
  Future<TranslationStatus> getTranslationStatus();

  /// Stream of translation results.
  Stream<TranslationResult> get onTranslationResult;

  /// Release resources.
  void dispose();
}
