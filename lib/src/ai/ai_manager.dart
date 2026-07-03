/// AI Manager (internal)
///
/// AI configuration sync, voice/visual AI settings, quick center trigger words.
library ai_manager;

import 'package:xos_glasses_sdk/src/models/models.dart';

/// Internal AI configuration interface.
abstract class AIManager {
  /// Get current AI configuration.
  Future<AIConfig> getAIConfig();

  /// Sync AI configuration to device.
  Future<bool> setAIConfig(AIConfig config);

  /// Get quick center configuration.
  Future<QuickCenterConfig> getQuickCenterConfig();

  /// Set quick center configuration.
  Future<bool> setQuickCenterConfig(QuickCenterConfig config);

  /// Release resources.
  void dispose();
}
