# XOS Glasses SDK — Quick Start Guide

> **Version:** 0.0.1 | **Updated:** 2026-07-03

本指南帮助你 5 分钟内完成 SDK 集成并实现第一个功能。

---

## 1. 安装

在 `pubspec.yaml` 中添加依赖：

```yaml
dependencies:
  xos_glasses_sdk: ^0.0.1
```

```bash
flutter pub get
```

## 2. Android 权限

在 `android/app/src/main/AndroidManifest.xml` 中添加：

```xml
<!-- 蓝牙权限 (Android 12+) -->
<uses-permission android:name="android.permission.BLUETOOTH" />
<uses-permission android:name="android.permission.BLUETOOTH_ADMIN" />
<uses-permission android:name="android.permission.BLUETOOTH_SCAN" />
<uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />

<!-- 位置权限（蓝牙扫描需要） -->
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />

<!-- 存储权限（文件传输需要） -->
<uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" />
<uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" />
```

## 3. iOS 权限

在 `ios/Runner/Info.plist` 中添加：

```xml
<key>NSBluetoothAlwaysUsageDescription</key>
<string>需要蓝牙来连接智能眼镜</string>
<key>NSBluetoothPeripheralUsageDescription</key>
<string>需要与智能眼镜通信</string>
<key>NSLocationWhenInUseUsageDescription</key>
<string>需要位置权限来扫描蓝牙设备</string>
```

---

## 4. 初始化 SDK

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

## 5. 发现设备

```dart
void _startScan() {
  // 监听发现的设备
  _sdk!.onDeviceDiscovered.listen((device) {
    print('发现设备: ${device.name} (${device.deviceId})');
    print('信号强度: ${device.rssi} dBm');
  });

  // 开始扫描
  _sdk!.startDiscovery();
}

void _stopScan() {
  _sdk!.stopDiscovery();
}
```

---

## 6. 连接设备

```dart
Future<void> _connect(String deviceId) async {
  // 监听连接状态变化
  _sdk!.onConnectionStateChanged.listen((state) {
    switch (state.state) {
      case ConnectionState.connecting:
        print('正在连接...');
        break;
      case ConnectionState.connected:
        print('已连接到 ${state.deviceName}');
        break;
      case ConnectionState.failed:
        print('连接失败: ${state.errorMessage}');
        break;
      case ConnectionState.disconnected:
        print('已断开');
        break;
      default:
        break;
    }
  });

  final success = await _sdk!.connect(deviceId);
  if (success) {
    print('连接成功!');

    // 启用自动重连
    _sdk!.enableAutoReconnect(deviceId);
  } else {
    print('连接失败');
  }
}

void _disconnect() {
  _sdk!.disconnect();
  _sdk!.disableAutoReconnect();
}
```

---

## 7. 你的第一个功能

### 拍照

```dart
Future<void> _takePhoto() async {
  // 方法一：直接调用
  final path = await _sdk!.capturePhoto();
  print('照片已保存: $path');

  // 方法二：监听拍照事件
  _sdk!.onRecordingStatusChanged.listen((status) {
    // 拍照事件也会触发此流
  });
}
```

### 获取设备信息

```dart
void _getDeviceInfo() {
  // 监听设备信息推送
  _sdk!.onDeviceInfoChanged.listen((info) {
    print('电量: ${info.batteryLevel}%');
    print('充电中: ${info.isCharging}');
    print('固件版本: ${info.firmwareVersion}');
  });

  // 主动查询
  final battery = await _sdk!.getBatteryLevel();
  print('当前电量: $battery%');
}
```

### 发送通知

```dart
Future<void> _sendNotification() async {
  await _sdk!.sendNotification(
    title: '新消息',
    content: '你有一条来自张三的消息',
    appName: '微信',
  );
}
```

---

## 8. 典型场景

### 文件下载

```dart
Future<void> _downloadFiles() async {
  // 1. 获取文件列表
  _sdk!.onFileListReceived.listen((files) {
    for (var file in files) {
      print('${file.type}: ${file.name} (${file.size} bytes)');
    }
  });
  await _sdk!.fetchFileList();

  // 2. 下载文件
  final task = await _sdk!.startDownload(fileIds: ['file_id_123']);

  // 3. 监听进度
  _sdk!.onTransferUpdated.listen((t) {
    if (t.id == task.id) {
      print('进度: ${(t.progress * 100).toStringAsFixed(1)}%');
    }
  });
}
```

### 控制显示

```dart
// 调节亮度
await _sdk!.setBrightness(80);

// 调节音量
await _sdk!.setVolume(60);

// 设置休眠时间
await _sdk!.setSleepTimeout(30); // 30秒
```

### 翻译

```dart
// 开始中译英
await _sdk!.startTranslation(sourceLang: 'zh', targetLang: 'en');

// 监听翻译结果
_sdk!.onTranslationResult.listen((result) {
  print('${result.sourceText} → ${result.targetText}');
});

// 停止翻译
await _sdk!.stopTranslation();
```

### WiFi 管理

```dart
// 扫描附近 WiFi
final networks = await _sdk!.scanWiFiNetworks();
for (var net in networks) {
  print('${net.ssid} (${net.signalStrength}%)');
}

// 连接 WiFi
await _sdk!.connectWiFi('MyHomeWiFi', 'password123');
```

---

## 9. 完整示例 App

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
      appBar: AppBar(title: Text(sdk?.isConnected == true ? '已连接' : '未连接')),
      body: Column(
        children: [
          Text('电量: $battery%'),
          ElevatedButton(
            onPressed: () => sdk!.startDiscovery(),
            child: const Text('扫描设备'),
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
              child: const Text('拍照'),
            ),
            ElevatedButton(
              onPressed: () => sdk!.disconnect(),
              child: const Text('断开'),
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

## 10. 常见问题

### Q: 扫描不到设备？
1. 确认眼镜已开机且 BLE 已启用
2. 确认手机蓝牙和位置服务已开启
3. Android 12+ 需要精确位置权限

### Q: 连接后立即断开？
1. 确认眼镜没有被其他设备连接
2. 检查是否在握手超时之前完成连接（8秒）
3. 尝试重启眼镜 BLE 服务

### Q: 文件传输很慢？
- 小文件（<1MB）走 BLE 通道，速度约 10-50KB/s
- 大文件优先走 WiFi Direct 通道，速度可达 MB/s
- 确保手机已连接眼镜 WiFi Direct 热点

### Q: 在哪里找到 BLE 协议文档？
- [BLE 通信协议文档](BLE_PROTOCOL.md) — 供直接使用 BLE 的原生开发者参考

---

## 下一步

- 📖 查看 [完整 API 参考文档](API_REFERENCE.md)
- 📡 查看 [BLE 通信协议文档](BLE_PROTOCOL.md)
- 🐛 在 [GitHub Issues](https://github.com/your-org/xos_glasses_sdk/issues) 报告问题
