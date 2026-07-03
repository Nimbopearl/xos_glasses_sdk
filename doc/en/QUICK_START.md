# XOS Glasses SDK — Quick Start Guide

> **Version:** 0.0.1 | **Updated:** 2026-07-03

This guide helps you complete SDK integration and implement your first feature within 5 minutes.

---

## 1. Installation

Add the dependency in `pubspec.yaml`:

```yaml
dependencies:
  xos_glasses_sdk: ^0.0.1
```

```bash
flutter pub get
```

## 2. Android Permissions

Add the following in `android/app/src/main/AndroidManifest.xml`:

```xml
<!-- Bluetooth permissions (Android 12+) -->
<uses-permission android:name="android.permission.BLUETOOTH" />
<uses-permission android:name="android.permission.BLUETOOTH_ADMIN" />
<uses-permission android:name="android.permission.BLUETOOTH_SCAN" />
<uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />

<!-- Location permissions (required for Bluetooth scanning) -->
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />

<!-- Storage permissions (required for file transfer) -->
<uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" />
<uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" />
```

## 3. iOS Permissions

Add the following in `ios/Runner/Info.plist`:

```xml
<key>NSBluetoothAlwaysUsageDescription</key>
<string>Bluetooth is required to connect to smart glasses</string>
<key>NSBluetoothPeripheralUsageDescription</key>
<string>Required to communicate with smart glasses</string>
<key>NSLocationWhenInUseUsageDescription</key>
<string>Location permission is required to scan for Bluetooth devices</string>
```

---

## 4. Initialize SDK

```dart
import 'package:xos_glasses_sdk/xos_glasses_sdk.dart';

class MyApp extends StatefulWidget {
  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  XOSGlassesSDK? _sdk;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _initSDK();
  }

  Future<void> _initSDK() async {
    _sdk = await XOSGlassesSDK.init(
      config: GlassesSDKConfig(
        autoReconnect: true,
        enableDebugLog: false,
      ),
    );
    setState(() => _initialized = true);
  }

  @override
  void dispose() {
    _sdk?.dispose();
    super.dispose();
  }
}
```

---

## 5. Discover Devices

```dart
void _startScan() {
  // Listen for discovered devices
  _sdk!.onDeviceDiscovered.listen((device) {
    print('Device found: ${device.name} (${device.deviceId})');
    print('Signal strength: ${device.rssi} dBm');
  });

  // Start scanning
  _sdk!.startDiscovery();
}

void _stopScan() {
  _sdk!.stopDiscovery();
}
```

---

## 6. Connect Device

```dart
Future<void> _connect(String deviceId) async {
  // Listen for connection state changes
  _sdk!.onConnectionStateChanged.listen((state) {
    switch (state.state) {
      case ConnectionState.connecting:
        print('Connecting...');
        break;
      case ConnectionState.connected:
        print('Connected to ${state.deviceName}');
        break;
      case ConnectionState.failed:
        print('Connection failed: ${state.errorMessage}');
        break;
      case ConnectionState.disconnected:
        print('Disconnected');
        break;
      default:
        break;
    }
  });

  final success = await _sdk!.connect(deviceId);
  if (success) {
    print('Connected successfully!');

    // Enable auto-reconnect
    _sdk!.enableAutoReconnect(deviceId);
  } else {
    print('Connection failed');
  }
}

void _disconnect() {
  _sdk!.disconnect();
  _sdk!.disableAutoReconnect();
}
```

---

## 7. Your First Feature

### Take Photo

```dart
Future<void> _takePhoto() async {
  // Method 1: Direct call
  final path = await _sdk!.capturePhoto();
  print('Photo saved: $path');

  // Method 2: Listen for photo capture events
  _sdk!.onRecordingStatusChanged.listen((status) {
    // Photo capture events also trigger this stream
  });
}
```

### Get Device Info

```dart
void _getDeviceInfo() {
  // Listen for device info updates
  _sdk!.onDeviceInfoChanged.listen((info) {
    print('Battery: ${info.batteryLevel}%');
    print('Charging: ${info.isCharging}');
    print('Firmware version: ${info.firmwareVersion}');
  });

  // Active query
  final battery = await _sdk!.getBatteryLevel();
  print('Current battery: $battery%');
}
```

### Send Notification

```dart
Future<void> _sendNotification() async {
  await _sdk!.sendNotification(
    title: 'New Message',
    content: 'You have a message from Zhang San',
    appName: 'WeChat',
  );
}
```

---

## 8. Typical Scenarios

### File Download

```dart
Future<void> _downloadFiles() async {
  // 1. Get file list
  _sdk!.onFileListReceived.listen((files) {
    for (var file in files) {
      print('${file.type}: ${file.name} (${file.size} bytes)');
    }
  });
  await _sdk!.fetchFileList();

  // 2. Download files
  final task = await _sdk!.startDownload(fileIds: ['file_id_123']);

  // 3. Monitor progress
  _sdk!.onTransferUpdated.listen((t) {
    if (t.id == task.id) {
      print('Progress: ${(t.progress * 100).toStringAsFixed(1)}%');
    }
  });
}
```

### Display Control

```dart
// Adjust brightness
await _sdk!.setBrightness(80);

// Adjust volume
await _sdk!.setVolume(60);

// Set sleep timeout
await _sdk!.setSleepTimeout(30); // 30 seconds
```

### Translation

```dart
// Start Chinese to English translation
await _sdk!.startTranslation(sourceLang: 'zh', targetLang: 'en');

// Listen for translation results
_sdk!.onTranslationResult.listen((result) {
  print('${result.sourceText} → ${result.targetText}');
});

// Stop translation
await _sdk!.stopTranslation();
```

### WiFi Management

```dart
// Scan nearby WiFi networks
final networks = await _sdk!.scanWiFiNetworks();
for (var net in networks) {
  print('${net.ssid} (${net.signalStrength}%)');
}

// Connect to WiFi
await _sdk!.connectWiFi('MyHomeWiFi', 'password123');
```

---

## 9. Complete Example App

```dart
import 'package:flutter/material.dart';
import 'package:xos_glasses_sdk/xos_glasses_sdk.dart';

void main() => runApp(const GlassesApp());

class GlassesApp extends StatelessWidget {
  const GlassesApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: GlassesPage(),
    );
  }
}

class GlassesPage extends StatefulWidget {
  @override
  State<GlassesPage> createState() => _GlassesPageState();
}

class _GlassesPageState extends State<GlassesPage> {
  XOSGlassesSDK? sdk;
  final devices = <DiscoveredDevice>[];
  int battery = 0;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    sdk = await XOSGlassesSDK.init(config: GlassesSDKConfig(enableDebugLog: true));

    sdk!.onDeviceDiscovered.listen((d) => setState(() => devices.add(d)));
    sdk!.onDeviceInfoChanged.listen((i) => setState(() => battery = i.batteryLevel));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(sdk?.isConnected == true ? 'Connected' : 'Disconnected')),
      body: Column(
        children: [
          Text('Battery: $battery%'),
          ElevatedButton(
            onPressed: () => sdk!.startDiscovery(),
            child: const Text('Scan Devices'),
          ),
          if (devices.isNotEmpty)
            ...devices.map((d) => ListTile(
                  title: Text(d.name),
                  subtitle: Text('${d.deviceId} | ${d.rssi}dBm'),
                  onTap: () async => await sdk!.connect(d.deviceId),
                )),
          if (sdk?.isConnected == true) ...[
            ElevatedButton(
              onPressed: () => sdk!.capturePhoto(),
              child: const Text('Take Photo'),
            ),
            ElevatedButton(
              onPressed: () => sdk!.disconnect(),
              child: const Text('Disconnect'),
            ),
          ],
        ],
      ),
    );
  }

  @override
  void dispose() {
    sdk?.dispose();
    super.dispose();
  }
}
```

---

## 10. FAQ

### Q: Cannot find any devices when scanning?
1. Make sure the glasses are powered on and BLE is enabled
2. Make sure Bluetooth and Location services are enabled on your phone
3. Android 12+ requires precise location permission

### Q: Connection drops immediately after connecting?
1. Make sure the glasses are not connected to another device
2. Check if the connection is completed before the handshake timeout (8 seconds)
3. Try restarting the BLE service on the glasses

### Q: File transfer is slow?
- Small files (<1MB) use the BLE channel, with speeds around 10–50 KB/s
- Large files prefer the WiFi Direct channel, which can reach MB/s speeds
- Make sure your phone is connected to the glasses' WiFi Direct hotspot

### Q: Where can I find the BLE protocol documentation?
- [BLE Communication Protocol](BLE_PROTOCOL.md) — for native developers working directly with BLE

---

## Next Steps

- 📖 View the [Complete API Reference](API_REFERENCE.md)
- 📡 View the [BLE Communication Protocol](BLE_PROTOCOL.md)
- 🐛 Report issues on [GitHub Issues](https://github.com/your-org/xos_glasses_sdk/issues)
