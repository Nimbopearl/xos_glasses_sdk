/// XOS Glasses SDK
///
/// A Flutter package for controlling XOS smart glasses via BLE.
/// Provides device discovery, pairing, connection management,
/// file transfer, media control, AI configuration, and more.
///
/// ## Quick Start
///
/// ```dart
/// final sdk = await XOSGlassesSDK.init();
///
/// // Discover devices
/// sdk.onDeviceDiscovered.listen((device) => print(device.name));
/// await sdk.startDiscovery();
///
/// // Connect
/// await sdk.connect('device_id');
///
/// // Control
/// await sdk.setBrightness(80);
/// await sdk.capturePhoto();
/// ```
library xos_glasses_sdk;

// Public models
export 'src/models/models.dart';

import 'dart:async';
import 'src/models/models.dart';

/// Main entry point for XOS Glasses SDK.
///
/// All communication with XOS smart glasses is done through this class.
/// Third-party developers should never need to interact with BLE directly.
abstract class XOSGlassesSDK {
  // ============================================================
  // Lifecycle
  // ============================================================

  /// Initialize the SDK.
  ///
  /// Requests necessary permissions (Bluetooth, Location),
  /// registers platform channels, and prepares the BLE stack.
  static Future<XOSGlassesSDK> init({GlassesSDKConfig? config}) {
    throw UnimplementedError('XOSGlassesSDK.init() is implemented by the internal class');
  }

  /// Release all SDK resources.
  ///
  /// Disconnects from device, closes streams, and releases BLE resources.
  /// Call when the app no longer needs glasses communication.
  Future<void> dispose();

  /// SDK version string
  String get sdkVersion;

  /// Enable or disable verbose debug logging
  void setDebugMode(bool enabled);

  // ============================================================
  // Discovery
  // ============================================================

  /// Start scanning for nearby glasses devices.
  ///
  /// Discovered devices are emitted via [onDeviceDiscovered].
  /// Scanning stops automatically after [GlassesSDKConfig.scanTimeoutSeconds].
  Future<void> startDiscovery();

  /// Stop scanning for devices.
  Future<void> stopDiscovery();

  /// Whether a scan is currently active.
  bool get isScanning;

  /// Stream of discovered devices during a scan.
  Stream<DiscoveredDevice> get onDeviceDiscovered;

  /// Get a list of devices already paired in system Bluetooth settings.
  Future<List<PairedDevice>> getSystemPairedDevices();

  // ============================================================
  // Pairing
  // ============================================================

  /// Pair (bond) with a specific device.
  ///
  /// After pairing, the device will be remembered for [connectToPairedDevice].
  Future<bool> pair(String deviceId);

  /// Unpair (remove bond) from a device.
  Future<bool> unpair(String deviceId);

  /// Whether a paired device has been set.
  bool get hasPairedDevice;

  /// The currently paired device info, if any.
  PairedDevice? get pairedDevice;

  /// Notify the SDK that system Bluetooth pairings have changed.
  ///
  /// Call this when the user pairs/unpairs from system Bluetooth settings
  /// to keep the SDK's internal state synchronized.
  void notifySystemPairingChanged();

  // ============================================================
  // Connection
  // ============================================================

  /// Connect to a specific device by ID.
  ///
  /// Performs: BLE connection → service discovery → handshake → heartbeat start.
  /// Returns `true` on success, `false` on failure.
  Future<bool> connect(String deviceId);

  /// Connect to the previously paired device.
  ///
  /// Shortcut for `connect(pairedDevice.deviceId)`.
  Future<bool> connectToPairedDevice();

  /// Disconnect from the current device.
  Future<void> disconnect();

  /// Whether a device is currently connected and communication is established.
  bool get isConnected;

  /// Whether the SDK is currently attempting to reconnect.
  bool get isReconnecting;

  /// Whether the connection has permanently failed.
  bool get isConnectionFailed;

  /// Stream of connection state changes.
  Stream<ConnectionStateInfo> get onConnectionStateChanged;

  /// The connected device, or null if not connected.
  DiscoveredDevice? get connectedDevice;

  /// Human-readable display name of the connected device.
  String? get deviceDisplayName;

  // ============================================================
  // Auto Reconnect
  // ============================================================

  /// Enable automatic reconnection on unexpected disconnect.
  void enableAutoReconnect(String deviceId);

  /// Disable automatic reconnection.
  void disableAutoReconnect();

  /// Update the device ID used for auto-reconnect (e.g., after hardware SN is learned).
  void updatePairedDeviceId(String newDeviceId);

  // ============================================================
  // Device Info
  // ============================================================

  /// Full device information reported after connection.
  DeviceInfo? get deviceInfo;

  /// Stream of device info changes (battery, charging status, etc.).
  Stream<DeviceInfo> get onDeviceInfoChanged;

  /// Get current battery level (0-100).
  Future<int> getBatteryLevel();

  /// Whether the device is currently charging.
  Future<bool> isCharging();

  /// Get current WiFi status on the glasses.
  Future<WiFiStatus> getWiFiStatus();

  /// Stream of WiFi status changes.
  Stream<WiFiStatus> get onWiFiStatusChanged;

  /// Get the glasses' IP address (for file transfer via WiFi).
  Future<String?> getDeviceIP();

  /// Stream of IP address changes.
  Stream<String?> get onDeviceIPChanged;

  /// Get SoftAP / WiFi Direct connection info for file transfer.
  Future<SoftAPInfo?> getSoftAPInfo();

  /// Stream of SoftAP info changes.
  Stream<SoftAPInfo?> get onSoftAPInfoChanged;

  // ============================================================
  // Display Control
  // ============================================================

  /// Set screen brightness.
  ///
  /// [level] is 0 (min) to 100 (max).
  Future<bool> setBrightness(int level);

  /// Set sleep/idle timeout before screen turns off.
  ///
  /// [seconds] is the idle duration before sleep.
  Future<bool> setSleepTimeout(int seconds);

  /// Set display distance in centimeters.
  ///
  /// Affects font rendering size on the glasses display.
  Future<bool> setDisplayDistance(int centimeters);

  /// Set RGB color ratio for the display.
  ///
  /// Values are 0-255 for each channel.
  Future<bool> setRgbRatio({required int red, required int green, required int blue});

  /// Set desktop mode viewport (the visible area for desktop content).
  Future<bool> setDesktopViewport({
    required int x,
    required int y,
    required int w,
    required int h,
  });

  /// Reset desktop viewport to default (full screen).
  Future<bool> resetDesktopViewport();

  /// Get all current display settings.
  Future<DisplaySettings> getDisplaySettings();

  // ============================================================
  // Audio Control
  // ============================================================

  /// Set device volume.
  ///
  /// [level] is 0 (mute) to 100 (max).
  Future<bool> setVolume(int level);

  // ============================================================
  // WiFi Management
  // ============================================================

  /// Scan for nearby WiFi networks (performed by the glasses).
  Future<List<WiFiNetwork>> scanWiFiNetworks();

  /// Connect the glasses to a WiFi network.
  Future<bool> connectWiFi(String ssid, String password);

  /// Disconnect glasses from current WiFi.
  Future<bool> disconnectWiFi();

  /// Get saved WiFi networks on the glasses.
  Future<List<WiFiNetwork>> getSavedWiFiNetworks();

  /// Connect to a previously saved WiFi network.
  Future<bool> connectSavedWiFi(String ssid);

  /// Forget a saved WiFi network on the glasses.
  Future<bool> forgetWiFiNetwork(String ssid);

  // ============================================================
  // Bluetooth Tethering
  // ============================================================

  /// Enable Bluetooth tethering (PAN) on the glasses.
  ///
  /// Allows the glasses to share internet via Bluetooth.
  Future<bool> enableBluetoothTethering();

  /// Disable Bluetooth tethering.
  Future<bool> disableBluetoothTethering();

  /// Check if Bluetooth tethering is currently active.
  Future<bool> isBluetoothTetheringEnabled();

  // ============================================================
  // Camera & Recording
  // ============================================================

  /// Capture a photo from the glasses camera.
  ///
  /// Returns the file path of the captured photo on the glasses.
  Future<String?> capturePhoto();

  /// Start video recording.
  Future<bool> startRecording();

  /// Stop video recording.
  Future<bool> stopRecording();

  /// Get current recording status.
  Future<RecordingStatus> getRecordingStatus();

  /// Stream of recording status changes.
  Stream<RecordingStatus> get onRecordingStatusChanged;

  /// Launch camera preview on the glasses.
  Future<bool> launchCamera();

  /// Release camera control from the glasses.
  Future<bool> closeCamera();

  // ============================================================
  // File Management
  // ============================================================

  /// Request file list from the glasses.
  ///
  /// Results are delivered via [onFileListReceived].
  Future<void> fetchFileList();

  /// Get the number of files on the glasses.
  Future<int> fetchFileCount();

  /// Request download of specific files from the glasses.
  ///
  /// The SDK automatically chooses BLE (small files) or WiFi Direct (large files).
  /// Returns a [FileTransferTask] to track progress.
  Future<FileTransferTask> startDownload({required List<String> fileIds});

  /// Upload a file to the glasses.
  ///
  /// Returns a [FileTransferTask] to track progress.
  Future<FileTransferTask> startUpload(String localFilePath);

  /// Cancel an active file transfer.
  Future<bool> cancelTransfer(String taskId);

  /// List of currently active transfer tasks.
  List<FileTransferTask> get activeTransfers;

  /// Stream of file list updates from the glasses.
  Stream<List<GlassesFile>> get onFileListReceived;

  /// Stream of file count updates.
  Stream<int> get onFileCountReceived;

  /// Stream of transfer task status updates.
  Stream<FileTransferTask> get onTransferUpdated;

  // ============================================================
  // Teleprompter
  // ============================================================

  /// Send a teleprompter script file to the glasses.
  Future<bool> sendTeleprompterFile(String localFilePath);

  /// Stream of teleprompter sync state.
  Stream<TeleprompterState> get onTeleprompterSync;

  /// Stream of teleprompter scroll position updates.
  Stream<TeleprompterScrollInfo> get onTeleprompterScroll;

  // ============================================================
  // Media Casting
  // ============================================================

  /// Cast media to the glasses display.
  ///
  /// [mediaPath] is the local file path or URL to cast.
  /// [protocol] is the casting protocol (DLNA or RTSP).
  Future<bool> startMediaCasting({
    required String mediaPath,
    CastProtocol? protocol,
    bool fullscreen = false,
    bool soundEnabled = true,
  });

  /// Start screen mirroring from phone to glasses.
  Future<bool> startScreenMirroring();

  /// Stop any active casting or screen mirroring.
  Future<bool> stopCasting();

  // ============================================================
  // Translation
  // ============================================================

  /// Start real-time translation on the glasses.
  ///
  /// [sourceLang] is the source language code (default: "auto").
  /// [targetLang] is the target language code (default: "en").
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

  /// Get current translation status.
  Future<TranslationStatus> getTranslationStatus();

  /// Stream of real-time translation results.
  Stream<TranslationResult> get onTranslationResult;

  // ============================================================
  // AI Configuration
  // ============================================================

  /// Get current AI configuration from the glasses.
  Future<AIConfig> getAIConfig();

  /// Sync AI configuration to the glasses.
  Future<bool> setAIConfig(AIConfig config);

  /// Get quick center (visual AI trigger) configuration.
  Future<QuickCenterConfig> getQuickCenterConfig();

  /// Set quick center configuration.
  Future<bool> setQuickCenterConfig(QuickCenterConfig config);

  // ============================================================
  // Data Forwarding
  // ============================================================

  /// Send GPS location data to the glasses.
  ///
  /// Used for navigation and location-aware features.
  Future<bool> sendGPS({
    required double lat,
    required double lng,
    double? accuracy,
    double? speed,
    double? bearing,
  });

  /// Send a notification to the glasses.
  Future<bool> sendNotification({
    required String title,
    required String content,
    String? appName,
    String? packageName,
  });

  /// Start navigation mode on the glasses.
  Future<bool> startNavigation();

  /// End navigation mode.
  Future<bool> endNavigation();

  /// Set navigation display mode.
  Future<bool> setNavigationDisplayMode(NavigationMode mode);

  /// Sync reminders to the glasses.
  Future<bool> syncReminders(List<Reminder> reminders);

  // ============================================================
  // System
  // ============================================================

  /// Restart the glasses application (useful after OTA updates).
  Future<bool> restartGlassesApp();

  /// Open the system Bluetooth settings screen.
  Future<void> openBluetoothSettings();

  /// Check if a classic Bluetooth (A2DP) pairing exists with the glasses.
  Future<bool> isClassicBluetoothPaired();

  /// Get glasses-side Bluetooth device list (paired devices from glasses' perspective).
  Future<List<PairedDevice>> getGlassesBluetoothDevices();

  // ============================================================
  // Bluetooth Peripherals (HID, Audio)
  // ============================================================

  /// Connect to a Bluetooth audio device via the glasses.
  Future<bool> connectBluetoothAudio(String address);

  /// Trigger HID key: Back.
  Future<bool> hidKeyBack();

  /// Trigger HID key: Home.
  Future<bool> hidKeyHome();

  /// Trigger HID key: Enter.
  Future<bool> hidKeyEnter();

  /// Trigger HID key: Recent apps.
  Future<bool> hidKeyRecent();

  /// Move HID mouse cursor.
  Future<bool> hidMouseMove({required int x, required int y});

  /// Click HID mouse button.
  Future<bool> hidMouseClick({String button = 'left'});

  // ============================================================
  // Advanced / Debug
  // ============================================================

  /// Raw BLE message stream (for advanced use cases).
  ///
  /// Messages are in long protocol format (decoded from short protocol).
  Stream<Map<String, dynamic>> get onRawMessage;

  /// Send a raw command to the glasses (advanced).
  ///
  /// Prefer typed methods over this unless you're implementing custom commands.
  Future<Map<String, dynamic>?> sendRawCommand(
    Map<String, dynamic> command, {
    int maxRetries = 2,
  });
}
