/// XOS Glasses SDK — Internal Implementation (real, not stub).
library xos_glasses_sdk_impl;

import 'package:flutter/foundation.dart';
import 'package:xos_glasses_sdk/xos_glasses_sdk.dart';

import 'connection/ble_transport.dart';
import 'connection/connection_manager_impl.dart';
import 'command/command_transmitter_impl.dart';
import 'file/file_transfer_impl.dart';
import 'media/media_controller_impl.dart';
import 'ai/ai_manager_impl.dart';
import 'forward/forward_controller_impl.dart';
import 'settings/settings_manager_impl.dart';

class XOSGlassesSDKImpl extends XOSGlassesSDK {
  late final BleTransport _transport;
  late final ConnectionManagerImpl _connection;
  late final CommandTransmitterImpl _command;
  late final FileTransferChannelImpl _file;
  late final MediaControllerImpl _media;
  late final AIManagerImpl _ai;
  late final ForwardControllerImpl _forward;
  late final SettingsManagerImpl _settings;

  final GlassesSDKConfig _config;
  bool _debugMode = false;

  XOSGlassesSDKImpl({GlassesSDKConfig? config})
      : _config = config ?? const GlassesSDKConfig();

  static Future<XOSGlassesSDK> init({GlassesSDKConfig? config}) async {
    final sdk = XOSGlassesSDKImpl(config: config);
    sdk._transport = BleTransport();
    sdk._command = CommandTransmitterImpl(sdk._transport);
    sdk._connection = ConnectionManagerImpl(sdk._transport);
    sdk._file = FileTransferChannelImpl(sdk._transport, sdk._command);
    sdk._media = MediaControllerImpl(sdk._transport, sdk._command);
    sdk._ai = AIManagerImpl(sdk._command);
    sdk._forward = ForwardControllerImpl(sdk._transport, sdk._command);
    sdk._settings = SettingsManagerImpl(sdk._transport, sdk._command);
    await sdk._connection.initialize();
    return sdk;
  }

  @override
  Future<void> dispose() async {
    _command.dispose();
    _connection.dispose();
    _file.dispose();
    _media.dispose();
    _ai.dispose();
    _forward.dispose();
    _settings.dispose();
  }

  @override
  String get sdkVersion => '0.0.1';

  @override
  void setDebugMode(bool enabled) => _debugMode = enabled;

  void _debugLog(String msg) {
    if (_debugMode || _config.enableDebugLog) debugPrint('[XOS_SDK] $msg');
  }

  // ============================================================
  // Discovery
  // ============================================================

  @override
  Future<void> startDiscovery() => _connection.startDiscovery();
  @override
  Future<void> stopDiscovery() => _connection.stopDiscovery();
  @override
  bool get isScanning => _connection.isScanning;
  @override
  Stream<DiscoveredDevice> get onDeviceDiscovered => _transport.onDeviceDiscovered;
  @override
  Future<List<PairedDevice>> getSystemPairedDevices() {
    // Convert DiscoveredDevice list to PairedDevice list
    return _connection.getSystemPairedDevices().then(
          (devices) => devices.map((d) => PairedDevice(
                deviceId: d.deviceId,
                name: d.name,
                isClassicPaired: false,
              )).toList(),
        );
  }

  // ============================================================
  // Pairing
  // ============================================================

  @override
  Future<bool> pair(String deviceId) => _settings.pair(deviceId);
  @override
  Future<bool> unpair(String deviceId) => _settings.unpair(deviceId);
  @override
  bool get hasPairedDevice => _settings.hasPairedDevice;
  @override
  PairedDevice? get pairedDevice => _settings.pairedDevice;
  @override
  void notifySystemPairingChanged() => _settings.notifySystemPairingChanged();

  // ============================================================
  // Connection
  // ============================================================

  @override
  Future<bool> connect(String deviceId) => _connection.connect(deviceId);
  @override
  Future<bool> connectToPairedDevice() async {
    final d = _settings.pairedDevice;
    if (d == null) return false;
    return _connection.connect(d.deviceId);
  }
  @override
  Future<void> disconnect() => _connection.disconnect();
  @override
  bool get isConnected => _connection.isConnected;
  @override
  bool get isReconnecting => _connection.isReconnecting;
  @override
  bool get isConnectionFailed => _connection.isConnectionFailed;
  @override
  Stream<ConnectionStateInfo> get onConnectionStateChanged => _connection.onConnectionStateChanged;
  @override
  DiscoveredDevice? get connectedDevice => throw UnimplementedError();
  @override
  String? get deviceDisplayName => _settings.currentDeviceInfo?.deviceModel;

  // ============================================================
  // Auto Reconnect
  // ============================================================

  @override
  void enableAutoReconnect(String deviceId) => _connection.enableAutoReconnect(deviceId);
  @override
  void disableAutoReconnect() => _connection.disableAutoReconnect();
  @override
  void updatePairedDeviceId(String newDeviceId) => _connection.updatePairedDeviceId(newDeviceId);

  // ============================================================
  // Device Info
  // ============================================================

  @override
  DeviceInfo? get deviceInfo => _settings.currentDeviceInfo;
  @override
  Stream<DeviceInfo> get onDeviceInfoChanged => _settings.onDeviceInfoChanged;
  @override
  Future<int> getBatteryLevel() => _settings.getBatteryLevel();
  @override
  Future<bool> isCharging() => _settings.isCharging();
  @override
  Future<WiFiStatus> getWiFiStatus() => _settings.getWiFiStatus();
  @override
  Stream<WiFiStatus> get onWiFiStatusChanged => _settings.onWiFiStatusChanged;
  @override
  Future<String?> getDeviceIP() => _settings.getDeviceIP();
  @override
  Stream<String?> get onDeviceIPChanged => _settings.onDeviceIPChanged;
  @override
  Future<SoftAPInfo?> getSoftAPInfo() => _settings.getSoftAPInfo();
  @override
  Stream<SoftAPInfo?> get onSoftAPInfoChanged => _settings.onSoftAPInfoChanged;

  // ============================================================
  // Display
  // ============================================================

  @override
  Future<bool> setBrightness(int level) => _settings.setBrightness(level);
  @override
  Future<bool> setSleepTimeout(int seconds) => _settings.setSleepTimeout(seconds);
  @override
  Future<bool> setDisplayDistance(int centimeters) => _settings.setDisplayDistance(centimeters);
  @override
  Future<bool> setRgbRatio({required int red, required int green, required int blue}) =>
      _settings.setRgbRatio(red: red, green: green, blue: blue);
  @override
  Future<bool> setDesktopViewport({required int x, required int y, required int w, required int h}) =>
      _settings.setDesktopViewport(x: x, y: y, w: w, h: h);
  @override
  Future<bool> resetDesktopViewport() => _settings.resetDesktopViewport();
  @override
  Future<DisplaySettings> getDisplaySettings() => _settings.getDisplaySettings();

  // ============================================================
  // Audio
  // ============================================================

  @override
  Future<bool> setVolume(int level) => _settings.setVolume(level);

  // ============================================================
  // WiFi
  // ============================================================

  @override
  Future<List<WiFiNetwork>> scanWiFiNetworks() => _settings.scanWiFiNetworks();
  @override
  Future<bool> connectWiFi(String ssid, String password) => _settings.connectWiFi(ssid, password);
  @override
  Future<bool> disconnectWiFi() => _settings.disconnectWiFi();
  @override
  Future<List<WiFiNetwork>> getSavedWiFiNetworks() => _settings.getSavedWiFiNetworks();
  @override
  Future<bool> connectSavedWiFi(String ssid) => _settings.connectSavedWiFi(ssid);
  @override
  Future<bool> forgetWiFiNetwork(String ssid) => _settings.forgetWiFiNetwork(ssid);

  // ============================================================
  // Bluetooth Tethering
  // ============================================================

  @override
  Future<bool> enableBluetoothTethering() => _settings.enableBluetoothTethering();
  @override
  Future<bool> disableBluetoothTethering() => _settings.disableBluetoothTethering();
  @override
  Future<bool> isBluetoothTetheringEnabled() => _settings.isBluetoothTetheringEnabled();

  // ============================================================
  // Camera & Recording
  // ============================================================

  @override
  Future<String?> capturePhoto() => _media.capturePhoto();
  @override
  Future<bool> startRecording() => _media.startRecording();
  @override
  Future<bool> stopRecording() => _media.stopRecording();
  @override
  Future<RecordingStatus> getRecordingStatus() => _media.getRecordingStatus();
  @override
  Stream<RecordingStatus> get onRecordingStatusChanged => _media.onRecordingStatusChanged;
  @override
  Future<bool> launchCamera() => _media.launchCamera();
  @override
  Future<bool> closeCamera() => _media.closeCamera();

  // ============================================================
  // File
  // ============================================================

  @override
  Future<void> fetchFileList() => _file.requestFileList();
  @override
  Future<int> fetchFileCount() => _file.requestFileCount();
  @override
  Future<FileTransferTask> startDownload({required List<String> fileIds}) =>
      _file.startDownload(fileIds: fileIds);
  @override
  Future<FileTransferTask> startUpload(String localFilePath) =>
      _file.startUpload(localFilePath);
  @override
  Future<bool> cancelTransfer(String taskId) => _file.cancelTransfer(taskId);
  @override
  List<FileTransferTask> get activeTransfers => _file.activeTransfers;
  @override
  Stream<List<GlassesFile>> get onFileListReceived => _file.onFileList;
  @override
  Stream<int> get onFileCountReceived => _file.onFileCount;
  @override
  Stream<FileTransferTask> get onTransferUpdated => _file.onTransferUpdated;

  // ============================================================
  // Teleprompter
  // ============================================================

  @override
  Future<bool> sendTeleprompterFile(String localFilePath) =>
      _file.sendTeleprompterFile(localFilePath);
  @override
  Stream<TeleprompterState> get onTeleprompterSync => _settings.onTeleprompterSync;
  @override
  Stream<TeleprompterScrollInfo> get onTeleprompterScroll => _settings.onTeleprompterScroll;

  // ============================================================
  // Casting
  // ============================================================

  @override
  Future<bool> startMediaCasting({required String mediaPath, CastProtocol? protocol, bool fullscreen = false, bool soundEnabled = true}) =>
      _media.startMediaCasting(mediaPath: mediaPath, protocol: protocol, fullscreen: fullscreen, soundEnabled: soundEnabled);
  @override
  Future<bool> startScreenMirroring() => _media.startScreenMirroring();
  @override
  Future<bool> stopCasting() => _media.stopCasting();

  // ============================================================
  // Translation
  // ============================================================

  @override
  Future<bool> startTranslation({String sourceLang = 'auto', String targetLang = 'en'}) =>
      _forward.startTranslation(sourceLang: sourceLang, targetLang: targetLang);
  @override
  Future<bool> stopTranslation() => _forward.stopTranslation();
  @override
  Future<bool> updateTranslationStyle({String? sourceTextColor, String? targetTextColor, int? sourceFontSize, int? targetFontSize}) =>
      _forward.updateTranslationStyle(sourceTextColor: sourceTextColor, targetTextColor: targetTextColor, sourceFontSize: sourceFontSize, targetFontSize: targetFontSize);
  @override
  Future<TranslationStatus> getTranslationStatus() => _forward.getTranslationStatus();
  @override
  Stream<TranslationResult> get onTranslationResult => _forward.onTranslationResult;

  // ============================================================
  // AI
  // ============================================================

  @override
  Future<AIConfig> getAIConfig() => _ai.getAIConfig();
  @override
  Future<bool> setAIConfig(AIConfig config) => _ai.setAIConfig(config);
  @override
  Future<QuickCenterConfig> getQuickCenterConfig() => _ai.getQuickCenterConfig();
  @override
  Future<bool> setQuickCenterConfig(QuickCenterConfig config) => _ai.setQuickCenterConfig(config);

  // ============================================================
  // Forward
  // ============================================================

  @override
  Future<bool> sendGPS({required double lat, required double lng, double? accuracy, double? speed, double? bearing}) =>
      _forward.sendGPS(lat: lat, lng: lng, accuracy: accuracy, speed: speed, bearing: bearing);
  @override
  Future<bool> sendNotification({required String title, required String content, String? appName, String? packageName}) =>
      _forward.sendNotification(title: title, content: content, appName: appName, packageName: packageName);
  @override
  Future<bool> startNavigation() => _forward.startNavigation();
  @override
  Future<bool> endNavigation() => _forward.endNavigation();
  @override
  Future<bool> setNavigationDisplayMode(NavigationMode mode) => _forward.setNavigationDisplayMode(mode);
  @override
  Future<bool> syncReminders(List<Reminder> reminders) => _forward.syncReminders(reminders);

  // ============================================================
  // System
  // ============================================================

  @override
  Future<bool> restartGlassesApp() => _settings.restartGlassesApp();
  @override
  Future<void> openBluetoothSettings() => _connection.openBluetoothSettings();
  @override
  Future<bool> isClassicBluetoothPaired() => _connection.isClassicBluetoothPaired();
  @override
  Future<List<PairedDevice>> getGlassesBluetoothDevices() => _settings.getGlassesBluetoothDevices();

  // ============================================================
  // Bluetooth Peripherals
  // ============================================================

  @override
  Future<bool> connectBluetoothAudio(String address) => _settings.connectBluetoothAudio(address);
  @override
  Future<bool> hidKeyBack() => _settings.hidKeyBack();
  @override
  Future<bool> hidKeyHome() => _settings.hidKeyHome();
  @override
  Future<bool> hidKeyEnter() => _settings.hidKeyEnter();
  @override
  Future<bool> hidKeyRecent() => _settings.hidKeyRecent();
  @override
  Future<bool> hidMouseMove({required int x, required int y}) => _settings.hidMouseMove(x: x, y: y);
  @override
  Future<bool> hidMouseClick({String button = 'left'}) => _settings.hidMouseClick(button: button);

  // ============================================================
  // Advanced
  // ============================================================

  @override
  Stream<Map<String, dynamic>> get onRawMessage => _transport.onMessage;
  @override
  Future<Map<String, dynamic>?> sendRawCommand(Map<String, dynamic> command, {int maxRetries = 2}) =>
      _command.sendCommand(command, maxRetries: maxRetries);
}
