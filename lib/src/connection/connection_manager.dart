/// BLE Connection Manager (internal)
///
/// Handles BLE scanning, connection, service discovery,
/// handshake, heartbeat, auto-reconnect, and disconnection.
library connection_manager;

import '../models/models.dart';

/// Internal connection manager interface.
///
/// Third-party developers should NOT use this directly;
/// use [XOSGlassesSDK] methods instead.
abstract class ConnectionManager {
  /// Initialize the BLE stack and request permissions.
  Future<bool> initialize();

  /// Start scanning for glasses devices.
  Future<void> startDiscovery();

  /// Stop scanning.
  Future<void> stopDiscovery();

  /// Whether a scan is active.
  bool get isScanning;

  /// Connect to a device by its hardware ID.
  Future<bool> connect(String deviceId);

  /// Disconnect from the current device.
  Future<void> disconnect();

  /// Whether connected.
  bool get isConnected;

  /// Whether reconnecting.
  bool get isReconnecting;

  /// Whether connection permanently failed.
  bool get isConnectionFailed;

  /// Connection state stream.
  Stream<ConnectionStateInfo> get onConnectionStateChanged;

  /// Auto-reconnect control.
  void enableAutoReconnect(String deviceId);
  void disableAutoReconnect();
  void updatePairedDeviceId(String newDeviceId);

  /// Get system-paired BLE devices.
  Future<List<DiscoveredDevice>> getSystemPairedDevices();

  /// Check if classic Bluetooth is paired.
  Future<bool> isClassicBluetoothPaired();

  /// Open Bluetooth settings.
  Future<void> openBluetoothSettings();

  /// Release resources.
  void dispose();
}
