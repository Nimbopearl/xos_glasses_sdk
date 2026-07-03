# XOS Glasses SDK

用于通过蓝牙低功耗（BLE）控制 XOS 智能眼镜的 Flutter 开发包。

## 功能特性

- **设备发现** — 扫描附近 XOS 眼镜设备
- **配对与连接** — 配对、连接、自动重连（含握手/心跳）
- **设备信息** — 电量、固件版本、IP 地址、WiFi 状态
- **显示控制** — 亮度、休眠、视口、RGB 色彩比例
- **文件传输** — 浏览、下载、上传文件（BLE + WiFi Direct 双通道）
- **媒体控制** — 拍照、录像、相机预览
- **AI 配置** — 语音 AI、视觉 AI、快捷中心触发词
- **翻译** — 实时语音翻译
- **数据转发** — GPS、通知、导航、提醒
- **提词器** — 脚本同步、滚动位置追踪
- **投屏** — DLNA/RTSP 媒体投屏和屏幕镜像
- **系统** — OTA 重启、WiFi 管理、蓝牙共享、HID 控制

## 快速开始

### 安装

在 `pubspec.yaml` 中添加依赖：

```yaml
dependencies:
  xos_glasses_sdk: ^0.0.1
```

### Android 权限

在 `AndroidManifest.xml` 中添加：

```xml
<uses-permission android:name="android.permission.BLUETOOTH" />
<uses-permission android:name="android.permission.BLUETOOTH_ADMIN" />
<uses-permission android:name="android.permission.BLUETOOTH_SCAN" />
<uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />
```

### 基础用法

```dart
import 'package:xos_glasses_sdk/xos_glasses_sdk.dart';

final sdk = await XOSGlassesSDK.init(
  config: GlassesSDKConfig(enableDebugLog: true),
);

// 发现设备
sdk.onDeviceDiscovered.listen((device) {
  print('发现: ${device.name} (${device.deviceId})');
});
await sdk.startDiscovery();

// 连接
await sdk.connect('device_mac_address');

// 控制
await sdk.setBrightness(80);
await sdk.capturePhoto();
await sdk.sendGPS(lat: 30.5, lng: 120.2);

// 监听状态
sdk.onDeviceInfoChanged.listen((info) {
  print('电量: ${info.batteryLevel}%');
});

// 释放资源
sdk.dispose();
```

## 架构

```
XOSGlassesSDK (公开 API)
├── ConnectionManager     — BLE 扫描/连接/握手/心跳/重连
├── CommandTransmitter    — 命令编码/短协议/分片发送
├── FileTransferChannel   — BLE + WiFi Direct 双通道文件传输
├── MediaController       — 相机/录像/投屏
├── AIManager             — AI 配置同步/快捷中心
├── ForwardController     — GPS/通知/导航/翻译
└── SettingsManager       — 显示/WiFi/蓝牙/系统
```

## 文档

- [快速开始指南 (中文)](doc/zh/QUICK_START.md) | [Quick Start (English)](doc/en/QUICK_START.md)
- [API 参考 (中文)](doc/zh/API_REFERENCE.md) | [API Reference (English)](doc/en/API_REFERENCE.md)
- [BLE 通信协议 (中文)](doc/zh/BLE_PROTOCOL.md) | [BLE Protocol (English)](doc/en/BLE_PROTOCOL.md)

## 许可证

MIT
