/// Settings Manager (internal)
///
/// Display settings, audio control, WiFi management,
/// Bluetooth tethering, Bluetooth peripherals, and system commands.
library settings_manager;

import 'package:xos_glasses_sdk/src/models/models.dart';

/// Internal settings management interface.
abstract class SettingsManager {
  // ---- Display ----
  Future<bool> setBrightness(int level);
  Future<bool> setSleepTimeout(int seconds);
  Future<bool> setDisplayDistance(int centimeters);
  Future<bool> setRgbRatio({required int red, required int green, required int blue});
  Future<bool> setDesktopViewport({required int x, required int y, required int w, required int h});
  Future<bool> resetDesktopViewport();
  Future<DisplaySettings> getDisplaySettings();

  // ---- Audio ----
  Future<bool> setVolume(int level);

  // ---- WiFi ----
  Future<List<WiFiNetwork>> scanWiFiNetworks();
  Future<bool> connectWiFi(String ssid, String password);
  Future<bool> disconnectWiFi();
  Future<List<WiFiNetwork>> getSavedWiFiNetworks();
  Future<bool> connectSavedWiFi(String ssid);
  Future<bool> forgetWiFiNetwork(String ssid);

  // ---- Bluetooth Tethering ----
  Future<bool> enableBluetoothTethering();
  Future<bool> disableBluetoothTethering();
  Future<bool> isBluetoothTetheringEnabled();

  // ---- Bluetooth Peripherals ----
  Future<bool> connectBluetoothAudio(String address);
  Future<bool> hidKeyBack();
  Future<bool> hidKeyHome();
  Future<bool> hidKeyEnter();
  Future<bool> hidKeyRecent();
  Future<bool> hidMouseMove({required int x, required int y});
  Future<bool> hidMouseClick({String button = 'left'});
  Future<List<PairedDevice>> getGlassesBluetoothDevices();

  // ---- Device Info ----
  Future<DeviceInfo> getDeviceInfo();
  Stream<DeviceInfo> get onDeviceInfoChanged;
  DeviceInfo? get currentDeviceInfo;
  Future<int> getBatteryLevel();
  Future<bool> isCharging();
  Future<WiFiStatus> getWiFiStatus();
  Stream<WiFiStatus> get onWiFiStatusChanged;
  Future<String?> getDeviceIP();
  Stream<String?> get onDeviceIPChanged;
  Future<SoftAPInfo?> getSoftAPInfo();
  Stream<SoftAPInfo?> get onSoftAPInfoChanged;

  // ---- System ----
  Future<bool> restartGlassesApp();

  // ---- Teleprompter ----
  Stream<TeleprompterState> get onTeleprompterSync;
  Stream<TeleprompterScrollInfo> get onTeleprompterScroll;

  // ---- Pairing ----
  Future<bool> pair(String deviceId);
  Future<bool> unpair(String deviceId);
  bool get hasPairedDevice;
  PairedDevice? get pairedDevice;
  void notifySystemPairingChanged();

  /// Release resources.
  void dispose();
}
