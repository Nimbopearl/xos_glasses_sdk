/// Command Transmitter implementation (internal).
///
/// Sends BLE commands and matches responses by type correlation.
/// Provides typed send methods for each command category.
library command_transmitter_impl;

import 'dart:async';


import '../connection/ble_transport.dart';
import 'command_transmitter.dart';

/// Maps request command types to expected response type patterns
const Map<String, List<String>> _responseTypes = {
  'scan_wifi': ['scan_wifi', 'networks'],
  'connect_wifi': ['connect_wifi'],
  'get_wifi_status': ['wifi_status', 'wifi_connected'],
  'get_settings': ['settings', 'display_settings'],
  'set_brightness': ['brightness', 'success'],
  'set_volume': ['volume', 'success'],
  'set_sleep_timeout': ['sleep_timeout', 'success'],
  'get_ai_config': ['ai_config'],
  'quick_center_config': ['quick_center_config'],
  'capture_photo': ['photo_captured'],
  'start_recording': ['recording_started'],
  'stop_recording': ['recording_stopped'],
  'get_recording_duration': ['recording_duration'],
  'request_file_list': ['file_list_response'],
  'request_file_count': ['file_count'],
  'request_transfer': ['file_transfer_info'],
  'ble_transfer': ['ble_transfer_ack'],
  'get_translation_status': ['translation_status'],
  'get_bluetooth_tethering_status': ['bluetooth_tethering'],
  'get_bluetooth_devices': ['bluetooth_devices'],
  'get_saved_wifi_networks': ['saved_wifi_networks'],
  'get_wfd_info': ['wfd_info', 'wfd_info_response'],
  'ping': ['pong'],
  'handshake': ['handshake_response'],
  'get_status': ['status'],
};

class CommandTransmitterImpl implements CommandTransmitter {
  final BleTransport _transport;
  StreamSubscription<Map<String, dynamic>>? _msgSub;

  /// Active response waiters: keyed by expected type
  final Map<String, Completer<Map<String, dynamic>?>> _waiters = {};
  Timer? _cleanupTimer;

  CommandTransmitterImpl(this._transport) {
    _msgSub = _transport.onMessage.listen(_onMessage);
  }

  void _onMessage(Map<String, dynamic> message) {
    // Check if any waiter matches this message
    final msgType = message['type'] as String? ?? '';

    // Try exact match first
    if (_waiters.containsKey(msgType)) {
      _waiters.remove(msgType)?.complete(message);
      return;
    }

    // Try partial match (e.g., scan_wifi response has 'networks' field)
    for (final entry in Map.of(_waiters).entries) {
      final expected = entry.key;
      // Check if message contains the expected key as a field
      if (message.containsKey(expected)) {
        _waiters.remove(expected)!.complete(message);
        return;
      }
      // Check if message type matches expected pattern
      if (msgType.contains(expected) || expected.contains(msgType)) {
        _waiters.remove(expected)!.complete(message);
        return;
      }
    }

    // If the message has fields indicating it's a response (success/error),
    // and there's a pending generic waiter
    if (message.containsKey('success') && _waiters.containsKey('_any_success_')) {
      _waiters.remove('_any_success_')!.complete(message);
      return;
    }
  }

  /// Find expected response types for a command
  List<String> _expectedTypes(Map<String, dynamic> command) {
    final type = command['type'] as String?;
    final shortType = command['t'] as String?;
    final key = type ?? shortType ?? '';
    return _responseTypes[key] ?? ['_any_success_'];
  }

  // ============================================================
  // Send with response matching
  // ============================================================

  @override
  Stream<Map<String, dynamic>> get onMessage => _transport.onMessage;

  @override
  Future<Map<String, dynamic>?> sendCommand(
    Map<String, dynamic> command, {
    int maxRetries = 2,
    bool useShortProtocol = true,
    bool withoutResponse = false,
  }) async {
    if (withoutResponse) {
      final sent = await _transport.sendCommand(command,
          maxRetries: maxRetries, useShortProtocol: useShortProtocol);
      return sent ? {'success': true} : null;
    }

    // Determine expected response types
    final expectedTypes = _expectedTypes(command);

    // Create waiters for each possible response type
    for (final expectedType in expectedTypes) {
      // Cancel any existing waiter for this type
      _waiters[expectedType]?.complete();
      _waiters[expectedType] = Completer<Map<String, dynamic>>();
    }

    // Send the command
    final sent = await _transport.sendCommand(command,
        maxRetries: maxRetries, useShortProtocol: useShortProtocol);
    if (!sent) {
      // Clean up waiters
      for (final t in expectedTypes) {
        _waiters.remove(t);
      }
      return null;
    }

    // Wait for any matching response
    try {
      final response = await Future.any(expectedTypes.map((t) {
        final completer = _waiters[t]!;
        return completer.future.timeout(
          const Duration(seconds: 5),
          onTimeout: () {
            _waiters.remove(t);
            return <String, dynamic>{'success': false, 'error': 'timeout'};
          },
        );
      }));

      // Clean up remaining waiters
      for (final t in expectedTypes) {
        _waiters.remove(t);
      }

      return response;
    } catch (e) {
      // Clean up
      for (final t in expectedTypes) {
        _waiters.remove(t);
      }
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Send a command and expect a specific response type (used by modules)
  Future<Map<String, dynamic>?> sendAndWait(
    Map<String, dynamic> command,
    String expectedResponseType, {
    int maxRetries = 2,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    // Cancel any existing waiter
    _waiters[expectedResponseType]?.complete();
    _waiters[expectedResponseType] = Completer<Map<String, dynamic>>();

    final sent = await _transport.sendCommand(command, maxRetries: maxRetries);
    if (!sent) {
      _waiters.remove(expectedResponseType);
      return null;
    }

    try {
      return await _waiters[expectedResponseType]!.future.timeout(timeout,
          onTimeout: () {
        _waiters.remove(expectedResponseType);
        return {'success': false, 'error': 'timeout'};
      });
    } catch (e) {
      _waiters.remove(expectedResponseType);
      return {'success': false, 'error': e.toString()};
    }
  }

  @override
  int get mtu => 20;

  @override
  bool get isSendingChunked => _transport.isSendingChunked;

  @override
  void dispose() {
    _msgSub?.cancel();
    for (final c in _waiters.values) {
      c.complete({'success': false, 'error': 'disposed'});
    }
    _waiters.clear();
    _cleanupTimer?.cancel();
  }
}
