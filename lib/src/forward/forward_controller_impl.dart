/// Forward Controller implementation (internal).
/// Now with proper response parsing.
library forward_controller_impl;

import 'dart:async';
import 'package:xos_glasses_sdk/src/models/models.dart';
import '../connection/ble_transport.dart';
import '../command/command_transmitter_impl.dart';
import 'forward_controller.dart';

class ForwardControllerImpl implements ForwardController {
  final BleTransport _transport;
  final CommandTransmitterImpl _command;
  final _translationController = StreamController<TranslationResult>.broadcast();
  StreamSubscription? _msgSub;

  ForwardControllerImpl(this._transport, this._command) {
    _msgSub = _transport.onMessage.listen(_onMessage);
  }

  void _onMessage(Map<String, dynamic> msg) {
    if (msg['source_text'] != null && msg['target_text'] != null) {
      _translationController.add(TranslationResult(
        sourceText: msg['source_text'] as String,
        targetText: msg['target_text'] as String,
        sourceLang: msg['source_lang'] as String?,
        targetLang: msg['target_lang'] as String?,
      ));
    }
  }

  @override
  Future<bool> sendGPS({
    required double lat, required double lng,
    double? accuracy, double? speed, double? bearing,
  }) =>
      _transport.sendCommand({'type': 'gps_data', 'lat': lat, 'lng': lng,
        if (accuracy != null) 'accuracy': accuracy,
        if (speed != null) 'speed': speed,
        if (bearing != null) 'bearing': bearing,
      });

  @override
  Future<bool> sendNotification({
    required String title, required String content,
    String? appName, String? packageName,
  }) =>
      _transport.sendCommand({'type': 'notification', 'title': title, 'content': content,
        if (appName != null) 'appName': appName,
        if (packageName != null) 'packageName': packageName,
      });

  @override
  Future<bool> startNavigation() async {
    final resp = await _command.sendAndWait(
      {'type': 'navigation_start'}, 'success',
      timeout: const Duration(seconds: 5));
    return resp?['success'] == true;
  }

  @override
  Future<bool> endNavigation() async {
    final resp = await _command.sendAndWait(
      {'type': 'navigation_end'}, 'success',
      timeout: const Duration(seconds: 3));
    return resp?['success'] == true;
  }

  @override
  Future<bool> setNavigationDisplayMode(NavigationMode mode) async {
    final resp = await _command.sendAndWait({
      'type': 'navigation_display_mode', 'mode': mode.name,
    }, 'success', timeout: const Duration(seconds: 3));
    return resp?['success'] == true;
  }

  @override
  Future<bool> syncReminders(List<Reminder> reminders) async {
    final resp = await _command.sendAndWait({
      'type': 'sync_reminders',
      'reminders': reminders.map((r) => r.toMap()).toList(),
    }, 'success', timeout: const Duration(seconds: 5));
    return resp?['success'] == true;
  }

  @override
  Future<bool> startTranslation({
    String sourceLang = 'auto', String targetLang = 'en',
  }) async {
    final resp = await _command.sendAndWait({
      'type': 'start_translation',
      'source_lang': sourceLang, 'target_lang': targetLang,
    }, 'success', timeout: const Duration(seconds: 5));
    return resp?['success'] == true;
  }

  @override
  Future<bool> stopTranslation() async {
    final resp = await _command.sendAndWait(
      {'type': 'stop_translation'}, 'success',
      timeout: const Duration(seconds: 3));
    return resp?['success'] == true;
  }

  @override
  Future<bool> updateTranslationStyle({
    String? sourceTextColor, String? targetTextColor,
    int? sourceFontSize, int? targetFontSize,
  }) async {
    final resp = await _command.sendAndWait({
      'type': 'update_translation_style',
      if (sourceTextColor != null) 'source_color': sourceTextColor,
      if (targetTextColor != null) 'target_color': targetTextColor,
      if (sourceFontSize != null) 'source_font_size': sourceFontSize,
      if (targetFontSize != null) 'target_font_size': targetFontSize,
    }, 'success', timeout: const Duration(seconds: 3));
    return resp?['success'] == true;
  }

  @override
  Future<TranslationStatus> getTranslationStatus() async {
    final resp = await _command.sendAndWait(
      {'type': 'get_translation_status'}, 'translation_status',
      timeout: const Duration(seconds: 5));
    if (resp != null) {
      return TranslationStatus(
        isActive: resp['is_active'] == true,
        sourceLang: resp['source_lang'] as String? ?? 'auto',
        targetLang: resp['target_lang'] as String? ?? 'en',
      );
    }
    return const TranslationStatus();
  }

  @override
  Stream<TranslationResult> get onTranslationResult =>
      _translationController.stream;

  @override
  void dispose() {
    _msgSub?.cancel();
    _translationController.close();
  }
}
