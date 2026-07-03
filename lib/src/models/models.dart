/// XOS Glasses SDK — Data models
library xos_glasses_sdk_models;



// ============================================================
// Discovery & Pairing
// ============================================================

/// A discovered glasses device during BLE scan
class DiscoveredDevice {
  /// BLE hardware address or device ID
  final String deviceId;

  /// Broadcast device name
  final String name;

  /// Signal strength in dBm
  final int rssi;

  /// Serial number extracted from advertisement data, if available
  final String? serialNumber;

  /// Whether the device is already paired in system Bluetooth settings
  final bool isPaired;

  const DiscoveredDevice({
    required this.deviceId,
    required this.name,
    required this.rssi,
    this.serialNumber,
    this.isPaired = false,
  });

  @override
  String toString() => 'DiscoveredDevice($name, $deviceId, RSSI: $rssi)';
}

/// A paired (bonded) glasses device
class PairedDevice {
  /// Device identifier (hardware serial or BLE address)
  final String deviceId;

  /// Human-readable name
  final String name;

  /// Device model string
  final String? model;

  /// Serial number
  final String? serialNumber;

  /// Whether classic Bluetooth (A2DP) is also paired
  final bool isClassicPaired;

  const PairedDevice({
    required this.deviceId,
    required this.name,
    this.model,
    this.serialNumber,
    this.isClassicPaired = false,
  });

  @override
  String toString() => 'PairedDevice($name, $deviceId)';
}

// ============================================================
// Connection
// ============================================================

/// BLE connection state
enum ConnectionState {
  /// Not connected
  disconnected,

  /// Attempting to connect
  connecting,

  /// Connected and ready
  connected,

  /// Gracefully disconnecting
  disconnecting,

  /// Auto-reconnecting after unexpected disconnect
  reconnecting,

  /// Connection permanently failed after retries
  failed,
}

/// Detailed connection state info (pushed via stream)
class ConnectionStateInfo {
  /// Current state
  final ConnectionState state;

  /// Connected device name, if any
  final String? deviceName;

  /// Last error message
  final String? errorMessage;

  const ConnectionStateInfo({
    required this.state,
    this.deviceName,
    this.errorMessage,
  });
}

// ============================================================
// Device Info
// ============================================================

/// Device information reported on connection
class DeviceInfo {
  /// Device serial / hardware ID
  final String deviceId;

  /// Device model name
  final String? deviceModel;

  /// Firmware version
  final String? firmwareVersion;

  /// Glasses app version
  final String? appVersion;

  /// Battery level 0-100
  final int batteryLevel;

  /// Whether the device is currently charging
  final bool isCharging;

  /// Number of files on device
  final int fileCount;

  /// Number of video files
  final int videoCount;

  /// Number of photo files
  final int photoCount;

  const DeviceInfo({
    required this.deviceId,
    this.deviceModel,
    this.firmwareVersion,
    this.appVersion,
    this.batteryLevel = 0,
    this.isCharging = false,
    this.fileCount = 0,
    this.videoCount = 0,
    this.photoCount = 0,
  });

  factory DeviceInfo.fromMap(Map<String, dynamic> map) {
    return DeviceInfo(
      deviceId: map['device_id'] as String? ?? '',
      deviceModel: map['device_model'] as String?,
      firmwareVersion: map['firmware_version'] as String?,
      appVersion: map['app_version'] as String?,
      batteryLevel: map['battery_level'] as int? ?? 0,
      isCharging: map['is_charging'] as bool? ?? false,
      fileCount: map['file_count'] as int? ?? 0,
      videoCount: map['video_count'] as int? ?? 0,
      photoCount: map['photo_count'] as int? ?? 0,
    );
  }
}

// ============================================================
// WiFi
// ============================================================

/// WiFi network from scan results
class WiFiNetwork {
  /// Network SSID
  final String ssid;

  /// Signal strength 0-100
  final int signalStrength;

  /// Whether the network requires a password
  final bool isEncrypted;

  const WiFiNetwork({
    required this.ssid,
    this.signalStrength = 0,
    this.isEncrypted = false,
  });
}

/// WiFi connection status
class WiFiStatus {
  /// Whether WiFi is connected
  final bool isConnected;

  /// Connected SSID
  final String? ssid;

  /// IP address
  final String? ip;

  /// Whether the device is acting as a hotspot
  final bool isHotspot;

  const WiFiStatus({
    this.isConnected = false,
    this.ssid,
    this.ip,
    this.isHotspot = false,
  });
}

/// SoftAP / WiFi Direct info for file transfer
class SoftAPInfo {
  /// WiFi SSID
  final String ssid;

  /// Device IP address
  final String ip;

  /// HTTP server port
  final int port;

  /// Connection password (may be empty for open networks)
  final String? password;

  /// TTL in seconds before the SoftAP turns off
  final int expiresIn;

  const SoftAPInfo({
    required this.ssid,
    required this.ip,
    required this.port,
    this.password,
    this.expiresIn = 300,
  });
}

// ============================================================
// Display Settings
// ============================================================

/// Display configuration
class DisplaySettings {
  /// Brightness 0-100
  final int brightness;

  /// Sleep timeout in seconds
  final int sleepTimeout;

  /// Display distance in centimeters (affects font scaling)
  final int? displayDistance;

  /// RGB ratio
  final int? redRatio;
  final int? greenRatio;
  final int? blueRatio;

  /// Desktop mode viewport
  final int? viewportX;
  final int? viewportY;
  final int? viewportW;
  final int? viewportH;

  const DisplaySettings({
    this.brightness = 50,
    this.sleepTimeout = 30,
    this.displayDistance,
    this.redRatio,
    this.greenRatio,
    this.blueRatio,
    this.viewportX,
    this.viewportY,
    this.viewportW,
    this.viewportH,
  });
}

// ============================================================
// Files
// ============================================================

/// File or media item on the glasses
class GlassesFile {
  /// Unique file identifier
  final String id;

  /// File name
  final String name;

  /// File size in bytes
  final int size;

  /// File type: "photo" or "video"
  final String type;

  /// ISO 8601 creation timestamp
  final String? createdAt;

  const GlassesFile({
    required this.id,
    required this.name,
    required this.size,
    required this.type,
    this.createdAt,
  });

  factory GlassesFile.fromMap(Map<String, dynamic> map) {
    return GlassesFile(
      id: map['file_id'] as String? ?? '',
      name: map['file_name'] as String? ?? '',
      size: map['file_size'] as int? ?? 0,
      type: map['type'] as String? ?? 'photo',
      createdAt: map['created_at'] as String?,
    );
  }
}

// ============================================================
// File Transfer
// ============================================================

/// Transfer direction
enum TransferDirection { upload, download }

/// Transfer phase
enum TransferPhase {
  /// Not yet started
  pending,

  /// Establishing connection (WiFi Direct)
  connecting,

  /// Data in transit
  transferring,

  /// Verifying transfer integrity
  verifying,

  /// Installing / processing on device
  installing,

  /// Successfully completed
  completed,

  /// Failed with error
  failed,
}

/// A file transfer task
class FileTransferTask {
  /// Unique task ID
  final String id;

  /// Upload or download
  final TransferDirection direction;

  /// Current phase
  final TransferPhase phase;

  /// Progress 0.0 - 1.0
  final double progress;

  /// Bytes transferred so far
  final int transferredBytes;

  /// Total bytes to transfer
  final int totalBytes;

  /// File IDs involved (download) or local paths (upload)
  final List<String> fileIds;

  /// Error message if failed
  final String? errorMessage;

  const FileTransferTask({
    required this.id,
    required this.direction,
    this.phase = TransferPhase.pending,
    this.progress = 0.0,
    this.transferredBytes = 0,
    this.totalBytes = 0,
    this.fileIds = const [],
    this.errorMessage,
  });
}

// ============================================================
// Recording
// ============================================================

/// Recording status from device
class RecordingStatus {
  /// Whether recording is active
  final bool isRecording;

  /// Elapsed recording duration in seconds
  final int durationSeconds;

  const RecordingStatus({
    this.isRecording = false,
    this.durationSeconds = 0,
  });
}

// ============================================================
// Translation
// ============================================================

/// Translation session status
class TranslationStatus {
  /// Whether translation is active
  final bool isActive;

  /// Source language code
  final String sourceLang;

  /// Target language code
  final String targetLang;

  const TranslationStatus({
    this.isActive = false,
    this.sourceLang = 'auto',
    this.targetLang = 'en',
  });
}

/// A single translation result
class TranslationResult {
  /// Original text
  final String sourceText;

  /// Translated text
  final String targetText;

  /// Source language code
  final String? sourceLang;

  /// Target language code
  final String? targetLang;

  const TranslationResult({
    required this.sourceText,
    required this.targetText,
    this.sourceLang,
    this.targetLang,
  });
}

// ============================================================
// AI & Quick Center
// ============================================================

/// AI configuration
class AIConfig {
  /// Voice AI model settings
  final Map<String, dynamic> voiceAI;

  /// Visual AI model settings
  final Map<String, dynamic> visualAI;

  /// Voice wake settings
  final Map<String, dynamic> voiceWake;

  const AIConfig({
    this.voiceAI = const {},
    this.visualAI = const {},
    this.voiceWake = const {},
  });

  factory AIConfig.fromMap(Map<String, dynamic> map) {
    return AIConfig(
      voiceAI: Map<String, dynamic>.from(map['voice_ai'] as Map? ?? {}),
      visualAI: Map<String, dynamic>.from(map['visual_ai'] as Map? ?? {}),
      voiceWake: Map<String, dynamic>.from(map['voice_wake'] as Map? ?? {}),
    );
  }

  Map<String, dynamic> toMap() => {
        'voice_ai': voiceAI,
        'visual_ai': visualAI,
        'voice_wake': voiceWake,
      };
}

/// Quick center (visual AI trigger) configuration
class QuickCenterConfig {
  /// Trigger words for visual AI
  final List<String> triggerWords;

  /// Overlay viewport position
  final int? viewportX;
  final int? viewportY;
  final int? viewportW;
  final int? viewportH;

  const QuickCenterConfig({
    this.triggerWords = const [],
    this.viewportX,
    this.viewportY,
    this.viewportW,
    this.viewportH,
  });
}

// ============================================================
// Navigation
// ============================================================

/// Navigation display mode
enum NavigationMode { walk, drive, bike }

// ============================================================
// Casting
// ============================================================

/// Cast protocol
enum CastProtocol { dlna, rtsp }

// ============================================================
// Reminder
// ============================================================

/// A reminder to sync to glasses
class Reminder {
  /// Unique ID
  final String id;

  /// Reminder title
  final String title;

  /// Scheduled time (ISO 8601)
  final String time;

  /// Repeat type: none, daily, weekly, monthly
  final String? repeatType;

  const Reminder({
    required this.id,
    required this.title,
    required this.time,
    this.repeatType,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'time': time,
        if (repeatType != null) 'repeat_type': repeatType,
      };
}

// ============================================================
// Teleprompter
// ============================================================

/// Teleprompter sync state
class TeleprompterState {
  /// Current line number
  final int currentLine;

  /// Total lines
  final int totalLines;

  /// Whether auto-scroll is playing
  final bool isPlaying;

  /// Character position in current line
  final int? charPosition;

  const TeleprompterState({
    this.currentLine = 0,
    this.totalLines = 0,
    this.isPlaying = false,
    this.charPosition,
  });
}

/// Teleprompter scroll position update
class TeleprompterScrollInfo {
  /// Scroll position in pixels/lines
  final int scrollPosition;

  const TeleprompterScrollInfo({required this.scrollPosition});
}

// ============================================================
// SDK Config
// ============================================================

/// SDK initialization configuration
class GlassesSDKConfig {
  /// Whether to automatically reconnect on disconnect
  final bool autoReconnect;

  /// Scan timeout in seconds
  final int scanTimeoutSeconds;

  /// Whether to print verbose debug logs
  final bool enableDebugLog;

  const GlassesSDKConfig({
    this.autoReconnect = true,
    this.scanTimeoutSeconds = 60,
    this.enableDebugLog = false,
  });
}
