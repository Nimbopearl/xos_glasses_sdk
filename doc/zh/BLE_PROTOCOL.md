# XOS 智能眼镜 — BLE 通信协议

> **版本:** 1.0.0  
> **最后更新:** 2026-07-03  
> **目标读者:** 在 BLE 传输层对接 XOS 智能眼镜的第三方开发者  

---

## 目录

1. [概述](#1-概述)
2. [BLE 服务与特征](#2-ble-服务与特征)
3. [设备发现](#3-设备发现)
4. [连接流程](#4-连接流程)
5. [消息协议](#5-消息协议)
6. [完整命令参考](#6-完整命令参考)
   - [6.1 连接管理](#61-连接管理)
   - [6.2 设备信息](#62-设备信息)
   - [6.3 显示控制](#63-显示控制)
   - [6.4 相机与录像](#64-相机与录像)
   - [6.5 文件管理](#65-文件管理)
   - [6.6 WiFi 管理](#66-wifi-管理)
   - [6.7 提词器](#67-提词器)
   - [6.8 通知与导航与GPS](#68-通知与导航与gps)
   - [6.9 翻译](#69-翻译)
   - [6.10 投屏](#610-投屏)
   - [6.11 AI 配置](#611-ai-配置)
   - [6.12 蓝牙外设](#612-蓝牙外设)
   - [6.13 系统](#613-系统)
7. [事件推送参考](#7-事件推送参考)
8. [错误处理](#8-错误处理)
9. [版本兼容性](#9-版本兼容性)
10. [附录：短协议映射表](#10-附录短协议映射表)

---

## 1. 概述

本文档描述了 XOS 智能眼镜使用的完整 BLE（蓝牙低功耗）通信协议。它使第三方开发者能够**在不使用官方 SDK 的情况下**直接与眼镜硬件通信——用任何支持 BLE GATT 操作的编程语言（Python、JavaScript/Web Bluetooth、C++、Swift、Kotlin、Rust 等）编写自己的客户端。

### 关键概念

| 概念 | 描述 |
|---|---|
| **JSON 有线协议** | 所有消息均为 JSON 编码的 UTF-8 字符串，通过 GATT 特征写入/读取。 |
| **短协议** | 超过约 100 个 UTF-8 字节的消息可使用缩写字段名以节省 BLE 载荷空间。 |
| **分块传输** | 大于 `(MTU − 3)` 字节的载荷会被拆分成多次 BLE 写入调用。 |
| **心跳** | 每 10 秒一次 ping/pong 周期保持连接活跃。 |
| **WiFi 卸载** | 大文件传输使用 WiFi Direct 以避免 BLE 链路饱和。 |

### 前提条件

- BLE 4.2+ 硬件（推荐 LE 安全连接）
- 能够执行 GATT 服务发现
- 理解 GATT 写入（带/不带响应）和通知订阅

---

## 2. BLE 服务与特征

有一个主服务。所有应用层通信都通过该服务进行。

### 2.1 主服务

| 属性 | 值 |
|---|---|
| **服务 UUID** | `E17B30C9-D86B-4181-8FD0-0927ACD46008` |

### 2.2 特征

| 名称 | UUID | 属性 | 描述 |
|---|---|---|---|
| **命令** (TX) | `9DF3E764-5883-4441-AAD1-248DDCF91045` | 写入（推荐带响应） | 手机 → 眼镜：发送命令和数据。 |
| **响应** (RX) | `6D71D605-4D90-4EF7-9A8F-616BAC0A337D` | 通知 | 眼镜 → 手机：订阅以接收响应、事件和推送数据。 |
| **文件数据** | `69BA8142-9C03-4E27-99E8-4E6CB79B9449` | 无响应写入 / 通知 | 用于文件块传输的专用高吞吐量特征。在传输大型二进制数据时使用，避免在命令特征上产生队头阻塞。 |

### 2.3 GATT 操作说明

```
1. 连接到设备
2. 发现服务 E17B30C9...
3. 发现特征
4. 订阅响应特征 (0x6D71D605...) 的通知  ← 必须在握手前完成
5. （可选）订阅文件数据特征 (0x69BA8142...) 的通知
6. 通过命令特征 (0x9DF3E764...) 的写入发送命令
7. 从响应特征 (0x6D71D605...) 的通知回调中读取响应
```

> **⚠️ 重要:** 如果在发送握手之前未订阅响应特征，将永远不会收到 `handshake_response`，连接将超时。

---

## 3. 设备发现

### 3.1 广播过滤

XOS 智能眼镜广播的设备名称匹配以下不区分大小写的子串之一：

| 关键字 | 示例名称 |
|---|---|
| `glass` | `XOS-Glass-001`, `SmartGlass V2` |
| `smartglasses` | `SmartGlasses Pro` |
| `coray` | `Coray-A1` |
| `exumu` | `Exumu-X` |

**推荐扫描过滤:**

```
扫描 BLE 设备 → 收集广播包 → 按本地名称过滤，
名称包含 ["glass", "smartglasses", "coray", "exumu"] 中任意一个（不区分大小写）。
```

### 3.2 广播中的服务 UUID

服务 UUID `E17B30C9-D86B-4181-8FD0-0927ACD46008` 也可能出现在扫描响应/广播数据中。在某些平台上，按特定服务 UUID 扫描比名称过滤更可靠。

```
// Android 示例
ScanFilter filter = new ScanFilter.Builder()
    .setServiceUuid(ParcelUuid.fromString("E17B30C9-D86B-4181-8FD0-0927ACD46008"))
    .build();
```

---

## 4. 连接流程

从发现到就绪状态的完整生命周期：

```
┌──────────┐                                    ┌──────────┐
│   手机   │                                    │   眼镜   │
└────┬─────┘                                    └────┬─────┘
     │                                               │
     │  1. 扫描并过滤（名称/服务 UUID）               │
     │──────────────────────────────────────────────>│
     │                                               │
     │  2. BLE 连接 (GATT)                            │
     │──────────────────────────────────────────────>│
     │                                               │
     │  3. 发现服务和特征                             │
     │──────────────────────────────────────────────>│
     │                                               │
     │  4. 订阅响应通知                               │
     │  (6D71D605-... → CCCD 写入 0x0001)           │
     │──────────────────────────────────────────────>│
     │                                               │
     │  5. 订阅文件数据通知（可选）                   │
     │──────────────────────────────────────────────>│
     │                                               │
     │  6. 握手                                       │
     │  {"type":"handshake","timestamp":1751554440000}│
     │──────────────────────────────────────────────>│
     │                                               │
     │  7. 握手响应（8秒内）                          │
     │                {"type":"handshake_response"}   │
     │<──────────────────────────────────────────────│
     │                                               │
     │  8. 连接确认（眼镜推送）                       │
     │           {"type":"connected_ack", ...}        │
     │<──────────────────────────────────────────────│
     │                                               │
     │  9. 启动心跳（每10秒 ping 一次）               │
     │  {"type":"ping"}    ↔    {"type":"pong"}      │
     │<─────────────────────────────────────────────>│
     │                                               │
     │  ═══════ 就绪 — 发送命令 ═══════               │
     │                                               │
```

### 4.1 握手详情

**手机 → 眼镜**

```json
{"type": "handshake", "timestamp": 1751554440000}
```

| 字段 | 类型 | 描述 |
|---|---|---|
| `type` | string | 始终为 `"handshake"` |
| `timestamp` | integer | 当前 UTC 毫秒级时间戳 |

**眼镜 → 手机（成功）:**

```json
{"type": "handshake_response"}
```

**超时与重试:**

- 等待响应最多 **8 秒**。
- 如果无响应，最多重试 **3 次**。
- 3 次失败后，断开连接并重新开始。

### 4.2 心跳

| 参数 | 值 |
|---|---|
| 间隔 | **10 秒** |
| 命令 | `{"type":"ping"}` → 期望 `{"type":"pong"}` |
| 最大丢失 pong 数 | **3**（30 秒静默） |

**手机发起:**

```json
// 手机 → 眼镜（每10秒）
{"type": "ping"}

// 眼镜 → 手机
{"type": "pong"}
```

如果眼镜丢失 3 个连续 ping（或手机丢失 3 个连续 pong），则认为连接**已断开**并执行完全重连。

### 4.3 连接确认

成功握手后，眼镜会自动推送 `connected_ack` 消息：

```json
{
  "type": "connected_ack",
  "device_id": "XOS-GLASS-7A3F",
  "device_model": "XOS-A1",
  "firmware_version": "2.1.0",
  "app_version": "2.1.0",
  "file_count": 45,
  "video_count": 12,
  "photo_count": 33,
  "wifi_connected": true,
  "wifi_ssid": "MyHomeWiFi",
  "wifi_ip": "192.168.1.105",
  "is_hotspot": false,
  "battery_level": 85,
  "is_charging": false,
  "bluetooth_tethering": false
}
```

| 字段 | 类型 | 描述 |
|---|---|---|
| `device_id` | string | 设备唯一标识符 |
| `device_model` | string | 硬件型号 |
| `firmware_version` | string | 语义化固件版本号 |
| `app_version` | string | 语义化配套应用版本号 |
| `file_count` | integer | 设备上文件总数 |
| `video_count` | integer | 设备上视频文件数 |
| `photo_count` | integer | 设备上照片文件数 |
| `wifi_connected` | boolean | WiFi 是否已连接 |
| `wifi_ssid` | string | 如果已连接则为 SSID，否则为空 |
| `wifi_ip` | string | 如果已连接则为 IP 地址 |
| `is_hotspot` | boolean | 眼镜是否作为 WiFi 热点运行 |
| `battery_level` | integer | 0–100% |
| `is_charging` | boolean | 充电状态 |
| `bluetooth_tethering` | boolean | 蓝牙网络共享是否激活 |

---

## 5. 消息协议

### 5.1 标准 JSON 格式

所有消息都是作为 UTF-8 字节序列发送的 JSON 对象。顶层 `type` 字段**始终必需**，决定消息语义。

```json
{"type": "command_name", "field1": "value1", "field2": 42}
```

### 5.2 短协议编码

当序列化后的 JSON 消息超过约 **100 个字符**时，眼镜和手机可以切换到**短字段名**编码以减少 BLE 载荷。

#### 规则

1. 将每个长字段名映射到其短等价名（参见[附录 §10](#10-附录短协议映射表)）。
2. 将命令 `type` 值映射到其短等价值。
3. 接收方通过检查 `t` 字段来检测短协议：如果存在，则消息使用短编码。

#### 示例

**标准:**
```json
{"type":"capture_photo","timestamp":1751554440000}
```
（49 个字符）

**简短:**
```json
{"t":"photo","ts":1751554440000}
```
（29 个字符）

#### 组合短协议

当命令类型和字段同时缩短时：

**标准:**
```json
{"type":"ble_transfer","file_path":"/sdcard/video.mp4","file_size":52428800,"file_name":"video.mp4"}
```

**简短:**
```json
{"t":"btfer","fp":"/sdcard/video.mp4","fs":52428800,"fn":"video.mp4"}
```

### 5.3 分块传输

当单条消息的字节长度超过 `(MTU − 3)` 时，必须拆分成多个块：

#### 算法

```
1. 将消息序列化为 UTF-8 字节
2. chunk_size = negotiated_MTU - 3
3. 将字节拆分为 N 个块，每个最多 chunk_size 字节
4. 按顺序将每个块写入命令特征
5. 接收方通过按顺序拼接块来重组
```

**示例（MTU = 247, chunk_size = 244）:**

```
消息（500 字节）→ 第1块（244 字节）→ 第2块（244 字节）→ 第3块（12 字节）
```

> **注意:** BLE 协议栈在 Android 和 iOS 上都按顺序投递写入。在 GATT 层面不需要显式的块索引头——接收方只需缓冲直到可解析出完整的 JSON 对象。

#### 接收方分块组装

```python
# 块重组伪代码
buffer = b""

def on_characteristic_write(data: bytes):
    global buffer
    buffer += data
    try:
        msg = json.loads(buffer.decode("utf-8"))
        buffer = b""  # 成功解析后重置
        handle_message(msg)
    except json.JSONDecodeError:
        pass  # 等待更多块
```

---

## 6. 完整命令参考

### 6.1 连接管理

---

#### 6.1.1 握手

初始化应用层会话。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `handshake` |
| **短类型** | `hs` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"handshake"` |
| `timestamp` | integer | ✅ | 毫秒级时间戳 |

**响应**

| 字段 | 类型 | 描述 |
|---|---|---|
| `type` | string | `"handshake_response"` |

**示例**

```json
// 请求
{"type": "handshake", "timestamp": 1751554440000}

// 响应
{"type": "handshake_response"}
```

---

#### 6.1.2 Ping / Pong

保活心跳。

| | |
|---|---|
| **方向** | 手机 → 眼镜（ping），眼镜 → 手机（pong） |
| **标准类型** | `ping` / `pong` |
| **短类型** | `p` / `o` |

**请求（Ping）**

```json
{"type": "ping"}
```

**响应（Pong）**

```json
{"type": "pong"}
```

**短格式:**

```json
{"t": "p"}
{"t": "o"}
```

**间隔:** 10 秒。最大丢失: 3 → 断开连接。

---

#### 6.1.3 连接确认（服务器推送）

握手成功后自动推送。完整字段参考参见 [§4.3](#43-连接确认)。

| | |
|---|---|
| **方向** | 眼镜 → 手机（仅推送） |
| **标准类型** | `connected_ack` |
| **短类型** | `conn` |

```json
{
  "type": "connected_ack",
  "device_id": "XOS-GLASS-7A3F",
  "device_model": "XOS-A1",
  "firmware_version": "2.1.0",
  "app_version": "2.1.0",
  "file_count": 45,
  "video_count": 12,
  "photo_count": 33,
  "wifi_connected": true,
  "wifi_ssid": "MyHomeWiFi",
  "wifi_ip": "192.168.1.105",
  "is_hotspot": false,
  "battery_level": 85,
  "is_charging": false,
  "bluetooth_tethering": false
}
```

---

#### 6.1.4 通知设置

配置眼镜应转发哪些类别的推送通知。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `notification_settings` |
| **短类型** | `ntfset` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"notification_settings"` |
| `enabled` | boolean | ✅ | 总开关 |
| `categories` | string[] | 否 | 启用的类别列表：`"social"`, `"message"`, `"call"`, `"system"`, `"other"` |
| `vibration` | boolean | 否 | 通知时启用触觉反馈 |
| `privacy_mode` | boolean | 否 | 在显示屏上隐藏通知内容 |

**响应**

| 字段 | 类型 | 描述 |
|---|---|---|
| `type` | string | `"notification_settings"` |
| `success` | boolean | 设置是否已应用 |

**示例**

```json
// 请求
{
  "type": "notification_settings",
  "enabled": true,
  "categories": ["message", "call"],
  "vibration": true,
  "privacy_mode": false
}

// 响应
{"type": "notification_settings", "success": true}
```

---

### 6.2 设备信息

---

#### 6.2.1 获取设置

获取所有设备配置。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `get_settings` |
| **短类型** | `gset` |

**请求**

```json
{"type": "get_settings"}
```

**响应**

```json
{
  "type": "get_settings",
  "success": true,
  "settings": {
    "brightness": 70,
    "sleep_timeout": 30,
    "volume": 50,
    "display_distance": 300,
    "rgb_ratio": {"red": 255, "green": 255, "blue": 255},
    "language": "zh-CN",
    "auto_brightness": true,
    "notification_enabled": true
  }
}
```

| 字段 | 类型 | 描述 |
|---|---|---|
| `brightness` | integer | 0–100 |
| `sleep_timeout` | integer | 自动休眠秒数 |
| `volume` | integer | 0–100 |
| `display_distance` | integer | 虚拟显示距离（厘米） |
| `rgb_ratio` | object | `{red, green, blue}` 各 0–255 |
| `language` | string | 语言区域代码 |
| `auto_brightness` | boolean | 自适应亮度 |
| `notification_enabled` | boolean | 通知转发开关 |

---

#### 6.2.2 获取状态

获取实时设备状态。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `get_status` |
| **短类型** | `gstat` |

**请求**

```json
{"type": "get_status"}
```

**响应**

```json
{
  "type": "get_status",
  "success": true,
  "status": {
    "battery_level": 72,
    "is_charging": false,
    "temperature_celsius": 38.5,
    "storage_free_bytes": 4294967296,
    "storage_total_bytes": 17179869184,
    "ram_free_bytes": 268435456,
    "uptime_seconds": 86400,
    "cpu_usage_percent": 15,
    "wifi_connected": true,
    "ble_connected": true
  }
}
```

---

#### 6.2.3 获取 WiFi 信息 / 状态

查询眼镜当前的 WiFi 连接详情。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `get_wifi_info` 或 `get_wifi_status` |
| **短类型** | `gwifi` |

**请求**

```json
{"type": "get_wifi_info"}
```

**响应**

```json
{
  "type": "get_wifi_info",
  "success": true,
  "wifi": {
    "connected": true,
    "ssid": "MyHomeWiFi",
    "ip": "192.168.1.105",
    "gateway": "192.168.1.1",
    "signal_strength": -45,
    "frequency_mhz": 5200,
    "is_hotspot": false
  }
}
```

---

#### 6.2.4 获取 / 扫描蓝牙设备

列出眼镜附近已配对或可发现的蓝牙设备。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `get_bluetooth_devices` 或 `scan_bluetooth_devices` |
| **短类型** | `gbt` / `scanbt` |

> `scan_bluetooth_devices` 执行一次全新的扫描；`get_bluetooth_devices` 返回缓存结果。

**请求**

```json
{"type": "scan_bluetooth_devices"}
```

**响应**

```json
{
  "type": "scan_bluetooth_devices",
  "success": true,
  "devices": [
    {
      "name": "AirPods Pro",
      "address": "AA:BB:CC:DD:EE:FF",
      "type": "audio",
      "paired": true,
      "connected": false,
      "rssi": -55
    },
    {
      "name": "BT Keyboard",
      "address": "11:22:33:44:55:66",
      "type": "hid",
      "paired": false,
      "connected": false,
      "rssi": -70
    }
  ]
}
```

---

#### 6.2.5 获取蓝牙网络共享状态

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `get_bluetooth_tethering_status` |
| **短类型** | `gbtt` |

**请求**

```json
{"type": "get_bluetooth_tethering_status"}
```

**响应**

```json
{
  "type": "get_bluetooth_tethering_status",
  "success": true,
  "tethering": {
    "enabled": false,
    "connected": false,
    "ip": ""
  }
}
```

---

### 6.3 显示控制

---

#### 6.3.1 设置亮度

调整显示亮度。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `set_brightness` |
| **短类型** | `bri` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"set_brightness"` |
| `brightness` | integer | ✅ | 0（最低）– 100（最高） |

**响应**

```json
{"type": "set_brightness", "success": true}
```

**示例**

```json
// 请求
{"type": "set_brightness", "brightness": 75}

// 简短
{"t": "bri", "bri": 75}

// 响应
{"type": "set_brightness", "success": true}
```

---

#### 6.3.2 设置休眠超时

配置显示屏自动休眠定时器。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `set_sleep_timeout` |
| **短类型** | `slpt` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"set_sleep_timeout"` |
| `timeout` | integer | ✅ | 显示屏休眠前秒数（0 = 永不休眠） |

**响应**

```json
{"type": "set_sleep_timeout", "success": true}
```

**示例**

```json
// 请求
{"type": "set_sleep_timeout", "timeout": 60}

// 响应
{"type": "set_sleep_timeout", "success": true}
```

---

#### 6.3.3 设置音量

调整音频输出音量。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `set_volume` |
| **短类型** | `vol` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"set_volume"` |
| `volume` | integer | ✅ | 0（静音）– 100（最大） |

**响应**

```json
{"type": "set_volume", "success": true}
```

**示例**

```json
// 请求
{"type": "set_volume", "volume": 60}

// 简短
{"t": "vol", "vol": 60}

// 响应
{"type": "set_volume", "success": true}
```

---

#### 6.3.4 设置显示距离

设置虚拟显示投影距离（影响感知大小/焦距）。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `set_display_distance` |
| **短类型** | `dispdist` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"set_display_distance"` |
| `distance` | integer | ✅ | 虚拟距离（厘米，典型值：100–500） |

**响应**

```json
{"type": "set_display_distance", "success": true}
```

**示例**

```json
// 请求
{"type": "set_display_distance", "distance": 300}

// 响应
{"type": "set_display_distance", "success": true}
```

---

#### 6.3.5 设置 RGB 比例

调整显示屏的色彩平衡。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `set_rgb_ratio` |
| **短类型** | `rgb` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"set_rgb_ratio"` |
| `red` | integer | ✅ | 0–255 |
| `green` | integer | ✅ | 0–255 |
| `blue` | integer | ✅ | 0–255 |

**响应**

```json
{"type": "set_rgb_ratio", "success": true}
```

**示例**

```json
// 请求
{"type": "set_rgb_ratio", "red": 255, "green": 240, "blue": 200}

// 简短
{"t": "rgb", "r": 255, "g": 240, "b": 200}

// 响应
{"type": "set_rgb_ratio", "success": true}
```

---

#### 6.3.6 设置变换

应用屏幕变换（旋转、镜像、偏移）用于波导对准。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `set_transform` |
| **短类型** | `xform` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"set_transform"` |
| `rotation` | integer | 否 | 旋转角度（0, 90, 180, 270） |
| `mirror_x` | boolean | 否 | 水平镜像 |
| `mirror_y` | boolean | 否 | 垂直镜像 |
| `offset_x` | integer | 否 | 水平像素偏移 |
| `offset_y` | integer | 否 | 垂直像素偏移 |
| `scale` | number | 否 | 缩放系数（0.5 – 2.0） |

**响应**

```json
{"type": "set_transform", "success": true}
```

**示例**

```json
// 请求
{
  "type": "set_transform",
  "rotation": 0,
  "mirror_x": false,
  "mirror_y": false,
  "offset_x": 0,
  "offset_y": 10,
  "scale": 1.0
}

// 响应
{"type": "set_transform", "success": true}
```

---

#### 6.3.7 桌面视口

控制桌面模式虚拟显示视口（虚拟屏幕的可见部分）。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `desktop_viewport` |
| **短类型** | `dview` |

**请求 — 设置视口**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"desktop_viewport"` |
| `x` | integer | ✅ | 左边缘（像素） |
| `y` | integer | ✅ | 上边缘（像素） |
| `w` | integer | ✅ | 宽度（像素） |
| `h` | integer | ✅ | 高度（像素） |

**请求 — 重置为默认值**

```json
{"type": "desktop_viewport", "reset": true}
```

**响应**

```json
{"type": "desktop_viewport", "success": true}
```

**示例**

```json
// 请求
{"type": "desktop_viewport", "x": 0, "y": 0, "w": 640, "h": 400}

// 简短
{"t": "dview", "x": 0, "y": 0, "w": 640, "h": 400}

// 响应
{"type": "desktop_viewport", "success": true}
```

---

#### 6.3.8 快捷中心视口

在显示屏上定位快捷中心叠加层。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `quickcenter_viewport` |
| **短类型** | `qcview` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"quickcenter_viewport"` |
| `x` | integer | ✅ | 左边缘（像素） |
| `y` | integer | ✅ | 上边缘（像素） |
| `w` | integer | ✅ | 宽度（像素） |
| `h` | integer | ✅ | 高度（像素） |

**响应**

```json
{"type": "quickcenter_viewport", "success": true}
```

**示例**

```json
// 请求
{"type": "quickcenter_viewport", "x": 100, "y": 50, "w": 200, "h": 100}

// 响应
{"type": "quickcenter_viewport", "success": true}
```

---

### 6.4 相机与录像

---

#### 6.4.1 启动相机

在眼镜显示屏上打开相机预览。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `launch_camera` |
| **短类型** | `cam_on` |

**请求**

```json
{"type": "launch_camera"}
```

**响应**

```json
{"type": "launch_camera", "success": true}
```

**示例**

```json
// 请求
{"type": "launch_camera"}

// 简短
{"t": "cam_on"}

// 响应
{"type": "launch_camera", "success": true}
```

---

#### 6.4.2 释放相机控制

关闭相机预览并释放相机硬件。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `release_camera_control` |
| **短类型** | `cam_off` |

**请求**

```json
{"type": "release_camera_control"}
```

**响应**

```json
{"type": "release_camera_control", "success": true}
```

---

#### 6.4.3 拍照

拍摄静态照片。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `capture_photo` |
| **短类型** | `photo` |

**请求**

```json
{"type": "capture_photo"}
```

**响应**

```json
{
  "type": "photo_captured",
  "success": true,
  "file_path": "/storage/photos/IMG_20260703_145500.jpg",
  "file_size": 2457600,
  "timestamp": 1751554500000
}
```

**示例**

```json
// 请求
{"type": "capture_photo"}

// 简短
{"t": "photo"}

// 响应
{
  "type": "photo_captured",
  "success": true,
  "file_path": "/storage/photos/IMG_20260703_145500.jpg",
  "file_size": 2457600,
  "timestamp": 1751554500000
}
```

> **注意:** 响应类型是 `photo_captured`（而非 `capture_photo`）。这是一个异步事件——命令触发拍照，结果在照片保存后推送。

---

#### 6.4.4 开始录像

开始视频录制。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `start_recording` |
| **短类型** | `rec_s` |

**请求**

```json
{"type": "start_recording"}
```

**响应**

```json
{
  "type": "recording_started",
  "success": true,
  "file_path": "/storage/videos/VID_20260703_145500.mp4",
  "timestamp": 1751554510000
}
```

---

#### 6.4.5 停止录像

停止正在进行的视频录制。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `stop_recording` |
| **短类型** | `rec_e` |

**请求**

```json
{"type": "stop_recording"}
```

**响应**

```json
{
  "type": "recording_stopped",
  "success": true,
  "file_path": "/storage/videos/VID_20260703_145500.mp4",
  "file_size": 52428800,
  "duration_seconds": 45.3,
  "timestamp": 1751554556000
}
```

---

#### 6.4.6 获取录制时长

查询当前录制已用时间（录制进行中时）。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `get_recording_duration` |
| **短类型** | `recdur` |

**请求**

```json
{"type": "get_recording_duration"}
```

**响应**

```json
{
  "type": "get_recording_duration",
  "success": true,
  "duration": 23.7
}
```

| 字段 | 类型 | 描述 |
|---|---|---|
| `duration` | number | 已录制秒数 |

---

#### 6.4.7 录制状态（服务器推送）

在录制期间和状态变化时定期推送。

| | |
|---|---|
| **方向** | 眼镜 → 手机（仅推送） |
| **标准类型** | `recording_state` |
| **短类型** | `recst` |

```json
{
  "type": "recording_state",
  "is_recording": true,
  "duration": 30.5
}
```

| 字段 | 类型 | 描述 |
|---|---|---|
| `is_recording` | boolean | 是否正在录制 |
| `duration` | number | 当前已用秒数（未录制时为 0） |

---

### 6.5 文件管理

---

#### 6.5.1 列出文件 / 请求文件列表

获取设备上的目录文件列表。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `list_files` 或 `request_file_list` |
| **短类型** | `ls` / `flist` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"list_files"` 或 `"request_file_list"` |
| `path` | string | 否 | 目录路径（默认：存储根目录） |
| `filter` | string | 否 | `"photo"`, `"video"`, 或 `"all"`（默认：`"all"`） |
| `offset` | integer | 否 | 分页偏移量（默认：0） |
| `limit` | integer | 否 | 最大条目数（默认：50） |

**响应 — `file_list_response`**

```json
{
  "type": "file_list_response",
  "success": true,
  "path": "/storage/",
  "total": 45,
  "offset": 0,
  "limit": 50,
  "files": [
    {
      "file_id": "f_001",
      "file_name": "IMG_20260703_145500.jpg",
      "file_path": "/storage/photos/IMG_20260703_145500.jpg",
      "file_size": 2457600,
      "type": "photo",
      "created_at": "2026-07-03T14:55:00Z",
      "duration_seconds": null
    },
    {
      "file_id": "f_002",
      "file_name": "VID_20260703_140000.mp4",
      "file_path": "/storage/videos/VID_20260703_140000.mp4",
      "file_size": 52428800,
      "type": "video",
      "created_at": "2026-07-03T14:00:00Z",
      "duration_seconds": 45.3
    }
  ]
}
```

---

#### 6.5.2 请求文件数量

获取文件数量摘要而不列出所有文件。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `request_file_count` |
| **短类型** | `fcnt` |

**请求**

```json
{"type": "request_file_count"}
```

**响应**

```json
{
  "type": "request_file_count",
  "success": true,
  "count": 45,
  "video_count": 12,
  "photo_count": 33
}
```

---

#### 6.5.3 请求文件（单个文件）

通过 ID 请求单个文件。小文件可内联返回；大文件会触发传输流程。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `request_file` |
| **短类型** | `rfile` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"request_file"` |
| `file_id` | string | ✅ | 来自 `file_list_response` 的文件 ID |

**响应（小文件 — 内联 base64）**

```json
{
  "type": "request_file",
  "success": true,
  "file_id": "f_001",
  "file_name": "IMG_20260703_145500.jpg",
  "file_size": 24576,
  "data": "/9j/4AAQSkZJRgABAQAAAQABAAD...",
  "encoding": "base64"
}
```

**响应（大文件 — 启动传输流程）**

```json
{
  "type": "request_file",
  "success": true,
  "file_id": "f_002",
  "file_name": "VID_20260703_140000.mp4",
  "file_size": 52428800,
  "requires_transfer": true
}
```

当 `requires_transfer` 为 `true` 时，继续执行 [BLE 文件传输流程](#654-ble-文件传输流程) 或 [WiFi 文件传输流程](#655-wifi-文件传输流程大文件)。

---

#### 6.5.4 BLE 文件传输流程

适用于在合理时间内可通过 BLE 传输的文件（通常 < 5 MB）。

##### 步骤 1: 发起传输

**手机 → 眼镜**

```json
{
  "type": "ble_transfer",
  "file_path": "/storage/photos/IMG_20260703_145500.jpg",
  "file_size": 2457600,
  "file_name": "IMG_20260703_145500.jpg"
}
```

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"ble_transfer"` |
| `file_path` | string | ✅ | 设备上的完整路径 |
| `file_size` | integer | ✅ | 字节数 |
| `file_name` | string | ✅ | 显示名称 |

**短格式:**

```json
{"t": "btfer", "fp": "/storage/photos/IMG_20260703_145500.jpg", "fs": 2457600, "fn": "IMG_20260703_145500.jpg"}
```

##### 步骤 2: 传输接受

**眼镜 → 手机（接受）**

```json
{"type": "ble_transfer_ack", "accepted": true}
```

**眼镜 → 手机（拒绝）**

```json
{"type": "ble_transfer_ack", "accepted": false, "reason": "File not found"}
```

##### 步骤 3: 文件传输信息

眼镜在传输数据块前发送元数据。

**眼镜 → 手机**

```json
{
  "type": "file_transfer_info",
  "file_id": "f_001",
  "total_chunks": 48,
  "file_name": "IMG_20260703_145500.jpg",
  "file_size": 2457600
}
```

| 字段 | 类型 | 描述 |
|---|---|---|
| `file_id` | string | 文件标识符 |
| `total_chunks` | integer | 预期的块数 |
| `file_name` | string | 文件名 |
| `file_size` | integer | 总字节数 |

##### 步骤 4: 确认传输信息

**手机 → 眼镜**

```json
{"type": "ble_transfer_ack", "accepted": true}
```

##### 步骤 5: 接收文件块

**眼镜 → 手机**（每个块重复）

```json
{
  "type": "file_chunk",
  "chunk_index": 12,
  "total_chunks": 48,
  "data": "SGVsbG8gV29ybGQhIFRoaXMgaXMgYSBiYXNlNjQgZW5jb2RlZCBjaHVuayBvZiBmaWxlIGRhdGEuLi4="
}
```

| 字段 | 类型 | 描述 |
|---|---|---|
| `file_id` | string | 文件标识符（如果是同一文件，第一个块之后可省略） |
| `chunk_index` | integer | 从 0 开始的块索引 |
| `total_chunks` | integer | 此文件的总块数 |
| `data` | string | Base64 编码的块载荷 |

##### 步骤 6: 确认每个块

**手机 → 眼镜**（每个块之后）

```json
{"type": "ble_chunk_ack", "chunk_index": 12}
```

##### 步骤 7: 传输完成

**眼镜 → 手机**

```json
{
  "type": "file_transfer_complete",
  "file_id": "f_001",
  "success": true,
  "checksum": "sha256:abc123..."
}
```

##### 步骤 8: 确认接收

**手机 → 眼镜**

```json
{"type": "transfer_complete", "received_files": ["f_001"]}
```

---

#### 6.5.5 WiFi 文件传输流程（大文件）

对于大文件（> 5 MB），使用 WiFi Direct 以提高速度。

##### 步骤 1: 请求 WiFi Direct 信息

**手机 → 眼镜**

```json
{"type": "get_wfd_info"}
```

**简短:**

```json
{"t": "gwfd"}
```

##### 步骤 2: WiFi Direct 信息响应

**眼镜 → 手机**

```json
{
  "type": "wfd_info_response",
  "success": true,
  "data": {
    "ssid": "XOS-Glass-7A3F",
    "ip": "192.168.49.1",
    "port": 8080,
    "password": "abc12345"
  }
}
```

| 字段 | 类型 | 描述 |
|---|---|---|
| `ssid` | string | WiFi Direct SSID |
| `ip` | string | 眼镜在 P2P 网络上的 IP |
| `port` | integer | HTTP 服务器端口 |
| `password` | string | WiFi Direct 密码短语（WPA2） |

##### 步骤 3: 连接并下载

```bash
# 客户端连接到眼镜的 WiFi Direct 网络，然后：
curl -O "http://192.168.49.1:8080/files/f_001"
```

##### 步骤 4: 传输完成（通过 BLE 反向通道）

**手机 → 眼镜**

```json
{"type": "transfer_complete", "received_files": ["f_001"]}
```

---

#### 6.5.6 请求批量传输

批量传输多个文件。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `request_transfer` |
| **短类型** | `rtfer` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"request_transfer"` |
| `file_ids` | string[] | ✅ | 要传输的文件 ID 列表 |
| `method` | string | 否 | `"ble"` 或 `"wifi"`（省略则自动检测） |

**响应**

```json
{
  "type": "request_transfer",
  "success": true,
  "message": "Transfer started",
  "file_ids": ["f_001", "f_002"],
  "method": "wifi"
}
```

---

#### 6.5.7 文件传输取消

任一方均可取消正在进行的传输。

| | |
|---|---|
| **方向** | 双向 |
| **标准类型** | `file_transfer_cancelled` |
| **短类型** | `ftcxl` |

```json
{
  "type": "file_transfer_cancelled",
  "file_id": "f_001",
  "reason": "User cancelled"
}
```

---

#### 6.5.8 传输完成

确认一个或多个文件传输成功完成。

| | |
|---|---|
| **方向** | 双向 |
| **标准类型** | `transfer_complete` |
| **短类型** | `tferok` |

```json
{
  "type": "transfer_complete",
  "received_files": ["f_001", "f_002"]
}
```

---

### 6.6 WiFi 管理

---

#### 6.6.1 扫描 WiFi

扫描眼镜周围的可用 WiFi 网络。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `scan_wifi` |
| **短类型** | `swifi` |

**请求**

```json
{"type": "scan_wifi"}
```

**响应**

```json
{
  "type": "scan_wifi",
  "success": true,
  "networks": [
    {"ssid": "MyHomeWiFi", "signal": -45, "encrypted": true, "frequency_mhz": 5200},
    {"ssid": "CoffeeShop_Free", "signal": -68, "encrypted": false, "frequency_mhz": 2412},
    {"ssid": "Neighbor_5G", "signal": -80, "encrypted": true, "frequency_mhz": 5180}
  ]
}
```

| 字段 | 类型 | 描述 |
|---|---|---|
| `networks[].ssid` | string | 网络名称 |
| `networks[].signal` | integer | RSSI（dBm） |
| `networks[].encrypted` | boolean | 是否加密 |
| `networks[].frequency_mhz` | integer | 频段 |

---

#### 6.6.2 连接 WiFi

将眼镜连接到一个 WiFi 网络。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `connect_wifi` |
| **短类型** | `cwifi` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"connect_wifi"` |
| `ssid` | string | ✅ | 网络 SSID |
| `password` | string | ✅ | 网络密码 |

**响应**

```json
{
  "type": "connect_wifi",
  "success": true,
  "ssid": "MyHomeWiFi",
  "ip": "192.168.1.105"
}
```

**错误响应:**

```json
{
  "type": "connect_wifi",
  "success": false,
  "error": "AUTH_FAILED",
  "message": "Incorrect password"
}
```

**示例**

```json
// 请求
{"type": "connect_wifi", "ssid": "MyHomeWiFi", "password": "mypassword123"}

// 简短
{"t": "cwifi", "ss": "MyHomeWiFi", "pw": "mypassword123"}

// 响应
{"type": "connect_wifi", "success": true, "ssid": "MyHomeWiFi", "ip": "192.168.1.105"}
```

---

#### 6.6.3 断开 WiFi

断开当前 WiFi 网络。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `disconnect_wifi` |
| **短类型** | `dwifi` |

**请求**

```json
{"type": "disconnect_wifi"}
```

**响应**

```json
{"type": "disconnect_wifi", "success": true}
```

---

#### 6.6.4 启用 / 禁用 WiFi

切换眼镜上的 WiFi 无线电。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `enable_wifi` / `disable_wifi` |
| **短类型** | `won` / `woff` |

**请求**

```json
{"type": "enable_wifi"}
```

**响应**

```json
{"type": "enable_wifi", "success": true}
```

```json
// 禁用
{"type": "disable_wifi"}

// 响应
{"type": "disable_wifi", "success": true}
```

---

#### 6.6.5 获取已保存的 WiFi 网络

列出设备上存储的网络。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `get_saved_wifi_networks` |
| **短类型** | `gsavedw` |

**请求**

```json
{"type": "get_saved_wifi_networks"}
```

**响应**

```json
{
  "type": "get_saved_wifi_networks",
  "success": true,
  "networks": [
    {"ssid": "MyHomeWiFi", "encrypted": true, "last_connected": "2026-07-03T10:00:00Z"},
    {"ssid": "OfficeWiFi", "encrypted": true, "last_connected": "2026-07-02T18:00:00Z"}
  ]
}
```

---

#### 6.6.6 连接已保存的 WiFi

连接到之前保存的网络（无需密码）。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `connect_saved_wifi` |
| **短类型** | `csavedw` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"connect_saved_wifi"` |
| `ssid` | string | ✅ | 已保存的网络 SSID |

**响应**

```json
{"type": "connect_saved_wifi", "success": true, "ssid": "MyHomeWiFi", "ip": "192.168.1.105"}
```

**示例**

```json
// 请求
{"type": "connect_saved_wifi", "ssid": "MyHomeWiFi"}

// 响应
{"type": "connect_saved_wifi", "success": true, "ssid": "MyHomeWiFi", "ip": "192.168.1.105"}
```

---

#### 6.6.7 忘记 WiFi 网络

从设备上移除保存的网络。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `forget_wifi_network` |
| **短类型** | `fgwifi` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"forget_wifi_network"` |
| `ssid` | string | ✅ | 要忘记的网络 SSID |

**响应**

```json
{"type": "forget_wifi_network", "success": true, "ssid": "MyHomeWiFi"}
```

---

#### 6.6.8 获取 WiFi Direct 信息

请求 WiFi Direct / 热点连接详情（用于文件传输）。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `get_wfd_info` |
| **短类型** | `gwfd` |

**请求**

```json
{"type": "get_wfd_info"}
```

**响应**

```json
{
  "type": "wfd_info_response",
  "success": true,
  "data": {
    "ssid": "XOS-Glass-7A3F",
    "ip": "192.168.49.1",
    "port": 8080,
    "password": "abc12345"
  }
}
```

---

#### 6.6.9 软AP信息（服务器推送）

当眼镜创建软件接入点时推送。

| | |
|---|---|
| **方向** | 眼镜 → 手机（仅推送） |
| **标准类型** | `softap_info` |

```json
{
  "type": "softap_info",
  "ssid": "XOS-Glass-7A3F",
  "ip": "192.168.43.1",
  "port": 8080,
  "expires_in": 300
}
```

| 字段 | 类型 | 描述 |
|---|---|---|
| `ssid` | string | 软AP SSID |
| `ip` | string | 网关 IP |
| `port` | integer | HTTP 服务器端口 |
| `expires_in` | integer | AP 关闭前的秒数 |

---

#### 6.6.10 软AP关闭（服务器推送）

软AP关闭时推送。

| | |
|---|---|
| **方向** | 眼镜 → 手机（仅推送） |
| **标准类型** | `softap_closed` |

```json
{"type": "softap_closed"}
```

---

### 6.7 提词器

提词器子系统在眼镜上显示滚动文本，用于演讲、致辞或剧本。

---

#### 6.7.1 提词器进入 / 控制

打开提词器视图并加载脚本。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `teleprompter` 或 `teleprompter_enter` 或 `teleprompter_control` |
| **短类型** | `tp` / `tp_ent` / `tp_ctrl` |

**请求 — 进入并带入内联文本**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"teleprompter"` 或 `"teleprompter_enter"` |
| `text` | string | ✅ | 脚本文本（内联，用于简短脚本） |
| `title` | string | 否 | 脚本标题 |

**请求 — 播放控制**

```json
{
  "type": "teleprompter_control",
  "action": "play"
}
```

| 字段 | 类型 | 描述 |
|---|---|---|
| `action` | string | `"play"`, `"pause"`, `"stop"`, `"next"`, `"prev"`, `"jump"` |
| `position` | number | 行号或百分比（用于 `"jump"`） |

**响应**

```json
{"type": "teleprompter", "success": true}
```

**示例**

```json
// 进入并带入脚本
{
  "type": "teleprompter_enter",
  "text": "Good morning everyone.\nToday I'd like to talk about...",
  "title": "Q3 Keynote"
}

// 控制
{"type": "teleprompter_control", "action": "play"}

// 简短
{"t": "tp_ctrl", "action": "play"}

// 响应
{"type": "teleprompter", "success": true}
```

---

#### 6.7.2 提词器配置

调整提词器显示设置。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `teleprompter_config` |
| **短类型** | `tp_cfg` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"teleprompter_config"` |
| `fontSize` | integer | 否 | 字体大小（像素，默认：24） |
| `speed` | integer | 否 | 滚动速度（1–10，默认：5） |
| `textColor` | string | 否 | 十六进制颜色（默认：`"#FFFFFF"`） |
| `backgroundColor` | string | 否 | 十六进制颜色（默认：`"#000000"`） |
| `mirrorMode` | boolean | 否 | 为反射镜设备镜像文本 |
| `lineSpacing` | number | 否 | 行高倍率 |
| `alignment` | string | 否 | `"left"`, `"center"`, `"right"` |
| `marginTop` | integer | 否 | 上边距（像素） |
| `marginBottom` | integer | 否 | 下边距（像素） |

**响应**

```json
{"type": "teleprompter_config", "success": true}
```

**示例**

```json
// 请求
{
  "type": "teleprompter_config",
  "fontSize": 28,
  "speed": 6,
  "textColor": "#FFFFFF",
  "backgroundColor": "#000000",
  "mirrorMode": false
}

// 简短
{"t": "tp_cfg", "fs": 28, "sp": 6}

// 响应
{"type": "teleprompter_config", "success": true}
```

---

#### 6.7.3 提词器同步（手机 → 眼镜）

请求当前提词器状态以进行同步。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `teleprompter_sync_request` |
| **短类型** | `tp_sr` |

**请求**

```json
{"type": "teleprompter_sync_request"}
```

**响应**

```json
{
  "type": "teleprompter_sync",
  "is_active": true,
  "is_playing": true,
  "current_line": 42,
  "total_lines": 150,
  "scroll_position": 0.28,
  "title": "Q3 Keynote",
  "config": {
    "fontSize": 28,
    "speed": 6,
    "textColor": "#FFFFFF",
    "backgroundColor": "#000000",
    "mirrorMode": false
  }
}
```

---

#### 6.7.4 提词器文件传输（大型脚本）

对于超过约 2 KB 的脚本，使用文件传输子协议。

##### 步骤 1: 发起脚本传输

**手机 → 眼镜**

```json
{
  "type": "teleprompter_file",
  "file_name": "keynote_q3.txt",
  "file_size": 8192,
  "total_chunks": 4,
  "title": "Q3 Keynote"
}
```

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"teleprompter_file"` |
| `file_name` | string | ✅ | 脚本文件名 |
| `file_size` | integer | ✅ | 总字节数 |
| `total_chunks` | integer | ✅ | 块数 |
| `title` | string | 否 | 显示标题 |

**响应**

```json
{"type": "teleprompter_received", "file_name": "keynote_q3.txt", "success": true}
```

##### 步骤 2: 发送数据块

**手机 → 眼镜**

```json
{
  "type": "teleprompter_file_chunk",
  "file_name": "keynote_q3.txt",
  "chunk_index": 2,
  "total_chunks": 4,
  "data": "R29vZCBtb3JuaW5nIGV2ZXJ5b25lLi4u"
}
```

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"teleprompter_file_chunk"` |
| `file_name` | string | ✅ | 必须与初始化时一致 |
| `chunk_index` | integer | ✅ | 从 0 开始 |
| `total_chunks` | integer | ✅ | 来自初始化 |
| `data` | string | ✅ | Base64 编码的数据块 |

##### 步骤 3: 发送完成信号

**手机 → 眼镜**

```json
{
  "type": "teleprompter_file_complete",
  "file_name": "keynote_q3.txt",
  "total_chunks": 4,
  "checksum": "sha256:def456..."
}
```

**响应**

```json
{"type": "teleprompter_file_complete", "success": true, "file_name": "keynote_q3.txt"}
```

---

#### 6.7.5 提词器服务器推送事件

眼镜在提词器操作期间推送以下事件：

##### teleprompter_scroll

```json
{
  "type": "teleprompter_scroll",
  "position": 0.35,
  "current_line": 52
}
```

##### teleprompter_page

```json
{
  "type": "teleprompter_page",
  "page": 3,
  "total_pages": 10
}
```

##### teleprompter_highlight

```json
{
  "type": "teleprompter_highlight",
  "start_line": 42,
  "end_line": 48
}
```

##### teleprompter_line_info

```json
{
  "type": "teleprompter_line_info",
  "current_line": 42,
  "total_lines": 150,
  "words_per_minute": 140,
  "estimated_remaining_seconds": 385
}
```

##### teleprompter_received

```json
{
  "type": "teleprompter_received",
  "file_name": "keynote_q3.txt",
  "success": true
}
```

---

### 6.8 通知与导航与GPS

---

#### 6.8.1 通知

推送通知以在眼镜上显示。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `notification` |
| **短类型** | `ntf` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"notification"` |
| `title` | string | ✅ | 通知标题 |
| `content` | string | ✅ | 正文文本 |
| `appName` | string | 否 | 来源应用名称（如 "微信"） |
| `packageName` | string | 否 | Android 包名 / iOS bundle ID |
| `icon` | string | 否 | Base64 图标（小 PNG） |
| `priority` | string | 否 | `"high"`, `"normal"`, `"low"` |
| `category` | string | 否 | `"message"`, `"call"`, `"social"`, `"system"`, `"other"` |
| `vibration` | boolean | 否 | 为此通知覆盖振动设置 |

**响应**

```json
{"type": "notification", "success": true}
```

**示例**

```json
// 请求
{
  "type": "notification",
  "title": "Alice",
  "content": "Hey, are you free for lunch?",
  "appName": "WeChat",
  "packageName": "com.tencent.mm",
  "priority": "high",
  "category": "message"
}

// 简短
{"t": "ntf", "ti": "Alice", "c": "Hey, are you free for lunch?", "app": "WeChat"}

// 响应
{"type": "notification", "success": true}
```

---

#### 6.8.2 开始导航

在眼镜上启动逐向导航。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `navigation_start` |
| **短类型** | `nav_s` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"navigation_start"` |
| `destination` | string | ✅ | 目的地名称或地址 |
| `dest_lat` | number | 否 | 目的地纬度 |
| `dest_lng` | number | 否 | 目的地经度 |
| `mode` | string | 否 | `"walk"`, `"drive"`, `"bike"`（默认：`"walk"`） |

**响应**

```json
{
  "type": "navigation_start",
  "success": true,
  "route": {
    "distance_meters": 1200,
    "duration_seconds": 900,
    "steps": [
      {"instruction": "Head north on Main St", "distance_meters": 200},
      {"instruction": "Turn right onto Oak Ave", "distance_meters": 500},
      {"instruction": "Arrive at destination", "distance_meters": 0}
    ]
  }
}
```

**示例**

```json
// 请求
{
  "type": "navigation_start",
  "destination": "Central Park",
  "dest_lat": 40.7829,
  "dest_lng": -73.9654,
  "mode": "walk"
}

// 简短
{"t": "nav_s", "dest": "Central Park", "dla": 40.7829, "dln": -73.9654, "mode": "walk"}

// 响应
{"type": "navigation_start", "success": true, "route": {...}}
```

---

#### 6.8.3 结束导航

停止活跃的导航。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `navigation_end` |
| **短类型** | `nav_e` |

**请求**

```json
{"type": "navigation_end"}
```

**响应**

```json
{"type": "navigation_end", "success": true}
```

---

#### 6.8.4 导航显示模式

更改导航指令在眼镜上的显示方式。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `navigation_display_mode` |
| **短类型** | `navdm` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"navigation_display_mode"` |
| `mode` | string | ✅ | `"walk"`, `"drive"`, `"bike"` |

**响应**

```json
{"type": "navigation_display_mode", "success": true}
```

**示例**

```json
// 请求
{"type": "navigation_display_mode", "mode": "drive"}

// 简短
{"t": "navdm", "mode": "drive"}

// 响应
{"type": "navigation_display_mode", "success": true}
```

---

#### 6.8.5 GPS 数据

向眼镜推送 GPS 位置数据（用于导航、照片地理标记等）。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `gps_data` |
| **短类型** | `gps` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"gps_data"` |
| `lat` | number | ✅ | 纬度 (WGS84) |
| `lng` | number | ✅ | 经度 (WGS84) |
| `accuracy` | number | 否 | 水平精度（米） |
| `speed` | number | 否 | 速度（米/秒） |
| `bearing` | number | 否 | 方位角（度，0–360） |
| `altitude` | number | 否 | 海拔（米，WGS84） |
| `timestamp` | integer | 否 | GPS 定位毫秒级时间戳 |

**响应**

```json
{"type": "gps_data", "success": true}
```

**示例**

```json
// 请求
{
  "type": "gps_data",
  "lat": 30.5723,
  "lng": 120.2154,
  "accuracy": 10.0,
  "speed": 1.5,
  "bearing": 90.0,
  "altitude": 15.2,
  "timestamp": 1751554500000
}

// 简短
{"t": "gps", "la": 30.5723, "ln": 120.2154, "ac": 10.0, "sp": 1.5, "br": 90.0}

// 响应
{"type": "gps_data", "success": true}
```

---

### 6.9 翻译

眼镜支持实时语音翻译，同时显示源语言和目标语言文本。

---

#### 6.9.1 开始翻译

激活实时翻译。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `start_translation` |
| **短类型** | `tran_s` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"start_translation"` |
| `source_lang` | string | ✅ | 源语言代码（`"auto"` 表示自动检测） |
| `target_lang` | string | ✅ | 目标语言代码（如 `"en"`, `"zh"`, `"ja"`） |

**支持的语言代码:** `"auto"`, `"zh"`, `"en"`, `"ja"`, `"ko"`, `"fr"`, `"de"`, `"es"`, `"pt"`, `"ru"`, `"ar"`, `"th"`, `"vi"`, `"it"`

**响应**

```json
{
  "type": "start_translation",
  "success": true,
  "source_lang": "auto",
  "target_lang": "en"
}
```

**示例**

```json
// 请求
{"type": "start_translation", "source_lang": "auto", "target_lang": "en"}

// 简短
{"t": "tran_s", "sl": "auto", "tl": "en"}

// 响应
{"type": "start_translation", "success": true, "source_lang": "auto", "target_lang": "en"}
```

---

#### 6.9.2 停止翻译

关闭翻译。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `stop_translation` |
| **短类型** | `tran_e` |

**请求**

```json
{"type": "stop_translation"}
```

**响应**

```json
{"type": "stop_translation", "success": true}
```

---

#### 6.9.3 更新翻译样式

自定义翻译覆盖层外观。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `update_translation_style` |
| **短类型** | `tran_sty` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"update_translation_style"` |
| `source_color` | string | 否 | 源文本颜色（十六进制，默认：`"#AAAAAA"`） |
| `target_color` | string | 否 | 目标文本颜色（十六进制，默认：`"#00FF00"`） |
| `source_font_size` | integer | 否 | 源文本字体大小（默认：14） |
| `target_font_size` | integer | 否 | 目标文本字体大小（默认：18） |
| `position` | string | 否 | `"top"`, `"bottom"`, `"center"`（默认：`"bottom"`） |
| `max_lines` | integer | 否 | 每种语言最大显示行数（默认：3） |

**响应**

```json
{"type": "update_translation_style", "success": true}
```

**示例**

```json
// 请求
{
  "type": "update_translation_style",
  "source_color": "#888888",
  "target_color": "#00FF00",
  "source_font_size": 12,
  "target_font_size": 20
}

// 响应
{"type": "update_translation_style", "success": true}
```

---

#### 6.9.4 获取翻译状态

查询翻译是否处于活跃状态。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `get_translation_status` |
| **短类型** | `gtran` |

**请求**

```json
{"type": "get_translation_status"}
```

**响应**

```json
{
  "type": "get_translation_status",
  "success": true,
  "is_active": true,
  "source_lang": "auto",
  "target_lang": "en",
  "style": {
    "source_color": "#888888",
    "target_color": "#00FF00",
    "source_font_size": 12,
    "target_font_size": 20
  }
}
```

---

#### 6.9.5 翻译结果（服务器推送）

翻译完成时推送。包含识别的源文本和翻译后的目标文本。

| | |
|---|---|
| **方向** | 眼镜 → 手机（仅推送） |
| **标准类型** | `translation_result` |
| **短类型** | `tran_r` |

```json
{
  "type": "translation_result",
  "source_text": "你好，请问餐厅在哪里？",
  "target_text": "Hello, where is the restaurant?",
  "source_lang": "zh",
  "target_lang": "en",
  "confidence": 0.95,
  "timestamp": 1751554512000
}
```

| 字段 | 类型 | 描述 |
|---|---|---|
| `source_text` | string | 原始识别的语音 |
| `target_text` | string | 翻译后文本 |
| `source_lang` | string | 检测/配置的源语言 |
| `target_lang` | string | 目标语言 |
| `confidence` | number | 语音识别置信度（0–1） |
| `timestamp` | integer | 毫秒级时间戳 |

---

### 6.10 投屏

---

#### 6.10.1 开始媒体投屏

通过 DLNA 或类似协议将媒体文件投屏到外部显示设备。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `start_media_casting` |
| **短类型** | `cast_m` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"start_media_casting"` |
| `media_path` | string | ✅ | 媒体文件路径或 URL |
| `protocol` | string | 否 | `"dlna"`（默认）, `"miracast"`, `"airplay"` |
| `fullscreen` | boolean | 否 | 全屏模式（默认：`false`） |
| `sound_enabled` | boolean | 否 | 音频输出（默认：`true`） |
| `target_device` | string | 否 | 目标设备名称/ID（省略则自动发现） |

**响应**

```json
{
  "type": "start_media_casting",
  "success": true,
  "target_device": "Living Room TV",
  "protocol": "dlna"
}
```

**示例**

```json
// 请求
{
  "type": "start_media_casting",
  "media_path": "/storage/videos/VID_20260703_140000.mp4",
  "protocol": "dlna",
  "fullscreen": true,
  "sound_enabled": true
}

// 响应
{"type": "start_media_casting", "success": true, "target_device": "Living Room TV", "protocol": "dlna"}
```

---

#### 6.10.2 开始屏幕镜像

将眼镜显示镜像到外部屏幕。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `start_screen_mirroring` |
| **短类型** | `cast_s` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"start_screen_mirroring"` |
| `protocol` | string | 否 | `"miracast"`, `"dlna"`, `"airplay"`（默认：`"miracast"`） |
| `target_device` | string | 否 | 目标设备（省略则自动发现） |

**响应**

```json
{"type": "start_screen_mirroring", "success": true, "target_device": "Meeting Room Display"}
```

---

#### 6.10.3 停止投屏

停止任何活跃的投屏或镜像会话。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `stop_casting` |
| **短类型** | `cast_e` |

**请求**

```json
{"type": "stop_casting"}
```

**响应**

```json
{"type": "stop_casting", "success": true}
```

---

### 6.11 AI 配置

---

#### 6.11.1 获取 AI 配置

获取当前 AI/助手配置。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `get_ai_config` |
| **短类型** | `gaicfg` |

**请求**

```json
{"type": "get_ai_config"}
```

**响应**

```json
{
  "type": "get_ai_config",
  "success": true,
  "config": {
    "voice_ai": {
      "enabled": true,
      "language": "zh-CN",
      "wake_word": "Hey XOS",
      "wake_sensitivity": 0.7,
      "tts_enabled": true,
      "tts_voice": "female_1",
      "tts_speed": 1.0
    },
    "vision_ai": {
      "enabled": true,
      "model": "v3",
      "auto_analyze": false,
      "confidence_threshold": 0.6
    },
    "quick_center": {
      "enabled": true,
      "trigger_words": ["translate", "identify", "what is", "search"],
      "auto_dismiss_seconds": 10
    },
    "custom_commands": [
      {"trigger": "take a photo", "action": "capture_photo"},
      {"trigger": "start recording", "action": "start_recording"}
    ]
  }
}
```

---

#### 6.11.2 同步 AI 配置

向眼镜推送完整的 AI 配置对象。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `sync_ai_config` |
| **短类型** | `saicfg` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"sync_ai_config"` |
| `config` | object | ✅ | 完整 AI 配置（与 `get_ai_config` 响应结构相同） |

**响应**

```json
{"type": "sync_ai_config", "success": true}
```

**示例**

```json
// 请求
{
  "type": "sync_ai_config",
  "config": {
    "voice_ai": {"enabled": true, "wake_word": "Hey XOS", "language": "en-US"},
    "vision_ai": {"enabled": false}
  }
}

// 响应
{"type": "sync_ai_config", "success": true}
```

---

#### 6.11.3 同步语音 AI

仅更新语音助手设置。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `sync_voice_ai` |
| **短类型** | `svai` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"sync_voice_ai"` |
| `enabled` | boolean | 否 | 启用/禁用语音 AI |
| `wake_word` | string | 否 | 唤醒词（如 `"Hey XOS"`） |
| `wake_sensitivity` | number | 否 | 0.0–1.0 |
| `language` | string | 否 | 如 `"zh-CN"`, `"en-US"` |
| `tts_enabled` | boolean | 否 | 文字转语音输出 |
| `tts_voice` | string | 否 | 语音配置 |
| `tts_speed` | number | 否 | 0.5–2.0 |

**响应**

```json
{"type": "sync_voice_ai", "success": true}
```

---

#### 6.11.4 同步视觉 AI

更新视觉/计算机视觉设置。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `sync_vision_ai` |
| **短类型** | `sviai` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"sync_vision_ai"` |
| `enabled` | boolean | 否 | 启用/禁用 |
| `model` | string | 否 | 模型标识符 |
| `auto_analyze` | boolean | 否 | 自动分析相机画面 |
| `confidence_threshold` | number | 否 | 0.0–1.0 |

**响应**

```json
{"type": "sync_vision_ai", "success": true}
```

---

#### 6.11.5 同步语音唤醒

配置唤醒词检测设置。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `sync_voice_wake` |
| **短类型** | `svw` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"sync_voice_wake"` |
| `enabled` | boolean | ✅ | 启用/禁用唤醒词 |
| `wake_word` | string | 否 | 自定义唤醒词 |
| `sensitivity` | number | 否 | 0.0–1.0 |

**响应**

```json
{"type": "sync_voice_wake", "success": true}
```

---

#### 6.11.6 同步自定义命令

推送自定义语音/手势命令列表。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `sync_custom_commands` |
| **短类型** | `sccmd` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"sync_custom_commands"` |
| `commands` | array | ✅ | `{trigger: string, action: string, params?: object}` 数组 |

**响应**

```json
{"type": "sync_custom_commands", "success": true}
```

**示例**

```json
// 请求
{
  "type": "sync_custom_commands",
  "commands": [
    {"trigger": "take a photo", "action": "capture_photo"},
    {"trigger": "start recording", "action": "start_recording"},
    {"trigger": "show time", "action": "display_text", "params": {"text": "Current time: {time}"}}
  ]
}

// 响应
{"type": "sync_custom_commands", "success": true}
```

---

#### 6.11.7 快捷中心配置

配置快捷中心覆盖层行为。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `quick_center_config` |
| **短类型** | `qccfg` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"quick_center_config"` |
| `enabled` | boolean | 否 | 启用/禁用快捷中心 |
| `trigger_words` | string[] | 否 | 激活快捷中心的词语 |
| `auto_dismiss_seconds` | integer | 否 | N 秒后自动隐藏（0 = 手动） |
| `position` | string | 否 | `"center"`, `"top-left"`, `"top-right"`, `"bottom-left"`, `"bottom-right"` |

**响应**

```json
{"type": "quick_center_config", "success": true}
```

**示例**

```json
// 请求
{
  "type": "quick_center_config",
  "trigger_words": ["translate", "identify", "what is", "search", "weather"],
  "auto_dismiss_seconds": 10,
  "position": "center"
}

// 响应
{"type": "quick_center_config", "success": true}
```

---

### 6.12 蓝牙外设

---

#### 6.12.1 连接蓝牙音频 / 配对 A2DP

配对并连接蓝牙音频设备（耳机、音箱）到眼镜。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `connect_bluetooth_audio` 或 `bluetooth_audio_pair` |
| **短类型** | `btaud` / `bta_pair` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"connect_bluetooth_audio"` 或 `"bluetooth_audio_pair"` |
| `address` | string | ✅ | 蓝牙 MAC 地址 |
| `name` | string | 否 | 设备名称（用于显示） |

**响应**

```json
{
  "type": "connect_bluetooth_audio",
  "success": true,
  "name": "AirPods Pro",
  "address": "AA:BB:CC:DD:EE:FF"
}
```

**示例**

```json
// 请求
{"type": "connect_bluetooth_audio", "address": "AA:BB:CC:DD:EE:FF", "name": "AirPods Pro"}

// 简短
{"t": "btaud", "addr": "AA:BB:CC:DD:EE:FF", "name": "AirPods Pro"}

// 响应
{"type": "connect_bluetooth_audio", "success": true, "name": "AirPods Pro", "address": "AA:BB:CC:DD:EE:FF"}
```

---

#### 6.12.2 蓝牙 HID 配对

配对蓝牙 HID 设备（键盘、鼠标、指环遥控器）到眼镜。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `bluetooth_hid_pair` |
| **短类型** | `bthid` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"bluetooth_hid_pair"` |
| `address` | string | ✅ | 蓝牙 MAC 地址 |
| `name` | string | 否 | 设备名称 |

**响应**

```json
{"type": "bluetooth_hid_pair", "success": true, "name": "BT Ring Remote", "address": "11:22:33:44:55:66"}
```

---

#### 6.12.3 蓝牙网络共享 启用 / 禁用

切换蓝牙网络共享（通过 BT PAN 共享互联网）。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `bluetooth_tethering_enable` / `bluetooth_tethering_disable` |
| **短类型** | `bton` / `btoff` |

**请求**

```json
{"type": "bluetooth_tethering_enable"}
```

**响应**

```json
{"type": "bluetooth_tethering_enable", "success": true}
```

**示例**

```json
// 启用
{"type": "bluetooth_tethering_enable"}

// 禁用
{"type": "bluetooth_tethering_disable"}

// 简短启用
{"t": "bton"}

// 简短禁用
{"t": "btoff"}
```

---

#### 6.12.4 HID 按键事件

从手机向眼镜发送键盘按键事件（当眼镜作为 HID 主机或手机控制眼镜输入时）。

##### hid_key_back

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `hid_key_back` |
| **短类型** | `hkback` |

```json
// 请求
{"type": "hid_key_back"}

// 响应
{"type": "hid_key_back", "success": true}
```

##### hid_key_home

| | |
|---|---|
| **标准类型** | `hid_key_home` |
| **短类型** | `hkhome` |

```json
{"type": "hid_key_home"}
```

##### hid_key_enter

| | |
|---|---|
| **标准类型** | `hid_key_enter` |
| **短类型** | `hkenter` |

```json
{"type": "hid_key_enter"}
```

##### hid_key_recent

| | |
|---|---|
| **标准类型** | `hid_key_recent` |
| **短类型** | `hkrecent` |

```json
{"type": "hid_key_recent"}
```

---

#### 6.12.5 HID 鼠标事件

##### hid_mouse_move

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `hid_mouse_move` |
| **短类型** | `hmmove` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"hid_mouse_move"` |
| `x` | integer | ✅ | 相对 X 轴增量 |
| `y` | integer | ✅ | 相对 Y 轴增量 |

**响应**

```json
{"type": "hid_mouse_move", "success": true}
```

**示例**

```json
// 请求
{"type": "hid_mouse_move", "x": 10, "y": -5}

// 简短
{"t": "hmmove", "x": 10, "y": -5}
```

##### hid_mouse_click

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `hid_mouse_click` |
| **短类型** | `hmclick` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"hid_mouse_click"` |
| `button` | string | ✅ | `"left"`, `"right"`, 或 `"middle"` |
| `action` | string | 否 | `"click"`, `"down"`, `"up"`, `"double"`（默认：`"click"`） |

**响应**

```json
{"type": "hid_mouse_click", "success": true}
```

**示例**

```json
// 请求
{"type": "hid_mouse_click", "button": "left"}

// 简短
{"t": "hmclick", "btn": "left"}

// 响应
{"type": "hid_mouse_click", "success": true}
```

---

### 6.13 系统

---

#### 6.13.1 重启应用

重启眼镜配套应用。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `restart_app` |
| **短类型** | `rapp` |

**请求**

```json
{"type": "restart_app"}
```

**响应**

```json
{"type": "restart_app", "success": true}
```

> **⚠️ 警告:** 这将断开 BLE 连接。连接必须重新建立。

---

#### 6.13.2 重启 BLE 服务

仅重启 BLE GATT 服务而不重启整个应用。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `restart_ble_service` |
| **短类型** | `rble` |

**请求**

```json
{"type": "restart_ble_service"}
```

**响应**

```json
{"type": "restart_ble_service", "success": true}
```

> **⚠️ 警告:** 这将暂时断开 BLE 连接。短暂延迟（约 2 秒）后重新连接。

---

#### 6.13.3 安装应用（空中升级）

通过空中升级在眼镜上安装或更新应用。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `install_app` |
| **短类型** | `iapk` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"install_app"` |
| `package_name` | string | ✅ | 应用包/绑定标识符 |
| `file_url` | string | ✅ | APK/IPA 下载链接 |
| `version` | string | 否 | 版本字符串 |
| `checksum` | string | 否 | `"sha256:..."` 用于校验 |

**响应**

```json
{
  "type": "install_app",
  "success": true,
  "package_name": "com.example.app",
  "status": "downloading"
}
```

**进度更新（服务器推送）:**

```json
{
  "type": "install_app",
  "package_name": "com.example.app",
  "status": "installing",
  "progress": 75
}
```

**完成:**

```json
{
  "type": "install_app",
  "success": true,
  "package_name": "com.example.app",
  "status": "completed"
}
```

**示例**

```json
// 请求
{
  "type": "install_app",
  "package_name": "com.example.app",
  "file_url": "https://updates.example.com/app_v2.apk",
  "version": "2.0.0",
  "checksum": "sha256:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
}

// 响应（确认）
{
  "type": "install_app",
  "success": true,
  "package_name": "com.example.app",
  "status": "downloading"
}
```

---

#### 6.13.4 同步提醒

向眼镜推送提醒列表。

| | |
|---|---|
| **方向** | 手机 → 眼镜 |
| **标准类型** | `sync_reminders` |
| **短类型** | `srem` |

**请求**

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | `"sync_reminders"` |
| `reminders` | array | ✅ | 提醒对象列表 |
| `reminders[].id` | string | ✅ | 唯一提醒 ID |
| `reminders[].title` | string | ✅ | 提醒标题 |
| `reminders[].time` | string | ✅ | ISO 8601 日期时间 |
| `reminders[].repeat_type` | string | 否 | `"none"`, `"daily"`, `"weekly"`, `"monthly"`, `"custom"` |
| `reminders[].repeat_days` | integer[] | 否 | 星期几（1=周一，7=周日），用于每周重复 |
| `reminders[].note` | string | 否 | 附加备注 |
| `reminders[].enabled` | boolean | 否 | 默认：`true` |

**响应**

```json
{"type": "sync_reminders", "success": true, "count": 3}
```

**示例**

```json
// 请求
{
  "type": "sync_reminders",
  "reminders": [
    {"id": "r1", "title": "Team standup", "time": "2026-07-03T09:00:00+08:00", "repeat_type": "daily"},
    {"id": "r2", "title": "Take medication", "time": "2026-07-03T12:00:00+08:00", "repeat_type": "daily"},
    {"id": "r3", "title": "Pick up dry cleaning", "time": "2026-07-03T17:30:00+08:00", "repeat_type": "none"}
  ]
}

// 响应
{"type": "sync_reminders", "success": true, "count": 3}
```

---

## 7. 事件推送参考

这些消息是**自主推送**的——从眼镜 → 手机方向。订阅响应特征（通知）以接收它们。

### 7.1 连接事件

| 事件类型 | 短类型 | 描述 |
|---|---|---|
| `connected_ack` | `conn` | 握手后的设备信息 |
| `handshake_response` | `hsr` | 握手确认 |

### 7.2 相机与录像事件

| 事件类型 | 短类型 | 描述 |
|---|---|---|
| `recording_state` | `recst` | 定期录制状态 |
| `photo_captured` | `picap` | 照片拍摄成功 |
| `recording_started` | `recsta` | 录制已开始 |
| `recording_stopped` | `recsto` | 录制已结束 |

### 7.3 文件事件

| 事件类型 | 短类型 | 描述 |
|---|---|---|
| `file_update` | `fupd` | 文件系统变更 |
| `file_transfer_info` | `fti` | 传输元数据 |
| `file_chunk` | `fchk` | 文件数据块 |
| `file_transfer_complete` | `ftc` | 传输完成 |
| `file_transfer_cancelled` | `ftcxl` | 传输已取消 |

**file_update 示例:**

```json
{
  "type": "file_update",
  "file_count": 46,
  "video_count": 13,
  "photo_count": 33
}
```

### 7.4 WiFi 事件

| 事件类型 | 短类型 | 描述 |
|---|---|---|
| `wfd_info` | `wfdi` | WiFi Direct 信息可用 |
| `wfd_info_response` | `wfdir` | WiFi Direct 连接详情 |
| `softap_info` | `sapi` | 软AP 已创建 |
| `softap_closed` | `sapc` | 软AP 已终止 |

### 7.5 提词器事件

| 事件类型 | 短类型 | 描述 |
|---|---|---|
| `teleprompter_scroll` | `tp_sc` | 滚动位置更新 |
| `teleprompter_page` | `tp_pg` | 翻页 |
| `teleprompter_highlight` | `tp_hl` | 高亮范围 |
| `teleprompter_line_info` | `tp_li` | 行/速度信息 |
| `teleprompter_received` | `tp_rcv` | 脚本已接收 |
| `teleprompter_sync` | `tp_sync` | 同步状态响应 |

### 7.6 翻译事件

| 事件类型 | 短类型 | 描述 |
|---|---|---|
| `translation_result` | `tran_r` | 新翻译输出 |

---

## 8. 错误处理

### 8.1 错误响应格式

当命令失败时，眼镜回复一个错误对象：

```json
{
  "type": "error",
  "code": "INVALID_PARAMS",
  "message": "Missing required field: brightness",
  "command_type": "set_brightness",
  "timestamp": 1751554500000
}
```

| 字段 | 类型 | 必需 | 描述 |
|---|---|---|---|
| `type` | string | ✅ | 始终为 `"error"` |
| `code` | string | ✅ | 机器可读的错误代码 |
| `message` | string | ✅ | 人类可读的描述 |
| `command_type` | string | 否 | 触发错误的命令 |
| `details` | object | 否 | 额外的结构化信息 |

**短格式:**

```json
{"t": "err", "code": "INVALID_PARAMS", "m": "Missing required field: brightness"}
```

### 8.2 错误代码

| 代码 | 描述 |
|---|---|
| `INVALID_PARAMS` | 缺少或无效的必需字段 |
| `INVALID_COMMAND` | 未知命令类型 |
| `NOT_CONNECTED` | 操作需要 WiFi/蓝牙连接 |
| `AUTH_FAILED` | WiFi 认证失败 |
| `NETWORK_ERROR` | WiFi/网络不可用 |
| `FILE_NOT_FOUND` | 请求的文件不存在 |
| `FILE_TOO_LARGE` | 文件超出传输限制 |
| `TRANSFER_IN_PROGRESS` | 另一个传输正在进行中 |
| `TRANSFER_FAILED` | 传输遇到错误 |
| `CAMERA_IN_USE` | 相机正在使用中 |
| `RECORDING_IN_PROGRESS` | 正在录制中 |
| `NOT_RECORDING` | 没有可停止的活跃录制 |
| `STORAGE_FULL` | 设备存储已满 |
| `BATTERY_LOW` | 电量过低，无法操作 |
| `PERMISSION_DENIED` | 操作需要用户授权 |
| `DEVICE_BUSY` | 硬件资源不可用 |
| `TIMEOUT` | 操作超时 |
| `UNSUPPORTED` | 此型号/固件不支持该功能 |
| `INTERNAL_ERROR` | 意外的内部错误 |

### 8.3 客户端错误处理最佳实践

```python
def handle_error(error: dict):
    code = error.get("code", "UNKNOWN")
    
    if code == "TRANSFER_IN_PROGRESS":
        # 等待或取消现有传输
        pass
    elif code == "BATTERY_LOW":
        # 通知用户，稍后重试
        pass
    elif code == "STORAGE_FULL":
        # 提示用户释放空间
        pass
    elif code == "TIMEOUT":
        # 使用指数退避重试
        pass
    elif code == "AUTH_FAILED":
        # 重新提示输入凭据
        pass
    else:
        # 记录并报告
        log_error(code, error.get("message"))
```

### 8.4 超时处理

| 操作 | 超时 | 备注 |
|---|---|---|
| 握手响应 | 8 秒 | 最多重试 3 次 |
| 心跳 pong | 10 秒 | 最多丢失 3 次后断开连接 |
| 命令响应 | 15 秒 | 通用命令超时 |
| 文件传输块确认 | 30 秒 | 每个块的超时 |
| WiFi 扫描 | 15 秒 | 网络扫描持续时间 |
| WiFi 连接 | 30 秒 | 连接超时 |
| 应用安装 | 300 秒 | OTA 下载 + 安装 |

---

## 9. 版本兼容性

### 9.1 协议版本控制

协议版本通过 `connected_ack` 中的 `firmware_version` 和 `app_version` 字段推断。没有显式的协议版本协商——客户端应向前兼容未知字段。

### 9.2 兼容性矩阵

| 固件 | 协议变更 |
|---|---|
| 1.x | 初始协议。仅基本命令。无短协议。 |
| 2.0 | 添加短协议、分块传输、提词器、翻译。 |
| 2.1 | 添加投屏、AI 配置同步、提醒、蓝牙外设、桌面视口、快捷中心视口。 |

### 9.3 向前兼容规则

1. **忽略未知字段**——永远不要因为有额外字段而拒绝消息。
2. **忽略未知的 `type` 值**——可能会添加新的命令类型。
3. **优雅降级**——如果命令返回 `UNSUPPORTED`，则回退或跳过。
4. **检查 `firmware_version`**——使用语义化版本比较来控制功能可用性。

```python
def supports_feature(firmware_version: str, min_version: str) -> bool:
    from packaging.version import Version
    return Version(firmware_version) >= Version(min_version)

if supports_feature(connected_ack["firmware_version"], "2.1.0"):
    # 投屏功能可用
    send_command({"type": "start_media_casting", ...})
else:
    # 优雅跳过
    log_info("固件版本 < 2.1.0 不支持投屏功能")
```

---

## 10. 附录：短协议映射表

### 10.1 命令类型短码

| 标准类型 | 短码 | 分类 |
|---|---|---|
| `handshake` | `hs` | 连接 |
| `handshake_response` | `hsr` | 连接 |
| `ping` | `p` | 连接 |
| `pong` | `o` | 连接 |
| `connected_ack` | `conn` | 连接 |
| `notification_settings` | `ntfset` | 连接 |
| `get_settings` | `gset` | 设备信息 |
| `get_status` | `gstat` | 设备信息 |
| `get_wifi_info` | `gwifi` | 设备信息 |
| `get_wifi_status` | `gwifi` | 设备信息 |
| `get_bluetooth_devices` | `gbt` | 设备信息 |
| `scan_bluetooth_devices` | `scanbt` | 设备信息 |
| `get_bluetooth_tethering_status` | `gbtt` | 设备信息 |
| `set_brightness` | `bri` | 显示 |
| `set_sleep_timeout` | `slpt` | 显示 |
| `set_volume` | `vol` | 显示 |
| `set_display_distance` | `dispdist` | 显示 |
| `set_rgb_ratio` | `rgb` | 显示 |
| `set_transform` | `xform` | 显示 |
| `desktop_viewport` | `dview` | 显示 |
| `quickcenter_viewport` | `qcview` | 显示 |
| `launch_camera` | `cam_on` | 相机 |
| `release_camera_control` | `cam_off` | 相机 |
| `capture_photo` | `photo` | 相机 |
| `photo_captured` | `picap` | 相机 |
| `start_recording` | `rec_s` | 相机 |
| `stop_recording` | `rec_e` | 相机 |
| `recording_started` | `recsta` | 相机 |
| `recording_stopped` | `recsto` | 相机 |
| `get_recording_duration` | `recdur` | 相机 |
| `recording_state` | `recst` | 相机 |
| `list_files` | `ls` | 文件 |
| `request_file_list` | `flist` | 文件 |
| `file_list_response` | `flistr` | 文件 |
| `request_file_count` | `fcnt` | 文件 |
| `request_file` | `rfile` | 文件 |
| `request_transfer` | `rtfer` | 文件 |
| `ble_transfer` | `btfer` | 文件 |
| `ble_transfer_ack` | `btfack` | 文件 |
| `file_transfer_info` | `fti` | 文件 |
| `file_chunk` | `fchk` | 文件 |
| `ble_chunk_ack` | `bchack` | 文件 |
| `file_transfer_complete` | `ftc` | 文件 |
| `file_transfer_cancelled` | `ftcxl` | 文件 |
| `transfer_complete` | `tferok` | 文件 |
| `file_update` | `fupd` | 文件 |
| `scan_wifi` | `swifi` | WiFi |
| `connect_wifi` | `cwifi` | WiFi |
| `disconnect_wifi` | `dwifi` | WiFi |
| `enable_wifi` | `won` | WiFi |
| `disable_wifi` | `woff` | WiFi |
| `get_saved_wifi_networks` | `gsavedw` | WiFi |
| `connect_saved_wifi` | `csavedw` | WiFi |
| `forget_wifi_network` | `fgwifi` | WiFi |
| `get_wfd_info` | `gwfd` | WiFi |
| `wfd_info_response` | `wfdir` | WiFi |
| `wfd_info` | `wfdi` | WiFi |
| `softap_info` | `sapi` | WiFi |
| `softap_closed` | `sapc` | WiFi |
| `teleprompter` | `tp` | 提词器 |
| `teleprompter_enter` | `tp_ent` | 提词器 |
| `teleprompter_control` | `tp_ctrl` | 提词器 |
| `teleprompter_config` | `tp_cfg` | 提词器 |
| `teleprompter_sync_request` | `tp_sr` | 提词器 |
| `teleprompter_sync` | `tp_sync` | 提词器 |
| `teleprompter_file` | `tp_file` | 提词器 |
| `teleprompter_file_chunk` | `tp_fchk` | 提词器 |
| `teleprompter_file_complete` | `tp_fok` | 提词器 |
| `teleprompter_scroll` | `tp_sc` | 提词器 |
| `teleprompter_page` | `tp_pg` | 提词器 |
| `teleprompter_highlight` | `tp_hl` | 提词器 |
| `teleprompter_line_info` | `tp_li` | 提词器 |
| `teleprompter_received` | `tp_rcv` | 提词器 |
| `notification` | `ntf` | 通知 |
| `navigation_start` | `nav_s` | 导航 |
| `navigation_end` | `nav_e` | 导航 |
| `navigation_display_mode` | `navdm` | 导航 |
| `gps_data` | `gps` | GPS |
| `start_translation` | `tran_s` | 翻译 |
| `stop_translation` | `tran_e` | 翻译 |
| `update_translation_style` | `tran_sty` | 翻译 |
| `get_translation_status` | `gtran` | 翻译 |
| `translation_result` | `tran_r` | 翻译 |
| `start_media_casting` | `cast_m` | 投屏 |
| `start_screen_mirroring` | `cast_s` | 投屏 |
| `stop_casting` | `cast_e` | 投屏 |
| `get_ai_config` | `gaicfg` | AI |
| `sync_ai_config` | `saicfg` | AI |
| `sync_voice_ai` | `svai` | AI |
| `sync_vision_ai` | `sviai` | AI |
| `sync_voice_wake` | `svw` | AI |
| `sync_custom_commands` | `sccmd` | AI |
| `quick_center_config` | `qccfg` | AI |
| `connect_bluetooth_audio` | `btaud` | 蓝牙外设 |
| `bluetooth_audio_pair` | `bta_pair` | 蓝牙外设 |
| `bluetooth_hid_pair` | `bthid` | 蓝牙外设 |
| `bluetooth_tethering_enable` | `bton` | 蓝牙外设 |
| `bluetooth_tethering_disable` | `btoff` | 蓝牙外设 |
| `hid_key_back` | `hkback` | 蓝牙外设 |
| `hid_key_home` | `hkhome` | 蓝牙外设 |
| `hid_key_enter` | `hkenter` | 蓝牙外设 |
| `hid_key_recent` | `hkrecent` | 蓝牙外设 |
| `hid_mouse_move` | `hmmove` | 蓝牙外设 |
| `hid_mouse_click` | `hmclick` | 蓝牙外设 |
| `restart_app` | `rapp` | 系统 |
| `restart_ble_service` | `rble` | 系统 |
| `install_app` | `iapk` | 系统 |
| `sync_reminders` | `srem` | 系统 |
| `error` | `err` | 错误 |

### 10.2 字段名短码

| 标准字段 | 短码 | 类型 |
|---|---|---|
| `type` | `t` | string |
| `success` | `s` | boolean |
| `message` | `m` | string |
| `text` | `txt` | string |
| `title` | `ti` | string |
| `content` | `c` | string |
| `file_path` | `fp` | string |
| `file_size` | `fs` | integer |
| `file_name` | `fn` | string |
| `file_id` | `fid` | string |
| `file_ids` | `fids` | array |
| `file_count` | `fc` | integer |
| `chunk_index` | `ci` | integer |
| `total_chunks` | `tc` | integer |
| `timestamp` | `ts` | integer |
| `lat` | `la` | number |
| `lng` | `ln` | number |
| `accuracy` | `ac` | number |
| `speed` | `sp` | number |
| `bearing` | `br` | number |
| `altitude` | `alt` | number |
| `ssid` | `ss` | string |
| `password` | `pw` | string |
| `ip` | `ip` | string |
| `data` | `d` | string |
| `length` | `l` | integer |
| `count` | `cnt` | integer |
| `device_id` | `did` | string |
| `device_model` | `dm` | string |
| `firmware_version` | `fv` | string |
| `app_version` | `av` | string |
| `battery_level` | `bat` | integer |
| `is_charging` | `chg` | boolean |
| `wifi_connected` | `wc` | boolean |
| `wifi_ssid` | `ws` | string |
| `wifi_ip` | `wip` | string |
| `is_hotspot` | `hs` | boolean |
| `bluetooth_tethering` | `btt` | boolean |
| `video_count` | `vc` | integer |
| `photo_count` | `pc` | integer |
| `brightness` | `bri` | integer |
| `timeout` | `to` | integer |
| `volume` | `vol` | integer |
| `distance` | `dist` | integer |
| `red` | `r` | integer |
| `green` | `g` | integer |
| `blue` | `b` | integer |
| `rotation` | `rot` | integer |
| `mirror_x` | `mx` | boolean |
| `mirror_y` | `my` | boolean |
| `offset_x` | `ox` | integer |
| `offset_y` | `oy` | integer |
| `scale` | `scl` | number |
| `x` | `x` | integer |
| `y` | `y` | integer |
| `w` | `w` | integer |
| `h` | `h` | integer |
| `reset` | `rst` | boolean |
| `duration` | `dur` | number |
| `duration_seconds` | `durs` | number |
| `is_recording` | `ir` | boolean |
| `accepted` | `acc` | boolean |
| `reason` | `rsn` | string |
| `method` | `mtd` | string |
| `requires_transfer` | `rtf` | boolean |
| `checksum` | `csum` | string |
| `received_files` | `rfiles` | array |
| `networks` | `nets` | array |
| `signal` | `sig` | integer |
| `encrypted` | `enc` | boolean |
| `frequency_mhz` | `freq` | integer |
| `port` | `port` | integer |
| `expires_in` | `exp` | integer |
| `action` | `act` | string |
| `position` | `pos` | number |
| `current_line` | `cl` | integer |
| `total_lines` | `tl` | integer |
| `total_pages` | `tpg` | integer |
| `page` | `pg` | integer |
| `start_line` | `sl` | integer |
| `end_line` | `el` | integer |
| `words_per_minute` | `wpm` | integer |
| `estimated_remaining_seconds` | `ers` | integer |
| `is_active` | `ia` | boolean |
| `is_playing` | `ip` | boolean |
| `scroll_position` | `spos` | number |
| `fontSize` | `fs` | integer |
| `textColor` | `tc` | string |
| `backgroundColor` | `bgc` | string |
| `mirrorMode` | `mm` | boolean |
| `lineSpacing` | `ls` | number |
| `alignment` | `al` | string |
| `marginTop` | `mt` | integer |
| `marginBottom` | `mb` | integer |
| `appName` | `app` | string |
| `packageName` | `pkg` | string |
| `priority` | `pri` | string |
| `category` | `cat` | string |
| `vibration` | `vib` | boolean |
| `privacy_mode` | `priv` | boolean |
| `categories` | `cats` | array |
| `enabled` | `en` | boolean |
| `destination` | `dest` | string |
| `dest_lat` | `dla` | number |
| `dest_lng` | `dln` | number |
| `mode` | `mode` | string |
| `source_lang` | `sl` | string |
| `target_lang` | `tl` | string |
| `source_text` | `stxt` | string |
| `target_text` | `ttxt` | string |
| `confidence` | `conf` | number |
| `source_color` | `sc` | string |
| `target_color` | `tgc` | string |
| `source_font_size` | `sfs` | integer |
| `target_font_size` | `tfs` | integer |
| `media_path` | `mp` | string |
| `protocol` | `prot` | string |
| `fullscreen` | `full` | boolean |
| `sound_enabled` | `snd` | boolean |
| `target_device` | `tdev` | string |
| `config` | `cfg` | object |
| `settings` | `sets` | object |
| `status` | `stat` | object |
| `wake_word` | `ww` | string |
| `wake_sensitivity` | `wsens` | number |
| `sensitivity` | `sens` | number |
| `tts_enabled` | `ttse` | boolean |
| `tts_voice` | `ttsv` | string |
| `tts_speed` | `ttss` | number |
| `language` | `lang` | string |
| `model` | `mdl` | string |
| `auto_analyze` | `aan` | boolean |
| `confidence_threshold` | `cth` | number |
| `trigger_words` | `trw` | array |
| `auto_dismiss_seconds` | `ads` | integer |
| `custom_commands` | `ccmds` | array |
| `commands` | `cmds` | array |
| `trigger` | `trig` | string |
| `params` | `prms` | object |
| `address` | `addr` | string |
| `name` | `name` | string |
| `devices` | `devs` | array |
| `button` | `btn` | string |
| `package_name` | `pname` | string |
| `file_url` | `furl` | string |
| `version` | `ver` | string |
| `progress` | `prog` | integer |
| `reminders` | `rems` | array |
| `id` | `id` | string |
| `time` | `time` | string |
| `repeat_type` | `rpt` | string |
| `repeat_days` | `rpd` | array |
| `note` | `note` | string |
| `code` | `code` | string |
| `command_type` | `cmd` | string |
| `details` | `det` | object |
| `encoding` | `encd` | string |
| `type` (file) | `ftype` | string |
| `created_at` | `cat` | string |
| `temperature_celsius` | `tmp` | number |
| `storage_free_bytes` | `sfb` | integer |
| `storage_total_bytes` | `stb` | integer |
| `ram_free_bytes` | `rfb` | integer |
| `uptime_seconds` | `upt` | integer |
| `cpu_usage_percent` | `cpu` | number |
| `ble_connected` | `blc` | boolean |
| `path` | `path` | string |
| `filter` | `flt` | string |
| `offset` | `off` | integer |
| `limit` | `lim` | integer |
| `total` | `tot` | integer |
| `files` | `fils` | array |
| `gateway` | `gw` | string |
| `signal_strength` | `sigstr` | integer |
| `last_connected` | `lconn` | string |

### 10.3 短协议检测

```
if "t" in message:
    # 短协议 — 使用短码表
    command_type = SHORT_TO_STANDARD_TYPE[message["t"]]
else:
    # 标准协议
    command_type = message["type"]
```

### 10.4 实现参考

```python
# 短协议编码辅助函数
STANDARD_TO_SHORT_FIELD = {
    "type": "t", "success": "s", "message": "m",
    "text": "txt", "title": "ti", "content": "c",
    "file_path": "fp", "file_size": "fs", "file_name": "fn",
    "file_id": "fid", "chunk_index": "ci", "total_chunks": "tc",
    "timestamp": "ts", "lat": "la", "lng": "ln",
    "accuracy": "ac", "speed": "sp", "bearing": "br",
    "ssid": "ss", "password": "pw", "ip": "ip",
    # ... （完整表格见上文）
}

STANDARD_TO_SHORT_TYPE = {
    "ping": "p", "pong": "o", "handshake": "hs",
    "capture_photo": "photo", "start_recording": "rec_s",
    "stop_recording": "rec_e",
    # ... （完整表格见 §10.1）
}

def encode_short(message: dict) -> dict:
    """将标准消息转换为短协议。"""
    result = {}
    for key, value in message.items():
        if key == "type":
            result["t"] = STANDARD_TO_SHORT_TYPE.get(value, value)
        else:
            short_key = STANDARD_TO_SHORT_FIELD.get(key, key)
            # 递归编码嵌套对象/数组
            if isinstance(value, dict):
                result[short_key] = encode_short(value)
            elif isinstance(value, list):
                result[short_key] = [
                    encode_short(item) if isinstance(item, dict) else item
                    for item in value
                ]
            else:
                result[short_key] = value
    return result

def should_use_short(message: dict) -> bool:
    """确定是否应使用短协议。"""
    json_str = json.dumps(message, separators=(",", ":"), ensure_ascii=False)
    return len(json_str.encode("utf-8")) > 100
```

---

> **文档版本:** 1.0.0  
> **维护:** XOS 智能眼镜工程团队  
> **问题/反馈:** dev@xosglasses.com
