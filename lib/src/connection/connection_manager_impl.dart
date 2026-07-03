/// Connection Manager implementation (internal).
library connection_manager_impl;

import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart' as fb;

import '../models/models.dart';
import 'connection_manager.dart';
import 'ble_transport.dart';

class ConnectionManagerImpl implements ConnectionManager {
  final BleTransport _transport;
  final MethodChannel _platformChannel =
      const MethodChannel('com.smartglasses.mobile_app/foreground_service');

  bool _autoReconnectEnabled = false;
  String? _autoReconnectDeviceId;
  Timer? _reconnectTimer;
  static const Duration _reconnectInterval = Duration(seconds: 15);

  ConnectionManagerImpl(this._transport) {
    _transport.onConnectionStateChanged.listen(_onStateChanged);
  }

  // ============================================================
  // Initialize
  // ============================================================

  @override
  Future<bool> initialize() => _transport.initialize();

  // ============================================================
  // Discovery
  // ============================================================

  @override
  Future<void> startDiscovery() => _transport.startDiscovery();

  @override
  Future<void> stopDiscovery() => _transport.stopDiscovery();

  @override
  bool get isScanning => _transport.isScanning;

  // ============================================================
  // System Paired Devices
  // ============================================================

  @override
  Future<List<DiscoveredDevice>> getSystemPairedDevices() async {
    try {
      final devices = await fb.FlutterBluePlus.systemDevices;
      return devices.map((d) => DiscoveredDevice(
            deviceId: d.remoteId.toString(),
            name: d.platformName,
            rssi: -1,
            isPaired: true,
          )).toList();
    } catch (_) {
      return [];
    }
  }

  // ============================================================
  // Connection
  // ============================================================

  @override
  Future<bool> connect(String deviceId) async {
    try {
      final devices = await fb.FlutterBluePlus.systemDevices;
      final device = devices.cast<fb.BluetoothDevice?>().firstWhere(
            (d) => d!.remoteId.toString() == deviceId,
            orElse: () => null,
          );
      if (device == null) return false;
      return await _transport.connect(device);
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> disconnect() => _transport.disconnect();

  @override
  bool get isConnected => _transport.isConnected;

  @override
  bool get isReconnecting => _transport.isReconnecting;

  @override
  bool get isConnectionFailed => _transport.isConnectionFailed;

  @override
  Stream<ConnectionStateInfo> get onConnectionStateChanged =>
      _transport.onConnectionStateChanged;

  // ============================================================
  // Auto Reconnect
  // ============================================================

  @override
  void enableAutoReconnect(String deviceId) {
    _autoReconnectEnabled = true;
    _autoReconnectDeviceId = deviceId;
  }

  @override
  void disableAutoReconnect() {
    _autoReconnectEnabled = false;
    _autoReconnectDeviceId = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }

  @override
  void updatePairedDeviceId(String newDeviceId) {
    _autoReconnectDeviceId = newDeviceId;
  }

  void _onStateChanged(ConnectionStateInfo state) {
    if (state.state == ConnectionState.disconnected && _autoReconnectEnabled) {
      _startReconnect();
    }
  }

  void _startReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(_reconnectInterval, _attemptReconnect);
  }

  Future<void> _attemptReconnect() async {
    if (!_autoReconnectEnabled || _autoReconnectDeviceId == null) return;
    await _transport.startDiscovery(
      autoReconnect: true,
      expectedDeviceId: _autoReconnectDeviceId,
    );
  }

  // ============================================================
  // Classic Bluetooth
  // ============================================================

  @override
  Future<bool> isClassicBluetoothPaired() async => false;

  @override
  Future<void> openBluetoothSettings() async {
    try {
      await _platformChannel.invokeMethod('openBluetoothSettings');
    } catch (_) {}
  }

  // ============================================================
  // Cleanup
  // ============================================================

  @override
  void dispose() {
    disableAutoReconnect();
    _transport.dispose();
  }
}
