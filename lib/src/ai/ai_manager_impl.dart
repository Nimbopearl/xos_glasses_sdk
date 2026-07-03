/// AI Manager implementation (internal).
/// Now with proper response parsing via CommandTransmitter.
library ai_manager_impl;

import 'package:xos_glasses_sdk/src/models/models.dart';
import '../command/command_transmitter_impl.dart';
import 'ai_manager.dart';

class AIManagerImpl implements AIManager {
  final CommandTransmitterImpl _command;
  AIManagerImpl(this._command);

  @override
  Future<AIConfig> getAIConfig() async {
    final resp = await _command.sendAndWait(
      {'type': 'get_ai_config'}, 'ai_config',
      timeout: const Duration(seconds: 5));
    if (resp != null) return AIConfig.fromMap(resp);
    return const AIConfig();
  }

  @override
  Future<bool> setAIConfig(AIConfig config) async {
    final resp = await _command.sendAndWait({
      'type': 'sync_ai_config',
      ...config.toMap(),
    }, 'success', timeout: const Duration(seconds: 5));
    return resp?['success'] == true;
  }

  @override
  Future<QuickCenterConfig> getQuickCenterConfig() async {
    final resp = await _command.sendAndWait(
      {'type': 'quick_center_config'}, 'quick_center_config',
      timeout: const Duration(seconds: 5));
    if (resp != null) {
      return QuickCenterConfig(
        triggerWords: (resp['trigger_words'] as List?)
            ?.map((w) => w.toString())
            .toList() ?? [],
        viewportX: resp['x'] as int?,
        viewportY: resp['y'] as int?,
        viewportW: resp['w'] as int?,
        viewportH: resp['h'] as int?,
      );
    }
    return const QuickCenterConfig();
  }

  @override
  Future<bool> setQuickCenterConfig(QuickCenterConfig config) async {
    final resp = await _command.sendAndWait({
      'type': 'quick_center_config',
      'trigger_words': config.triggerWords,
      if (config.viewportX != null) 'x': config.viewportX,
      if (config.viewportY != null) 'y': config.viewportY,
      if (config.viewportW != null) 'w': config.viewportW,
      if (config.viewportH != null) 'h': config.viewportH,
    }, 'success', timeout: const Duration(seconds: 5));
    return resp?['success'] == true;
  }

  @override
  void dispose() {}
}
