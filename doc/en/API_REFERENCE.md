# XOS Glasses SDK — API Reference

> **Version:** 0.0.1 | **Updated:** 2026-07-03

Complete SDK API reference covering all public interfaces, parameter descriptions, and usage examples.

---

## Table of Contents

1. [Core Lifecycle](#1-core-lifecycle)
2. [Device Discovery](#2-device-discovery)
3. [Pairing Management](#3-pairing-management)
4. [Connection Management](#4-connection-management)
5. [Device Information](#5-device-information)
6. [Display Control](#6-display-control)
7. [Audio Control](#7-audio-control)
8. [WiFi Management](#8-wifi-management)
9. [Bluetooth Tethering](#9-bluetooth-tethering)
10. [Camera & Recording](#10-camera--recording)
11. [File Management](#11-file-management)
12. [Teleprompter](#12-teleprompter)
13. [Media Casting](#13-media-casting)
14. [Translation](#14-translation)
15. [AI Configuration](#15-ai-configuration)
16. [Data Forwarding](#16-data-forwarding)
17. [System Commands](#17-system-commands)
18. [Bluetooth Peripherals](#18-bluetooth-peripherals)
19. [Advanced Interface](#19-advanced-interface)
20. [Type Definitions](#20-type-definitions)

---

## 1. Core Lifecycle

### init()

Initialize the SDK, request Bluetooth and location permissions, and prepare the BLE protocol stack.

```dart
static Future<XOSGlassesSDK> init({GlassesSDKConfig? config})
```

| Parameter | Type | Required | Description |
|-----------|------|:--:|-------------|
| `config` | `GlassesSDKConfig?` | | Initialization configuration |

**Returns:** `Future<XOSGlassesSDK>` — SDK instance

**Example:**
```dart
final sdk = await XOSGlassesSDK.init(
  config: GlassesSDKConfig(
    autoReconnect: true,
    enableDebugLog: false,
  ),
);
```

### dispose()

Release all SDK resources, disconnect from the device, and close streams.

```dart
Future<void> dispose()
```

**Example:**
```dart
@override
void dispose() {
  sdk.dispose();
  super.dispose();
}
```

### sdkVersion

SDK version number.

```dart
String get sdkVersion
```

### setDebugMode()

Enable/disable debug logging.

```dart
void setDebugMode(bool enabled)
```

---

## 2. Device Discovery

### startDiscovery()

Scan for nearby glasses devices. Results are pushed via the `onDeviceDiscovered` stream.

```dart
Future<void> startDiscovery()
```

### stopDiscovery()

Stop scanning.

```dart
Future<void> stopDiscovery()
```

### isScanning

Whether a scan is currently in progress.

```dart
bool get isScanning
```

### onDeviceDiscovered

Device discovery stream.

```dart
Stream<DiscoveredDevice> get onDeviceDiscovered
```

**Example:**
```dart
sdk.onDeviceDiscovered.listen((device) {
  print('${device.name} | ${device.deviceId} | RSSI: ${device.rssi}');
});
await sdk.startDiscovery();
```

### getSystemPairedDevices()

Get the list of devices already paired via system Bluetooth.

```dart
Future<List<PairedDevice>> getSystemPairedDevices()
```

---

## 3. Pairing Management

### pair()

Pair (bond) with a specified device.

```dart
Future<bool> pair(String deviceId)
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `deviceId` | `String` | Device ID |

**Returns:** `true` if pairing succeeded

### unpair()

Remove pairing.

```dart
Future<bool> unpair(String deviceId)
```

### hasPairedDevice

Whether a paired device exists.

```dart
bool get hasPairedDevice
```

### pairedDevice

Currently paired device information.

```dart
PairedDevice? get pairedDevice
```

---

## 4. Connection Management

### connect()

Connect to a specified device.

```dart
Future<bool> connect(String deviceId)
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `deviceId` | `String` | Device ID (from scan results or paired device list) |

**Returns:** `true` if connection succeeded and handshake completed

### connectToPairedDevice()

Connect to the paired device (convenience method).

```dart
Future<bool> connectToPairedDevice()
```

### disconnect()

Disconnect the current connection.

```dart
Future<void> disconnect()
```

### isConnected / isReconnecting / isConnectionFailed

Connection state.

```dart
bool get isConnected
bool get isReconnecting
bool get isConnectionFailed
```

### onConnectionStateChanged

Connection state change stream.

```dart
Stream<ConnectionStateInfo> get onConnectionStateChanged
```

**Example:**
```dart
sdk.onConnectionStateChanged.listen((state) {
  switch (state.state) {
    case ConnectionState.connected:
      print('Connected: ${state.deviceName}');
    case ConnectionState.failed:
      print('Failed: ${state.errorMessage}');
    case ConnectionState.reconnecting:
      print('Reconnecting...');
  }
});
```

### connectedDevice / deviceDisplayName

Currently connected device.

```dart
DiscoveredDevice? get connectedDevice
String? get deviceDisplayName
```

### enableAutoReconnect() / disableAutoReconnect()

Enable/disable automatic reconnection.

```dart
void enableAutoReconnect(String deviceId)
void disableAutoReconnect()
```

---

## 5. Device Information

### deviceInfo / onDeviceInfoChanged

Device information and change notifications.

```dart
DeviceInfo? get deviceInfo
Stream<DeviceInfo> get onDeviceInfoChanged
```

**Example:**
```dart
sdk.onDeviceInfoChanged.listen((info) {
  print('Battery: ${info.batteryLevel}%, Files: ${info.fileCount}');
});
```

### getBatteryLevel()

Query battery level (0-100).

```dart
Future<int> getBatteryLevel()
```

### isCharging()

Whether the device is currently charging.

```dart
Future<bool> isCharging()
```

### getWiFiStatus() / onWiFiStatusChanged

Glasses WiFi connection status.

```dart
Future<WiFiStatus> getWiFiStatus()
Stream<WiFiStatus> get onWiFiStatusChanged
```

### getDeviceIP() / onDeviceIPChanged

Glasses IP address (used for WiFi Direct transfer).

```dart
Future<String?> getDeviceIP()
Stream<String?> get onDeviceIPChanged
```

### getSoftAPInfo() / onSoftAPInfoChanged

SoftAP / WiFi Direct connection information.

```dart
Future<SoftAPInfo?> getSoftAPInfo()
Stream<SoftAPInfo?> get onSoftAPInfoChanged
```

---

## 6. Display Control

### setBrightness()

Set screen brightness.

```dart
Future<bool> setBrightness(int level)
```

| Parameter | Description |
|-----------|-------------|
| `level` | 0 (darkest) to 100 (brightest) |

### setSleepTimeout()

Set sleep timeout.

```dart
Future<bool> setSleepTimeout(int seconds)
```

| Parameter | Description |
|-----------|-------------|
| `seconds` | Seconds of inactivity before the device enters sleep |

### setDisplayDistance()

Set display distance (affects font rendering size).

```dart
Future<bool> setDisplayDistance(int centimeters)
```

### setRgbRatio()

Set RGB color ratio.

```dart
Future<bool> setRgbRatio({
  required int red,
  required int green,
  required int blue,
})
```

| Parameter | Range |
|-----------|-------|
| `red` / `green` / `blue` | 0 - 255 |

### setDesktopViewport() / resetDesktopViewport()

Desktop mode viewport settings.

```dart
Future<bool> setDesktopViewport({
  required int x, required int y,
  required int w, required int h,
})
Future<bool> resetDesktopViewport()
```

### getDisplaySettings()

Get current display settings.

```dart
Future<DisplaySettings> getDisplaySettings()
```

---

## 7. Audio Control

### setVolume()

Set volume.

```dart
Future<bool> setVolume(int level)
```

| Parameter | Description |
|-----------|-------------|
| `level` | 0 (mute) to 100 (maximum) |

---

## 8. WiFi Management

### scanWiFiNetworks()

Have the glasses scan for nearby WiFi networks.

```dart
Future<List<WiFiNetwork>> scanWiFiNetworks()
```

**Returns:** List of WiFi networks

### connectWiFi()

Have the glasses connect to a specified WiFi network.

```dart
Future<bool> connectWiFi(String ssid, String password)
```

### disconnectWiFi()

Have the glasses disconnect from the current WiFi network.

```dart
Future<bool> disconnectWiFi()
```

### getSavedWiFiNetworks()

Get the list of WiFi networks saved on the glasses.

```dart
Future<List<WiFiNetwork>> getSavedWiFiNetworks()
```

### connectSavedWiFi()

Connect to a saved WiFi network.

```dart
Future<bool> connectSavedWiFi(String ssid)
```

### forgetWiFiNetwork()

Forget a saved WiFi network.

```dart
Future<bool> forgetWiFiNetwork(String ssid)
```

---

## 9. Bluetooth Tethering

### enableBluetoothTethering() / disableBluetoothTethering()

Enable/disable Bluetooth tethering (PAN).

```dart
Future<bool> enableBluetoothTethering()
Future<bool> disableBluetoothTethering()
```

### isBluetoothTetheringEnabled()

Whether Bluetooth tethering is enabled.

```dart
Future<bool> isBluetoothTetheringEnabled()
```

---

## 10. Camera & Recording

### capturePhoto()

Take a photo. Returns the file path on the glasses.

```dart
Future<String?> capturePhoto()
```

**Returns:** Photo file path (on-device path), or `null`

**Example:**
```dart
final path = await sdk.capturePhoto();
if (path != null) print('Photo: $path');
```

### startRecording() / stopRecording()

Start/stop video recording.

```dart
Future<bool> startRecording()
Future<bool> stopRecording()
```

### getRecordingStatus() / onRecordingStatusChanged

Recording status.

```dart
Future<RecordingStatus> getRecordingStatus()
Stream<RecordingStatus> get onRecordingStatusChanged
```

**Example:**
```dart
sdk.onRecordingStatusChanged.listen((status) {
  if (status.isRecording) {
    print('Recording: ${status.durationSeconds}s');
  }
});
```

### launchCamera() / closeCamera()

Open/close camera preview.

```dart
Future<bool> launchCamera()
Future<bool> closeCamera()
```

---

## 11. File Management

### fetchFileList()

Request the glasses file list.

```dart
Future<void> fetchFileList()
```

### fetchFileCount()

Get the number of files on the glasses.

```dart
Future<int> fetchFileCount()
```

### startDownload()

Start downloading files. The SDK automatically chooses the BLE or WiFi Direct channel.

```dart
Future<FileTransferTask> startDownload({
  required List<String> fileIds,
})
```

| Parameter | Description |
|-----------|-------------|
| `fileIds` | List of file IDs (from the file list) |

**Returns:** A transfer task that can track progress

### startUpload()

Upload a file to the glasses.

```dart
Future<FileTransferTask> startUpload(String localFilePath)
```

### cancelTransfer()

Cancel a transfer.

```dart
Future<bool> cancelTransfer(String taskId)
```

### onFileListReceived / onFileCountReceived / onTransferUpdated

File-related event streams.

```dart
Stream<List<GlassesFile>> get onFileListReceived
Stream<int> get onFileCountReceived
Stream<FileTransferTask> get onTransferUpdated
```

**Complete example:**
```dart
// Listen
sdk.onFileListReceived.listen((files) {
  for (var f in files) {
    print('${f.type}: ${f.name} (${f.size} bytes)');
  }
});

sdk.onTransferUpdated.listen((task) {
  print('${task.id}: ${(task.progress * 100).toStringAsFixed(1)}% - ${task.phase.name}');
});

// Request list
await sdk.fetchFileList();

// Download
final task = await sdk.startDownload(fileIds: ['file_123']);
```

---

## 12. Teleprompter

### sendTeleprompterFile()

Send a teleprompter script file to the glasses. Automatically transfers in chunks.

```dart
Future<bool> sendTeleprompterFile(String localFilePath)
```

| Parameter | Description |
|-----------|-------------|
| `localFilePath` | Local script file path on the phone |

### onTeleprompterSync

Teleprompter synchronization state stream (current line, playback status, character position).

```dart
Stream<TeleprompterState> get onTeleprompterSync
```

**TeleprompterState fields:**
| Field | Type | Description |
|-------|------|-------------|
| `currentLine` | `int` | Current line number |
| `totalLines` | `int` | Total number of lines |
| `isPlaying` | `bool` | Whether playback is active |
| `charPosition` | `int?` | Current character position |

### onTeleprompterScroll

Scroll position change stream.

```dart
Stream<TeleprompterScrollInfo> get onTeleprompterScroll
```

**Example:**
```dart
// Send script
await sdk.sendTeleprompterFile('/path/to/script.txt');

// Listen for sync
sdk.onTeleprompterSync.listen((state) {
  print('Line ${state.currentLine}/${state.totalLines} ${state.isPlaying ? "▶️" : "⏸️"}');
});
```

---

## 13. Media Casting

### startMediaCasting()

Cast media to the glasses.

```dart
Future<bool> startMediaCasting({
  required String mediaPath,
  CastProtocol? protocol,
  bool fullscreen = false,
  bool soundEnabled = true,
})
```

| Parameter | Description |
|-----------|-------------|
| `mediaPath` | Media file path or URL |
| `protocol` | Casting protocol: `CastProtocol.dlna` or `CastProtocol.rtsp` |
| `fullscreen` | Whether to use fullscreen |
| `soundEnabled` | Whether to enable audio |

### startScreenMirroring()

Start screen mirroring.

```dart
Future<bool> startScreenMirroring()
```

### stopCasting()

Stop casting/mirroring.

```dart
Future<bool> stopCasting()
```

---

## 14. Translation

### startTranslation()

Start real-time translation.

```dart
Future<bool> startTranslation({
  String sourceLang = 'auto',
  String targetLang = 'en',
})
```

| Parameter | Description |
|-----------|-------------|
| `sourceLang` | Source language code (default `auto` for auto-detection) |
| `targetLang` | Target language code (default `en` for English) |

### stopTranslation()

Stop translation.

```dart
Future<bool> stopTranslation()
```

### updateTranslationStyle()

Update translation display style.

```dart
Future<bool> updateTranslationStyle({
  String? sourceTextColor,
  String? targetTextColor,
  int? sourceFontSize,
  int? targetFontSize,
})
```

| Parameter | Description |
|-----------|-------------|
| `sourceTextColor` | Source text color (e.g., `"#FFFFFF"`) |
| `targetTextColor` | Translated text color |
| `sourceFontSize` | Source text font size |
| `targetFontSize` | Translated text font size |

### getTranslationStatus()

Get translation status.

```dart
Future<TranslationStatus> getTranslationStatus()
```

### onTranslationResult

Translation result stream (real-time push).

```dart
Stream<TranslationResult> get onTranslationResult
```

**Complete example:**
```dart
// Start Chinese-to-Japanese
await sdk.startTranslation(sourceLang: 'zh', targetLang: 'ja');

// Listen for results
sdk.onTranslationResult.listen((result) {
  print('${result.sourceText} → ${result.targetText}');
});

// Customize style
await sdk.updateTranslationStyle(
  sourceTextColor: '#AAAAAA',
  targetTextColor: '#00FF00',
  targetFontSize: 18,
);

// Stop
await sdk.stopTranslation();
```

---

## 15. AI Configuration

### getAIConfig() / setAIConfig()

Get/set AI configuration.

```dart
Future<AIConfig> getAIConfig()
Future<bool> setAIConfig(AIConfig config)
```

**AIConfig fields:**
| Field | Type | Description |
|-------|------|-------------|
| `voiceAI` | `Map` | Voice AI model settings |
| `visualAI` | `Map` | Visual AI model settings |
| `voiceWake` | `Map` | Voice wake settings |

### getQuickCenterConfig() / setQuickCenterConfig()

Get/set Quick Center configuration (visual AI trigger words, etc.).

```dart
Future<QuickCenterConfig> getQuickCenterConfig()
Future<bool> setQuickCenterConfig(QuickCenterConfig config)
```

**QuickCenterConfig fields:**
| Field | Type | Description |
|-------|------|-------------|
| `triggerWords` | `List<String>` | Visual AI trigger words (max 10) |
| `viewportX/Y/W/H` | `int?` | Overlay position |

---

## 16. Data Forwarding

### sendGPS()

Send GPS location data.

```dart
Future<bool> sendGPS({
  required double lat,
  required double lng,
  double? accuracy,
  double? speed,
  double? bearing,
})
```

| Parameter | Description |
|-----------|-------------|
| `lat` / `lng` | Latitude and longitude |
| `accuracy` | Accuracy (meters) |
| `speed` | Speed (m/s) |
| `bearing` | Bearing (degrees) |

### sendNotification()

Push a notification to the glasses.

```dart
Future<bool> sendNotification({
  required String title,
  required String content,
  String? appName,
  String? packageName,
})
```

### startNavigation() / endNavigation()

Start/end navigation.

```dart
Future<bool> startNavigation()
Future<bool> endNavigation()
```

### setNavigationDisplayMode()

Set the navigation display mode.

```dart
Future<bool> setNavigationDisplayMode(NavigationMode mode)
```

| Enum Value | Description |
|------------|-------------|
| `NavigationMode.walk` | Walking |
| `NavigationMode.drive` | Driving |
| `NavigationMode.bike` | Cycling |

### syncReminders()

Sync reminders to the glasses.

```dart
Future<bool> syncReminders(List<Reminder> reminders)
```

**Reminder fields:**
| Field | Type | Description |
|-------|------|-------------|
| `id` | `String` | Unique ID |
| `title` | `String` | Reminder title |
| `time` | `String` | Time (ISO 8601) |
| `repeatType` | `String?` | Repeat type: `none`/`daily`/`weekly`/`monthly` |

---

## 17. System Commands

### restartGlassesApp()

Restart the glasses application (used after OTA updates).

```dart
Future<bool> restartGlassesApp()
```

### openBluetoothSettings()

Open the system Bluetooth settings page.

```dart
Future<void> openBluetoothSettings()
```

### isClassicBluetoothPaired()

Whether classic Bluetooth (A2DP) is paired.

```dart
Future<bool> isClassicBluetoothPaired()
```

---

## 18. Bluetooth Peripherals

### getGlassesBluetoothDevices()

Get the list of Bluetooth devices connected to the glasses.

```dart
Future<List<PairedDevice>> getGlassesBluetoothDevices()
```

### connectBluetoothAudio()

Connect a Bluetooth audio device through the glasses.

```dart
Future<bool> connectBluetoothAudio(String address)
```

### HID Control

Simulate keyboard/mouse input.

```dart
Future<bool> hidKeyBack()     // Back key
Future<bool> hidKeyHome()     // Home key
Future<bool> hidKeyEnter()    // Enter key
Future<bool> hidKeyRecent()   // Recent tasks key
Future<bool> hidMouseMove({required int x, required int y})
Future<bool> hidMouseClick({String button = 'left'})  // 'left' | 'right'
```

---

## 19. Advanced Interface

### onRawMessage

Raw BLE message stream (after long-protocol decoding). For advanced usage.

```dart
Stream<Map<String, dynamic>> get onRawMessage
```

### sendRawCommand()

Send a raw BLE command. Prefer typed methods; this interface is for custom commands.

```dart
Future<Map<String, dynamic>?> sendRawCommand(
  Map<String, dynamic> command, {
  int maxRetries = 2,
})
```

| Parameter | Description |
|-----------|-------------|
| `command` | Raw command Map (long-protocol format) |
| `maxRetries` | Number of retries on failure |

**Example:**
```dart
final resp = await sdk.sendRawCommand({
  'type': 'custom_command',
  'param1': 'value',
});
```

---

## 20. Type Definitions

### GlassesSDKConfig

```dart
class GlassesSDKConfig {
  final bool autoReconnect;         // Auto-reconnect on disconnect (default true)
  final int scanTimeoutSeconds;     // Scan timeout (default 60 seconds)
  final bool enableDebugLog;        // Debug logging (default false)
}
```

### DiscoveredDevice

```dart
class DiscoveredDevice {
  final String deviceId;            // Device ID
  final String name;                // Broadcast name
  final int rssi;                   // Signal strength (dBm)
  final String? serialNumber;       // Serial number (if available)
  final bool isPaired;              // Whether system-paired
}
```

### DeviceInfo

```dart
class DeviceInfo {
  final String deviceId;            // Device ID
  final String? deviceModel;        // Model
  final String? firmwareVersion;    // Firmware version
  final String? appVersion;         // App version
  final int batteryLevel;           // Battery level 0-100
  final bool isCharging;            // Whether charging
  final int fileCount;              // Total file count
  final int videoCount;             // Video count
  final int photoCount;             // Photo count
}
```

### ConnectionStateInfo

```dart
class ConnectionStateInfo {
  final ConnectionState state;      // Connection state enum
  final String? deviceName;         // Device name
  final String? errorMessage;       // Error message
}

enum ConnectionState {
  disconnected, connecting, connected,
  disconnecting, reconnecting, failed,
}
```

### FileTransferTask

```dart
class FileTransferTask {
  final String id;                  // Task ID
  final TransferDirection direction; // upload / download
  final TransferPhase phase;        // Transfer phase
  final double progress;            // Progress 0.0-1.0
  final int transferredBytes;       // Bytes transferred
  final int totalBytes;             // Total bytes
  final List<String> fileIds;       // File ID list
  final String? errorMessage;       // Error message
}

enum TransferDirection { upload, download }

enum TransferPhase {
  pending, connecting, transferring,
  verifying, installing, completed, failed,
}
```

### Other Types

| Type | Key Fields |
|------|------------|
| `WiFiStatus` | `isConnected`, `ssid`, `ip`, `isHotspot` |
| `WiFiNetwork` | `ssid`, `signalStrength`, `isEncrypted` |
| `SoftAPInfo` | `ssid`, `ip`, `port`, `password`, `expiresIn` |
| `RecordingStatus` | `isRecording`, `durationSeconds` |
| `TranslationStatus` | `isActive`, `sourceLang`, `targetLang` |
| `TranslationResult` | `sourceText`, `targetText`, `sourceLang`, `targetLang` |
| `AIConfig` | `voiceAI`, `visualAI`, `voiceWake` |
| `QuickCenterConfig` | `triggerWords`, `viewportX/Y/W/H` |
| `GlassesFile` | `id`, `name`, `size`, `type`, `createdAt` |
| `TeleprompterState` | `currentLine`, `totalLines`, `isPlaying`, `charPosition` |
| `TeleprompterScrollInfo` | `scrollPosition` |
| `Reminder` | `id`, `title`, `time`, `repeatType` |
| `DisplaySettings` | `brightness`, `sleepTimeout`, `displayDistance`, RGB |
| `PairedDevice` | `deviceId`, `name`, `model`, `serialNumber`, `isClassicPaired` |

---

## Appendix: Enum Value Quick Reference

### ConnectionState
| Value | Description |
|-------|-------------|
| `disconnected` | Not connected |
| `connecting` | Connecting |
| `connected` | Connected |
| `disconnecting` | Disconnecting |
| `reconnecting` | Auto-reconnecting |
| `failed` | Connection failed |

### NavigationMode
| Value | Description |
|-------|-------------|
| `walk` | Walking navigation |
| `drive` | Driving navigation |
| `bike` | Cycling navigation |

### CastProtocol
| Value | Description |
|-------|-------------|
| `dlna` | DLNA casting |
| `rtsp` | RTSP streaming |

### TransferDirection
| Value | Description |
|-------|-------------|
| `upload` | Upload (phone → glasses) |
| `download` | Download (glasses → phone) |
