# XOS Smart Glasses — BLE Communication Protocol

> **Version:** 1.0.0  
> **Last Updated:** 2026-07-03  
> **Audience:** Third-party developers integrating with XOS smart glasses at the BLE transport layer  

---

## Table of Contents

1. [Overview](#1-overview)
2. [BLE Service & Characteristics](#2-ble-service--characteristics)
3. [Device Discovery](#3-device-discovery)
4. [Connection Flow](#4-connection-flow)
5. [Message Protocol](#5-message-protocol)
6. [Complete Command Reference](#6-complete-command-reference)
   - [6.1 Connection Management](#61-connection-management)
   - [6.2 Device Info](#62-device-info)
   - [6.3 Display Control](#63-display-control)
   - [6.4 Camera & Recording](#64-camera--recording)
   - [6.5 File Management](#65-file-management)
   - [6.6 WiFi Management](#66-wifi-management)
   - [6.7 Teleprompter](#67-teleprompter)
   - [6.8 Notifications & Navigation & GPS](#68-notifications--navigation--gps)
   - [6.9 Translation](#69-translation)
   - [6.10 Casting](#610-casting)
   - [6.11 AI Configuration](#611-ai-configuration)
   - [6.12 Bluetooth Peripherals](#612-bluetooth-peripherals)
   - [6.13 System](#613-system)
7. [Event Push Reference](#7-event-push-reference)
8. [Error Handling](#8-error-handling)
9. [Version Compatibility](#9-version-compatibility)
10. [Appendix: Short Protocol Mapping Tables](#10-appendix-short-protocol-mapping-tables)

---

## 1. Overview

This document describes the complete BLE (Bluetooth Low Energy) communication protocol used by XOS Smart Glasses. It enables third-party developers to communicate directly with the glasses hardware **without using the official SDK** — write your own client in any language that supports BLE GATT operations (Python, JavaScript/Web Bluetooth, C++, Swift, Kotlin, Rust, etc.).

### Key Concepts

| Concept | Description |
|---|---|
| **JSON wire protocol** | All messages are JSON-encoded UTF-8 strings written to / read from GATT characteristics. |
| **Short protocol** | Messages exceeding ~100 UTF-8 bytes may use abbreviated field names to conserve BLE payload space. |
| **Chunked transmission** | Payloads larger than `(MTU − 3)` bytes are split into multiple BLE write calls. |
| **Heartbeat** | A ping/pong cycle every 10 seconds keeps the connection alive. |
| **WiFi offload** | Large file transfers use WiFi Direct to avoid saturating the BLE link. |

### Prerequisites

- BLE 4.2+ hardware (LE Secure Connections recommended)
- Ability to perform GATT service discovery
- Understanding of GATT write (with/without response) and notification subscriptions

---

## 2. BLE Service & Characteristics

There is one primary service. All application-level communication flows through it.

### 2.1 Primary Service

| Property | Value |
|---|---|
| **Service UUID** | `E17B30C9-D86B-4181-8FD0-0927ACD46008` |

### 2.2 Characteristics

| Name | UUID | Properties | Description |
|---|---|---|---|
| **Command** (TX) | `9DF3E764-5883-4441-AAD1-248DDCF91045` | Write (with response recommended) | Phone → Glasses: send commands and data. |
| **Response** (RX) | `6D71D605-4D90-4EF7-9A8F-616BAC0A337D` | Notify | Glasses → Phone: subscribe to receive responses, events, and pushed data. |
| **File Data** | `69BA8142-9C03-4E27-99E8-4E6CB79B9449` | Write without response / Notify | Dedicated high-throughput characteristic for file chunk transfers. Used when streaming large binary payloads to avoid head-of-line blocking on the Command characteristic. |

### 2.3 GATT Operation Notes

```
1. Connect to device
2. Discover service E17B30C9...
3. Discover characteristics
4. Subscribe to notifications on Response (0x6D71D605...)  ← MUST do before handshake
5. (Optional) Subscribe to notifications on File Data (0x69BA8142...)
6. Send commands via Write on Command (0x9DF3E764...)
7. Read responses from notification callbacks on Response (0x6D71D605...)
```

> **⚠️ Important:** If you do not subscribe to the Response characteristic before sending the handshake, you will never receive the `handshake_response` and the connection will time out.

---

## 3. Device Discovery

### 3.1 Advertisement Filtering

XOS smart glasses advertise with a device name that matches one of the following case-insensitive substrings:

| Keyword | Example Names |
|---|---|
| `glass` | `XOS-Glass-001`, `SmartGlass V2` |
| `smartglasses` | `SmartGlasses Pro` |
| `coray` | `Coray-A1` |
| `exumu` | `Exumu-X` |

**Recommended scan filter:**

```
Scan for BLE devices → collect advertisement packets → filter by local name containing
any of ["glass", "smartglasses", "coray", "exumu"] (case-insensitive).
```

### 3.2 Service UUID in Advertisement

The service UUID `E17B30C9-D86B-4181-8FD0-0927ACD46008` may also appear in the scan response / advertisement data. On some platforms scanning for a specific service UUID is more reliable than name filtering.

```
// Android example
ScanFilter filter = new ScanFilter.Builder()
    .setServiceUuid(ParcelUuid.fromString("E17B30C9-D86B-4181-8FD0-0927ACD46008"))
    .build();
```

---

## 4. Connection Flow

The full lifecycle from discovery to ready state:

```
┌──────────┐                                    ┌──────────┐
│  Phone   │                                    │ Glasses  │
└────┬─────┘                                    └────┬─────┘
     │                                               │
     │  1. Scan & filter (name/service UUID)         │
     │──────────────────────────────────────────────>│
     │                                               │
     │  2. BLE connect (GATT)                        │
     │──────────────────────────────────────────────>│
     │                                               │
     │  3. Discover services & characteristics       │
     │──────────────────────────────────────────────>│
     │                                               │
     │  4. Subscribe to Response notify              │
     │  (6D71D605-... → CCCD write 0x0001)          │
     │──────────────────────────────────────────────>│
     │                                               │
     │  5. Subscribe to File Data notify (optional)  │
     │──────────────────────────────────────────────>│
     │                                               │
     │  6. Handshake                                  │
     │  {"type":"handshake","timestamp":1751554440000}│
     │──────────────────────────────────────────────>│
     │                                               │
     │  7. Handshake response (within 8s)            │
     │                {"type":"handshake_response"}   │
     │<──────────────────────────────────────────────│
     │                                               │
     │  8. Connected ACK (pushed by glasses)         │
     │           {"type":"connected_ack", ...}        │
     │<──────────────────────────────────────────────│
     │                                               │
     │  9. Start heartbeat (ping every 10s)          │
     │  {"type":"ping"}    ↔    {"type":"pong"}      │
     │<─────────────────────────────────────────────>│
     │                                               │
     │  ═══════ READY — send commands ═══════        │
     │                                               │
```

### 4.1 Handshake Details

**Phone → Glasses**

```json
{"type": "handshake", "timestamp": 1751554440000}
```

| Field | Type | Description |
|---|---|---|
| `type` | string | Always `"handshake"` |
| `timestamp` | integer | Current epoch in milliseconds (UTC) |

**Glasses → Phone (success):**

```json
{"type": "handshake_response"}
```

**Timeout & Retry:**

- Wait up to **8 seconds** for the response.
- If no response, retry up to **3 times**.
- After 3 failures, disconnect and start over.

### 4.2 Heartbeat

| Parameter | Value |
|---|---|
| Interval | **10 seconds** |
| Command | `{"type":"ping"}` → expects `{"type":"pong"}` |
| Max missed pongs | **3** (30 seconds of silence) |

**Phone initiates:**

```json
// Phone → Glasses (every 10s)
{"type": "ping"}

// Glasses → Phone
{"type": "pong"}
```

If the glasses miss 3 consecutive pings (or the phone misses 3 consecutive pongs), consider the connection **lost** and perform a full reconnect.

### 4.3 Connected ACK

After a successful handshake, the glasses automatically push a `connected_ack` message:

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

| Field | Type | Description |
|---|---|---|
| `device_id` | string | Unique device identifier |
| `device_model` | string | Hardware model |
| `firmware_version` | string | Semver firmware version |
| `app_version` | string | Semver companion app version |
| `file_count` | integer | Total files on device |
| `video_count` | integer | Video files on device |
| `photo_count` | integer | Photo files on device |
| `wifi_connected` | boolean | Whether WiFi is connected |
| `wifi_ssid` | string | SSID if connected, else empty |
| `wifi_ip` | string | IP address if connected |
| `is_hotspot` | boolean | Whether glasses are acting as WiFi hotspot |
| `battery_level` | integer | 0–100% |
| `is_charging` | boolean | Charging status |
| `bluetooth_tethering` | boolean | BT tethering active |

---

## 5. Message Protocol

### 5.1 Standard JSON Format

All messages are JSON objects sent as UTF-8 byte sequences. The top-level `type` field is **always required** and determines message semantics.

```json
{"type": "command_name", "field1": "value1", "field2": 42}
```

### 5.2 Short Protocol Encoding

When a serialized JSON message exceeds approximately **100 characters**, the glasses and phone may switch to a **short-field-name** encoding to reduce BLE payload.

#### Rules

1. Map each long field name to its short equivalent (see [Appendix §10](#10-appendix-short-protocol-mapping-tables)).
2. Map command `type` values to their short equivalents.
3. The receiver detects short protocol by inspecting the `t` field: if present, the message uses short encoding.

#### Example

**Standard:**
```json
{"type":"capture_photo","timestamp":1751554440000}
```
(49 chars)

**Short:**
```json
{"t":"photo","ts":1751554440000}
```
(29 chars)

#### Combined Short Protocol

When both the command type and fields are shortened:

**Standard:**
```json
{"type":"ble_transfer","file_path":"/sdcard/video.mp4","file_size":52428800,"file_name":"video.mp4"}
```

**Short:**
```json
{"t":"btfer","fp":"/sdcard/video.mp4","fs":52428800,"fn":"video.mp4"}
```

### 5.3 Chunked Transmission

When a single message byte length exceeds `(MTU − 3)`, it must be split into chunks:

#### Algorithm

```
1. Serialize message to UTF-8 bytes
2. chunk_size = negotiated_MTU - 3
3. Split bytes into N chunks of at most chunk_size each
4. Write each chunk sequentially to the Command characteristic
5. Receiver reassembles by concatenating chunks in order
```

**Example (MTU = 247, chunk_size = 244):**

```
Message (500 bytes) → Chunk 1 (244 bytes) → Chunk 2 (244 bytes) → Chunk 3 (12 bytes)
```

> **Note:** The BLE stack delivers writes in order on both Android and iOS. No explicit chunk index header is needed at the GATT level — the receiver simply buffers until a complete JSON object is parsable.

#### Chunk Assembly on Receiver

```python
# Pseudo-code for chunk reassembly
buffer = b""

def on_characteristic_write(data: bytes):
    global buffer
    buffer += data
    try:
        msg = json.loads(buffer.decode("utf-8"))
        buffer = b""  # Reset on successful parse
        handle_message(msg)
    except json.JSONDecodeError:
        pass  # Wait for more chunks
```

---

## 6. Complete Command Reference

### 6.1 Connection Management

---

#### 6.1.1 Handshake

Initialize the application-level session.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `handshake` |
| **Short type** | `hs` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"handshake"` |
| `timestamp` | integer | ✅ | Epoch milliseconds |

**Response**

| Field | Type | Description |
|---|---|---|
| `type` | string | `"handshake_response"` |

**Example**

```json
// Request
{"type": "handshake", "timestamp": 1751554440000}

// Response
{"type": "handshake_response"}
```

---

#### 6.1.2 Ping / Pong

Keep-alive heartbeat.

| | |
|---|---|
| **Direction** | Phone → Glasses (ping), Glasses → Phone (pong) |
| **Standard type** | `ping` / `pong` |
| **Short type** | `p` / `o` |

**Request (Ping)**

```json
{"type": "ping"}
```

**Response (Pong)**

```json
{"type": "pong"}
```

**Short forms:**

```json
{"t": "p"}
{"t": "o"}
```

**Interval:** 10 seconds. Max missed: 3 → disconnect.

---

#### 6.1.3 Connected ACK (Server Push)

Pushed automatically after successful handshake. See [§4.3](#43-connected-ack) for full field reference.

| | |
|---|---|
| **Direction** | Glasses → Phone (push only) |
| **Standard type** | `connected_ack` |
| **Short type** | `conn` |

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

#### 6.1.4 Notification Settings

Configure which categories of push notifications the glasses should forward.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `notification_settings` |
| **Short type** | `ntfset` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"notification_settings"` |
| `enabled` | boolean | ✅ | Master toggle |
| `categories` | string[] | No | List of enabled categories: `"social"`, `"message"`, `"call"`, `"system"`, `"other"` |
| `vibration` | boolean | No | Enable haptic on notification |
| `privacy_mode` | boolean | No | Hide notification content on display |

**Response**

| Field | Type | Description |
|---|---|---|
| `type` | string | `"notification_settings"` |
| `success` | boolean | Whether settings were applied |

**Example**

```json
// Request
{
  "type": "notification_settings",
  "enabled": true,
  "categories": ["message", "call"],
  "vibration": true,
  "privacy_mode": false
}

// Response
{"type": "notification_settings", "success": true}
```

---

### 6.2 Device Info

---

#### 6.2.1 Get Settings

Retrieve all device configuration.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `get_settings` |
| **Short type** | `gset` |

**Request**

```json
{"type": "get_settings"}
```

**Response**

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

| Field | Type | Description |
|---|---|---|
| `brightness` | integer | 0–100 |
| `sleep_timeout` | integer | Auto-sleep in seconds |
| `volume` | integer | 0–100 |
| `display_distance` | integer | Virtual display distance in cm |
| `rgb_ratio` | object | `{red, green, blue}` 0–255 each |
| `language` | string | Locale code |
| `auto_brightness` | boolean | Adaptive brightness |
| `notification_enabled` | boolean | Notification forwarding |

---

#### 6.2.2 Get Status

Retrieve live device status.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `get_status` |
| **Short type** | `gstat` |

**Request**

```json
{"type": "get_status"}
```

**Response**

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

#### 6.2.3 Get WiFi Info / Status

Query the glasses' current WiFi connection details.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `get_wifi_info` or `get_wifi_status` |
| **Short type** | `gwifi` |

**Request**

```json
{"type": "get_wifi_info"}
```

**Response**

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

#### 6.2.4 Get / Scan Bluetooth Devices

List paired or discoverable Bluetooth devices near the glasses.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `get_bluetooth_devices` or `scan_bluetooth_devices` |
| **Short type** | `gbt` / `scanbt` |

> `scan_bluetooth_devices` performs a fresh scan; `get_bluetooth_devices` returns cached results.

**Request**

```json
{"type": "scan_bluetooth_devices"}
```

**Response**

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

#### 6.2.5 Get Bluetooth Tethering Status

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `get_bluetooth_tethering_status` |
| **Short type** | `gbtt` |

**Request**

```json
{"type": "get_bluetooth_tethering_status"}
```

**Response**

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

### 6.3 Display Control

---

#### 6.3.1 Set Brightness

Adjust display brightness.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `set_brightness` |
| **Short type** | `bri` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"set_brightness"` |
| `brightness` | integer | ✅ | 0 (min) – 100 (max) |

**Response**

```json
{"type": "set_brightness", "success": true}
```

**Example**

```json
// Request
{"type": "set_brightness", "brightness": 75}

// Short
{"t": "bri", "bri": 75}

// Response
{"type": "set_brightness", "success": true}
```

---

#### 6.3.2 Set Sleep Timeout

Configure auto-sleep timer for the display.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `set_sleep_timeout` |
| **Short type** | `slpt` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"set_sleep_timeout"` |
| `timeout` | integer | ✅ | Seconds before display sleeps (0 = never) |

**Response**

```json
{"type": "set_sleep_timeout", "success": true}
```

**Example**

```json
// Request
{"type": "set_sleep_timeout", "timeout": 60}

// Response
{"type": "set_sleep_timeout", "success": true}
```

---

#### 6.3.3 Set Volume

Adjust audio output volume.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `set_volume` |
| **Short type** | `vol` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"set_volume"` |
| `volume` | integer | ✅ | 0 (mute) – 100 (max) |

**Response**

```json
{"type": "set_volume", "success": true}
```

**Example**

```json
// Request
{"type": "set_volume", "volume": 60}

// Short
{"t": "vol", "vol": 60}

// Response
{"type": "set_volume", "success": true}
```

---

#### 6.3.4 Set Display Distance

Set virtual display projection distance (affects perceived size / focus).

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `set_display_distance` |
| **Short type** | `dispdist` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"set_display_distance"` |
| `distance` | integer | ✅ | Virtual distance in cm (typical: 100–500) |

**Response**

```json
{"type": "set_display_distance", "success": true}
```

**Example**

```json
// Request
{"type": "set_display_distance", "distance": 300}

// Response
{"type": "set_display_distance", "success": true}
```

---

#### 6.3.5 Set RGB Ratio

Adjust color balance of the display.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `set_rgb_ratio` |
| **Short type** | `rgb` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"set_rgb_ratio"` |
| `red` | integer | ✅ | 0–255 |
| `green` | integer | ✅ | 0–255 |
| `blue` | integer | ✅ | 0–255 |

**Response**

```json
{"type": "set_rgb_ratio", "success": true}
```

**Example**

```json
// Request
{"type": "set_rgb_ratio", "red": 255, "green": 240, "blue": 200}

// Short
{"t": "rgb", "r": 255, "g": 240, "b": 200}

// Response
{"type": "set_rgb_ratio", "success": true}
```

---

#### 6.3.6 Set Transform

Apply screen transform (rotation, mirror, offset) for waveguide alignment.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `set_transform` |
| **Short type** | `xform` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"set_transform"` |
| `rotation` | integer | No | Degrees (0, 90, 180, 270) |
| `mirror_x` | boolean | No | Horizontal mirror |
| `mirror_y` | boolean | No | Vertical mirror |
| `offset_x` | integer | No | Horizontal pixel offset |
| `offset_y` | integer | No | Vertical pixel offset |
| `scale` | number | No | Scale factor (0.5 – 2.0) |

**Response**

```json
{"type": "set_transform", "success": true}
```

**Example**

```json
// Request
{
  "type": "set_transform",
  "rotation": 0,
  "mirror_x": false,
  "mirror_y": false,
  "offset_x": 0,
  "offset_y": 10,
  "scale": 1.0
}

// Response
{"type": "set_transform", "success": true}
```

---

#### 6.3.7 Desktop Viewport

Control the desktop-mode virtual display viewport (which portion of the virtual screen is visible).

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `desktop_viewport` |
| **Short type** | `dview` |

**Request — Set viewport**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"desktop_viewport"` |
| `x` | integer | ✅ | Left edge (pixels) |
| `y` | integer | ✅ | Top edge (pixels) |
| `w` | integer | ✅ | Width (pixels) |
| `h` | integer | ✅ | Height (pixels) |

**Request — Reset to default**

```json
{"type": "desktop_viewport", "reset": true}
```

**Response**

```json
{"type": "desktop_viewport", "success": true}
```

**Example**

```json
// Request
{"type": "desktop_viewport", "x": 0, "y": 0, "w": 640, "h": 400}

// Short
{"t": "dview", "x": 0, "y": 0, "w": 640, "h": 400}

// Response
{"type": "desktop_viewport", "success": true}
```

---

#### 6.3.8 QuickCenter Viewport

Position the QuickCenter overlay on the display.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `quickcenter_viewport` |
| **Short type** | `qcview` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"quickcenter_viewport"` |
| `x` | integer | ✅ | Left edge (pixels) |
| `y` | integer | ✅ | Top edge (pixels) |
| `w` | integer | ✅ | Width (pixels) |
| `h` | integer | ✅ | Height (pixels) |

**Response**

```json
{"type": "quickcenter_viewport", "success": true}
```

**Example**

```json
// Request
{"type": "quickcenter_viewport", "x": 100, "y": 50, "w": 200, "h": 100}

// Response
{"type": "quickcenter_viewport", "success": true}
```

---

### 6.4 Camera & Recording

---

#### 6.4.1 Launch Camera

Open the camera preview on the glasses display.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `launch_camera` |
| **Short type** | `cam_on` |

**Request**

```json
{"type": "launch_camera"}
```

**Response**

```json
{"type": "launch_camera", "success": true}
```

**Example**

```json
// Request
{"type": "launch_camera"}

// Short
{"t": "cam_on"}

// Response
{"type": "launch_camera", "success": true}
```

---

#### 6.4.2 Release Camera Control

Close camera preview and release camera hardware.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `release_camera_control` |
| **Short type** | `cam_off` |

**Request**

```json
{"type": "release_camera_control"}
```

**Response**

```json
{"type": "release_camera_control", "success": true}
```

---

#### 6.4.3 Capture Photo

Take a still photo.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `capture_photo` |
| **Short type** | `photo` |

**Request**

```json
{"type": "capture_photo"}
```

**Response**

```json
{
  "type": "photo_captured",
  "success": true,
  "file_path": "/storage/photos/IMG_20260703_145500.jpg",
  "file_size": 2457600,
  "timestamp": 1751554500000
}
```

**Example**

```json
// Request
{"type": "capture_photo"}

// Short
{"t": "photo"}

// Response
{
  "type": "photo_captured",
  "success": true,
  "file_path": "/storage/photos/IMG_20260703_145500.jpg",
  "file_size": 2457600,
  "timestamp": 1751554500000
}
```

> **Note:** The response type is `photo_captured` (not `capture_photo`). This is an asynchronous event — the command triggers the capture, and the result is pushed when the photo is saved.

---

#### 6.4.4 Start Recording

Begin video recording.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `start_recording` |
| **Short type** | `rec_s` |

**Request**

```json
{"type": "start_recording"}
```

**Response**

```json
{
  "type": "recording_started",
  "success": true,
  "file_path": "/storage/videos/VID_20260703_145500.mp4",
  "timestamp": 1751554510000
}
```

---

#### 6.4.5 Stop Recording

Stop the active video recording.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `stop_recording` |
| **Short type** | `rec_e` |

**Request**

```json
{"type": "stop_recording"}
```

**Response**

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

#### 6.4.6 Get Recording Duration

Query the current recording elapsed time (while recording is active).

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `get_recording_duration` |
| **Short type** | `recdur` |

**Request**

```json
{"type": "get_recording_duration"}
```

**Response**

```json
{
  "type": "get_recording_duration",
  "success": true,
  "duration": 23.7
}
```

| Field | Type | Description |
|---|---|---|
| `duration` | number | Elapsed recording time in seconds |

---

#### 6.4.7 Recording State (Server Push)

Pushed periodically during recording and on state changes.

| | |
|---|---|
| **Direction** | Glasses → Phone (push only) |
| **Standard type** | `recording_state` |
| **Short type** | `recst` |

```json
{
  "type": "recording_state",
  "is_recording": true,
  "duration": 30.5
}
```

| Field | Type | Description |
|---|---|---|
| `is_recording` | boolean | Whether recording is active |
| `duration` | number | Current elapsed seconds (0 when not recording) |

---

### 6.5 File Management

---

#### 6.5.1 List Files / Request File List

Get a directory listing of files on the device.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `list_files` or `request_file_list` |
| **Short type** | `ls` / `flist` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"list_files"` or `"request_file_list"` |
| `path` | string | No | Directory path (default: root storage) |
| `filter` | string | No | `"photo"`, `"video"`, or `"all"` (default: `"all"`) |
| `offset` | integer | No | Pagination offset (default: 0) |
| `limit` | integer | No | Max items (default: 50) |

**Response — `file_list_response`**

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

#### 6.5.2 Request File Count

Get a summary of file counts without listing all files.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `request_file_count` |
| **Short type** | `fcnt` |

**Request**

```json
{"type": "request_file_count"}
```

**Response**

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

#### 6.5.3 Request File (Single File)

Request a single file by ID. Small files may be returned inline; large files trigger a transfer flow.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `request_file` |
| **Short type** | `rfile` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"request_file"` |
| `file_id` | string | ✅ | File ID from `file_list_response` |

**Response (small file — inline base64)**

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

**Response (large file — initiates transfer flow)**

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

When `requires_transfer` is `true`, proceed to the [BLE File Transfer Flow](#654-ble-file-transfer-flow) or [WiFi File Transfer Flow](#655-wifi-file-transfer-flow).

---

#### 6.5.4 BLE File Transfer Flow

Used for files that fit within a reasonable time over BLE (typically < 5 MB).

##### Step 1: Initiate Transfer

**Phone → Glasses**

```json
{
  "type": "ble_transfer",
  "file_path": "/storage/photos/IMG_20260703_145500.jpg",
  "file_size": 2457600,
  "file_name": "IMG_20260703_145500.jpg"
}
```

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"ble_transfer"` |
| `file_path` | string | ✅ | Full path on device |
| `file_size` | integer | ✅ | Bytes |
| `file_name` | string | ✅ | Display name |

**Short form:**

```json
{"t": "btfer", "fp": "/storage/photos/IMG_20260703_145500.jpg", "fs": 2457600, "fn": "IMG_20260703_145500.jpg"}
```

##### Step 2: Transfer Accepted

**Glasses → Phone (accept)**

```json
{"type": "ble_transfer_ack", "accepted": true}
```

**Glasses → Phone (reject)**

```json
{"type": "ble_transfer_ack", "accepted": false, "reason": "File not found"}
```

##### Step 3: File Transfer Info

Glasses sends metadata before streaming chunks.

**Glasses → Phone**

```json
{
  "type": "file_transfer_info",
  "file_id": "f_001",
  "total_chunks": 48,
  "file_name": "IMG_20260703_145500.jpg",
  "file_size": 2457600
}
```

| Field | Type | Description |
|---|---|---|
| `file_id` | string | File identifier |
| `total_chunks` | integer | Number of chunks to expect |
| `file_name` | string | File name |
| `file_size` | integer | Total bytes |

##### Step 4: Acknowledge Transfer Info

**Phone → Glasses**

```json
{"type": "ble_transfer_ack", "accepted": true}
```

##### Step 5: Receive File Chunks

**Glasses → Phone** (repeated for each chunk)

```json
{
  "type": "file_chunk",
  "chunk_index": 12,
  "total_chunks": 48,
  "data": "SGVsbG8gV29ybGQhIFRoaXMgaXMgYSBiYXNlNjQgZW5jb2RlZCBjaHVuayBvZiBmaWxlIGRhdGEuLi4="
}
```

| Field | Type | Description |
|---|---|---|
| `file_id` | string | File identifier (may be omitted after first chunk if same file) |
| `chunk_index` | integer | 0-based chunk index |
| `total_chunks` | integer | Total chunks for this file |
| `data` | string | Base64-encoded chunk payload |

##### Step 6: Acknowledge Each Chunk

**Phone → Glasses** (after each chunk)

```json
{"type": "ble_chunk_ack", "chunk_index": 12}
```

##### Step 7: Transfer Complete

**Glasses → Phone**

```json
{
  "type": "file_transfer_complete",
  "file_id": "f_001",
  "success": true,
  "checksum": "sha256:abc123..."
}
```

##### Step 8: Confirm Receipt

**Phone → Glasses**

```json
{"type": "transfer_complete", "received_files": ["f_001"]}
```

---

#### 6.5.5 WiFi File Transfer Flow (Large Files)

For large files (> 5 MB), use WiFi Direct for speed.

##### Step 1: Request WiFi Direct Info

**Phone → Glasses**

```json
{"type": "get_wfd_info"}
```

**Short:**

```json
{"t": "gwfd"}
```

##### Step 2: WiFi Direct Info Response

**Glasses → Phone**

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

| Field | Type | Description |
|---|---|---|
| `ssid` | string | WiFi Direct SSID |
| `ip` | string | Glasses' IP on the P2P network |
| `port` | integer | HTTP server port |
| `password` | string | WiFi Direct passphrase (WPA2) |

##### Step 3: Connect & Download

```bash
# Client connects to glasses' WiFi Direct network, then:
curl -O "http://192.168.49.1:8080/files/f_001"
```

##### Step 4: Transfer Complete (via BLE back-channel)

**Phone → Glasses**

```json
{"type": "transfer_complete", "received_files": ["f_001"]}
```

---

#### 6.5.6 Request Transfer

Batch transfer multiple files.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `request_transfer` |
| **Short type** | `rtfer` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"request_transfer"` |
| `file_ids` | string[] | ✅ | List of file IDs to transfer |
| `method` | string | No | `"ble"` or `"wifi"` (auto-detect if omitted) |

**Response**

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

#### 6.5.7 File Transfer Cancelled

Either side may cancel an in-progress transfer.

| | |
|---|---|
| **Direction** | Bidirectional |
| **Standard type** | `file_transfer_cancelled` |
| **Short type** | `ftcxl` |

```json
{
  "type": "file_transfer_cancelled",
  "file_id": "f_001",
  "reason": "User cancelled"
}
```

---

#### 6.5.8 Transfer Complete

Acknowledgement that one or more file transfers finished successfully.

| | |
|---|---|
| **Direction** | Bidirectional |
| **Standard type** | `transfer_complete` |
| **Short type** | `tferok` |

```json
{
  "type": "transfer_complete",
  "received_files": ["f_001", "f_002"]
}
```

---

### 6.6 WiFi Management

---

#### 6.6.1 Scan WiFi

Scan for available WiFi networks around the glasses.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `scan_wifi` |
| **Short type** | `swifi` |

**Request**

```json
{"type": "scan_wifi"}
```

**Response**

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

| Field | Type | Description |
|---|---|---|
| `networks[].ssid` | string | Network name |
| `networks[].signal` | integer | RSSI in dBm |
| `networks[].encrypted` | boolean | Has security |
| `networks[].frequency_mhz` | integer | Band |

---

#### 6.6.2 Connect WiFi

Connect the glasses to a WiFi network.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `connect_wifi` |
| **Short type** | `cwifi` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"connect_wifi"` |
| `ssid` | string | ✅ | Network SSID |
| `password` | string | ✅ | Network password |

**Response**

```json
{
  "type": "connect_wifi",
  "success": true,
  "ssid": "MyHomeWiFi",
  "ip": "192.168.1.105"
}
```

**Error response:**

```json
{
  "type": "connect_wifi",
  "success": false,
  "error": "AUTH_FAILED",
  "message": "Incorrect password"
}
```

**Example**

```json
// Request
{"type": "connect_wifi", "ssid": "MyHomeWiFi", "password": "mypassword123"}

// Short
{"t": "cwifi", "ss": "MyHomeWiFi", "pw": "mypassword123"}

// Response
{"type": "connect_wifi", "success": true, "ssid": "MyHomeWiFi", "ip": "192.168.1.105"}
```

---

#### 6.6.3 Disconnect WiFi

Disconnect from the current WiFi network.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `disconnect_wifi` |
| **Short type** | `dwifi` |

**Request**

```json
{"type": "disconnect_wifi"}
```

**Response**

```json
{"type": "disconnect_wifi", "success": true}
```

---

#### 6.6.4 Enable / Disable WiFi

Toggle the WiFi radio on the glasses.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `enable_wifi` / `disable_wifi` |
| **Short type** | `won` / `woff` |

**Request**

```json
{"type": "enable_wifi"}
```

**Response**

```json
{"type": "enable_wifi", "success": true}
```

```json
// Disable
{"type": "disable_wifi"}

// Response
{"type": "disable_wifi", "success": true}
```

---

#### 6.6.5 Get Saved WiFi Networks

List networks stored on the device.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `get_saved_wifi_networks` |
| **Short type** | `gsavedw` |

**Request**

```json
{"type": "get_saved_wifi_networks"}
```

**Response**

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

#### 6.6.6 Connect Saved WiFi

Connect to a previously saved network (no password needed).

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `connect_saved_wifi` |
| **Short type** | `csavedw` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"connect_saved_wifi"` |
| `ssid` | string | ✅ | Saved network SSID |

**Response**

```json
{"type": "connect_saved_wifi", "success": true, "ssid": "MyHomeWiFi", "ip": "192.168.1.105"}
```

**Example**

```json
// Request
{"type": "connect_saved_wifi", "ssid": "MyHomeWiFi"}

// Response
{"type": "connect_saved_wifi", "success": true, "ssid": "MyHomeWiFi", "ip": "192.168.1.105"}
```

---

#### 6.6.7 Forget WiFi Network

Remove a saved network from the device.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `forget_wifi_network` |
| **Short type** | `fgwifi` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"forget_wifi_network"` |
| `ssid` | string | ✅ | Network SSID to forget |

**Response**

```json
{"type": "forget_wifi_network", "success": true, "ssid": "MyHomeWiFi"}
```

---

#### 6.6.8 Get WiFi Direct Info

Request WiFi Direct / hotspot connection details (for file transfer).

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `get_wfd_info` |
| **Short type** | `gwfd` |

**Request**

```json
{"type": "get_wfd_info"}
```

**Response**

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

#### 6.6.9 SoftAP Info (Server Push)

Pushed when the glasses create a software access point.

| | |
|---|---|
| **Direction** | Glasses → Phone (push only) |
| **Standard type** | `softap_info` |

```json
{
  "type": "softap_info",
  "ssid": "XOS-Glass-7A3F",
  "ip": "192.168.43.1",
  "port": 8080,
  "expires_in": 300
}
```

| Field | Type | Description |
|---|---|---|
| `ssid` | string | SoftAP SSID |
| `ip` | string | Gateway IP |
| `port` | integer | HTTP server port |
| `expires_in` | integer | Seconds until AP shuts down |

---

#### 6.6.10 SoftAP Closed (Server Push)

Pushed when the SoftAP is shut down.

| | |
|---|---|
| **Direction** | Glasses → Phone (push only) |
| **Standard type** | `softap_closed` |

```json
{"type": "softap_closed"}
```

---

### 6.7 Teleprompter

The teleprompter subsystem displays scrolling text on the glasses for presentations, speeches, or scripts.

---

#### 6.7.1 Teleprompter Enter / Control

Open the teleprompter view with a script.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `teleprompter` or `teleprompter_enter` or `teleprompter_control` |
| **Short type** | `tp` / `tp_ent` / `tp_ctrl` |

**Request — Enter with inline text**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"teleprompter"` or `"teleprompter_enter"` |
| `text` | string | ✅ | Script text (inline, for short scripts) |
| `title` | string | No | Script title |

**Request — Playback control**

```json
{
  "type": "teleprompter_control",
  "action": "play"
}
```

| Field | Type | Description |
|---|---|---|
| `action` | string | `"play"`, `"pause"`, `"stop"`, `"next"`, `"prev"`, `"jump"` |
| `position` | number | Line number or percentage (for `"jump"`) |

**Response**

```json
{"type": "teleprompter", "success": true}
```

**Examples**

```json
// Enter with script
{
  "type": "teleprompter_enter",
  "text": "Good morning everyone.\nToday I'd like to talk about...",
  "title": "Q3 Keynote"
}

// Control
{"type": "teleprompter_control", "action": "play"}

// Short
{"t": "tp_ctrl", "action": "play"}

// Response
{"type": "teleprompter", "success": true}
```

---

#### 6.7.2 Teleprompter Config

Adjust teleprompter display settings.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `teleprompter_config` |
| **Short type** | `tp_cfg` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"teleprompter_config"` |
| `fontSize` | integer | No | Font size in px (default: 24) |
| `speed` | integer | No | Scroll speed (1–10, default: 5) |
| `textColor` | string | No | Hex color (default: `"#FFFFFF"`) |
| `backgroundColor` | string | No | Hex color (default: `"#000000"`) |
| `mirrorMode` | boolean | No | Mirror text for reflector rigs |
| `lineSpacing` | number | No | Line height multiplier |
| `alignment` | string | No | `"left"`, `"center"`, `"right"` |
| `marginTop` | integer | No | Top margin in px |
| `marginBottom` | integer | No | Bottom margin in px |

**Response**

```json
{"type": "teleprompter_config", "success": true}
```

**Example**

```json
// Request
{
  "type": "teleprompter_config",
  "fontSize": 28,
  "speed": 6,
  "textColor": "#FFFFFF",
  "backgroundColor": "#000000",
  "mirrorMode": false
}

// Short
{"t": "tp_cfg", "fs": 28, "sp": 6}

// Response
{"type": "teleprompter_config", "success": true}
```

---

#### 6.7.3 Teleprompter Sync (Phone → Glasses)

Request the current teleprompter state for synchronization.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `teleprompter_sync_request` |
| **Short type** | `tp_sr` |

**Request**

```json
{"type": "teleprompter_sync_request"}
```

**Response**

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

#### 6.7.4 Teleprompter File Transfer (Large Scripts)

For scripts exceeding ~2 KB, use the file transfer sub-protocol.

##### Step 1: Initiate script transfer

**Phone → Glasses**

```json
{
  "type": "teleprompter_file",
  "file_name": "keynote_q3.txt",
  "file_size": 8192,
  "total_chunks": 4,
  "title": "Q3 Keynote"
}
```

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"teleprompter_file"` |
| `file_name` | string | ✅ | Script filename |
| `file_size` | integer | ✅ | Total bytes |
| `total_chunks` | integer | ✅ | Number of chunks |
| `title` | string | No | Display title |

**Response**

```json
{"type": "teleprompter_received", "file_name": "keynote_q3.txt", "success": true}
```

##### Step 2: Send chunks

**Phone → Glasses**

```json
{
  "type": "teleprompter_file_chunk",
  "file_name": "keynote_q3.txt",
  "chunk_index": 2,
  "total_chunks": 4,
  "data": "R29vZCBtb3JuaW5nIGV2ZXJ5b25lLi4u"
}
```

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"teleprompter_file_chunk"` |
| `file_name` | string | ✅ | Must match init |
| `chunk_index` | integer | ✅ | 0-based |
| `total_chunks` | integer | ✅ | From init |
| `data` | string | ✅ | Base64-encoded chunk |

##### Step 3: Signal completion

**Phone → Glasses**

```json
{
  "type": "teleprompter_file_complete",
  "file_name": "keynote_q3.txt",
  "total_chunks": 4,
  "checksum": "sha256:def456..."
}
```

**Response**

```json
{"type": "teleprompter_file_complete", "success": true, "file_name": "keynote_q3.txt"}
```

---

#### 6.7.5 Teleprompter Server Push Events

The glasses push these events during prompter operation:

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

### 6.8 Notifications & Navigation & GPS

---

#### 6.8.1 Notification

Push a notification to be displayed on the glasses.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `notification` |
| **Short type** | `ntf` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"notification"` |
| `title` | string | ✅ | Notification title |
| `content` | string | ✅ | Body text |
| `appName` | string | No | Source app name (e.g., "WeChat") |
| `packageName` | string | No | Android package / iOS bundle ID |
| `icon` | string | No | Base64 icon (small PNG) |
| `priority` | string | No | `"high"`, `"normal"`, `"low"` |
| `category` | string | No | `"message"`, `"call"`, `"social"`, `"system"`, `"other"` |
| `vibration` | boolean | No | Override vibration setting for this notification |

**Response**

```json
{"type": "notification", "success": true}
```

**Example**

```json
// Request
{
  "type": "notification",
  "title": "Alice",
  "content": "Hey, are you free for lunch?",
  "appName": "WeChat",
  "packageName": "com.tencent.mm",
  "priority": "high",
  "category": "message"
}

// Short
{"t": "ntf", "ti": "Alice", "c": "Hey, are you free for lunch?", "app": "WeChat"}

// Response
{"type": "notification", "success": true}
```

---

#### 6.8.2 Navigation Start

Start turn-by-turn navigation on the glasses.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `navigation_start` |
| **Short type** | `nav_s` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"navigation_start"` |
| `destination` | string | ✅ | Destination name or address |
| `dest_lat` | number | No | Destination latitude |
| `dest_lng` | number | No | Destination longitude |
| `mode` | string | No | `"walk"`, `"drive"`, `"bike"` (default: `"walk"`) |

**Response**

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

**Example**

```json
// Request
{
  "type": "navigation_start",
  "destination": "Central Park",
  "dest_lat": 40.7829,
  "dest_lng": -73.9654,
  "mode": "walk"
}

// Short
{"t": "nav_s", "dest": "Central Park", "dla": 40.7829, "dln": -73.9654, "mode": "walk"}

// Response
{"type": "navigation_start", "success": true, "route": {...}}
```

---

#### 6.8.3 Navigation End

Stop active navigation.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `navigation_end` |
| **Short type** | `nav_e` |

**Request**

```json
{"type": "navigation_end"}
```

**Response**

```json
{"type": "navigation_end", "success": true}
```

---

#### 6.8.4 Navigation Display Mode

Change how navigation instructions appear on the glasses.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `navigation_display_mode` |
| **Short type** | `navdm` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"navigation_display_mode"` |
| `mode` | string | ✅ | `"walk"`, `"drive"`, `"bike"` |

**Response**

```json
{"type": "navigation_display_mode", "success": true}
```

**Example**

```json
// Request
{"type": "navigation_display_mode", "mode": "drive"}

// Short
{"t": "navdm", "mode": "drive"}

// Response
{"type": "navigation_display_mode", "success": true}
```

---

#### 6.8.5 GPS Data

Push GPS location data to the glasses (for navigation, geotagging photos, etc.).

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `gps_data` |
| **Short type** | `gps` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"gps_data"` |
| `lat` | number | ✅ | Latitude (WGS84) |
| `lng` | number | ✅ | Longitude (WGS84) |
| `accuracy` | number | No | Horizontal accuracy in meters |
| `speed` | number | No | Speed in m/s |
| `bearing` | number | No | Bearing in degrees (0–360) |
| `altitude` | number | No | Altitude in meters (WGS84) |
| `timestamp` | integer | No | GPS fix epoch ms |

**Response**

```json
{"type": "gps_data", "success": true}
```

**Example**

```json
// Request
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

// Short
{"t": "gps", "la": 30.5723, "ln": 120.2154, "ac": 10.0, "sp": 1.5, "br": 90.0}

// Response
{"type": "gps_data", "success": true}
```

---

### 6.9 Translation

The glasses support real-time speech translation, displaying source and target text simultaneously.

---

#### 6.9.1 Start Translation

Activate real-time translation.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `start_translation` |
| **Short type** | `tran_s` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"start_translation"` |
| `source_lang` | string | ✅ | Source language code (`"auto"` for auto-detect) |
| `target_lang` | string | ✅ | Target language code (e.g., `"en"`, `"zh"`, `"ja"`) |

**Supported language codes:** `"auto"`, `"zh"`, `"en"`, `"ja"`, `"ko"`, `"fr"`, `"de"`, `"es"`, `"pt"`, `"ru"`, `"ar"`, `"th"`, `"vi"`, `"it"`

**Response**

```json
{
  "type": "start_translation",
  "success": true,
  "source_lang": "auto",
  "target_lang": "en"
}
```

**Example**

```json
// Request
{"type": "start_translation", "source_lang": "auto", "target_lang": "en"}

// Short
{"t": "tran_s", "sl": "auto", "tl": "en"}

// Response
{"type": "start_translation", "success": true, "source_lang": "auto", "target_lang": "en"}
```

---

#### 6.9.2 Stop Translation

Deactivate translation.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `stop_translation` |
| **Short type** | `tran_e` |

**Request**

```json
{"type": "stop_translation"}
```

**Response**

```json
{"type": "stop_translation", "success": true}
```

---

#### 6.9.3 Update Translation Style

Customize the translation overlay appearance.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `update_translation_style` |
| **Short type** | `tran_sty` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"update_translation_style"` |
| `source_color` | string | No | Hex color for source text (default: `"#AAAAAA"`) |
| `target_color` | string | No | Hex color for target text (default: `"#00FF00"`) |
| `source_font_size` | integer | No | Font size for source text (default: 14) |
| `target_font_size` | integer | No | Font size for target text (default: 18) |
| `position` | string | No | `"top"`, `"bottom"`, `"center"` (default: `"bottom"`) |
| `max_lines` | integer | No | Max display lines per language (default: 3) |

**Response**

```json
{"type": "update_translation_style", "success": true}
```

**Example**

```json
// Request
{
  "type": "update_translation_style",
  "source_color": "#888888",
  "target_color": "#00FF00",
  "source_font_size": 12,
  "target_font_size": 20
}

// Response
{"type": "update_translation_style", "success": true}
```

---

#### 6.9.4 Get Translation Status

Query whether translation is active.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `get_translation_status` |
| **Short type** | `gtran` |

**Request**

```json
{"type": "get_translation_status"}
```

**Response**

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

#### 6.9.5 Translation Result (Server Push)

Pushed when a translation is ready. Contains both the recognized source text and the translated target text.

| | |
|---|---|
| **Direction** | Glasses → Phone (push only) |
| **Standard type** | `translation_result` |
| **Short type** | `tran_r` |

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

| Field | Type | Description |
|---|---|---|
| `source_text` | string | Original recognized speech |
| `target_text` | string | Translated text |
| `source_lang` | string | Detected/configured source language |
| `target_lang` | string | Target language |
| `confidence` | number | Speech recognition confidence (0–1) |
| `timestamp` | integer | Epoch ms |

---

### 6.10 Casting

---

#### 6.10.1 Start Media Casting

Cast a media file to an external display via DLNA or similar protocol.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `start_media_casting` |
| **Short type** | `cast_m` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"start_media_casting"` |
| `media_path` | string | ✅ | File path or URL to media |
| `protocol` | string | No | `"dlna"` (default), `"miracast"`, `"airplay"` |
| `fullscreen` | boolean | No | Fullscreen mode (default: `false`) |
| `sound_enabled` | boolean | No | Audio output (default: `true`) |
| `target_device` | string | No | Target device name/ID (auto-discover if omitted) |

**Response**

```json
{
  "type": "start_media_casting",
  "success": true,
  "target_device": "Living Room TV",
  "protocol": "dlna"
}
```

**Example**

```json
// Request
{
  "type": "start_media_casting",
  "media_path": "/storage/videos/VID_20260703_140000.mp4",
  "protocol": "dlna",
  "fullscreen": true,
  "sound_enabled": true
}

// Response
{"type": "start_media_casting", "success": true, "target_device": "Living Room TV", "protocol": "dlna"}
```

---

#### 6.10.2 Start Screen Mirroring

Mirror the glasses display to an external screen.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `start_screen_mirroring` |
| **Short type** | `cast_s` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"start_screen_mirroring"` |
| `protocol` | string | No | `"miracast"`, `"dlna"`, `"airplay"` (default: `"miracast"`) |
| `target_device` | string | No | Target device (auto-discover if omitted) |

**Response**

```json
{"type": "start_screen_mirroring", "success": true, "target_device": "Meeting Room Display"}
```

---

#### 6.10.3 Stop Casting

Stop any active casting or mirroring session.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `stop_casting` |
| **Short type** | `cast_e` |

**Request**

```json
{"type": "stop_casting"}
```

**Response**

```json
{"type": "stop_casting", "success": true}
```

---

### 6.11 AI Configuration

---

#### 6.11.1 Get AI Config

Retrieve current AI/assistant configuration.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `get_ai_config` |
| **Short type** | `gaicfg` |

**Request**

```json
{"type": "get_ai_config"}
```

**Response**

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

#### 6.11.2 Sync AI Config

Push a full AI configuration object to the glasses.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `sync_ai_config` |
| **Short type** | `saicfg` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"sync_ai_config"` |
| `config` | object | ✅ | Full AI configuration (same structure as `get_ai_config` response) |

**Response**

```json
{"type": "sync_ai_config", "success": true}
```

**Example**

```json
// Request
{
  "type": "sync_ai_config",
  "config": {
    "voice_ai": {"enabled": true, "wake_word": "Hey XOS", "language": "en-US"},
    "vision_ai": {"enabled": false}
  }
}

// Response
{"type": "sync_ai_config", "success": true}
```

---

#### 6.11.3 Sync Voice AI

Update voice assistant settings only.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `sync_voice_ai` |
| **Short type** | `svai` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"sync_voice_ai"` |
| `enabled` | boolean | No | Enable/disable voice AI |
| `wake_word` | string | No | Wake word (e.g., `"Hey XOS"`) |
| `wake_sensitivity` | number | No | 0.0–1.0 |
| `language` | string | No | e.g., `"zh-CN"`, `"en-US"` |
| `tts_enabled` | boolean | No | Text-to-speech output |
| `tts_voice` | string | No | Voice profile |
| `tts_speed` | number | No | 0.5–2.0 |

**Response**

```json
{"type": "sync_voice_ai", "success": true}
```

---

#### 6.11.4 Sync Vision AI

Update vision/computer-vision settings.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `sync_vision_ai` |
| **Short type** | `sviai` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"sync_vision_ai"` |
| `enabled` | boolean | No | Enable/disable |
| `model` | string | No | Model identifier |
| `auto_analyze` | boolean | No | Auto-analyze camera feed |
| `confidence_threshold` | number | No | 0.0–1.0 |

**Response**

```json
{"type": "sync_vision_ai", "success": true}
```

---

#### 6.11.5 Sync Voice Wake

Configure wake-word detection settings.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `sync_voice_wake` |
| **Short type** | `svw` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"sync_voice_wake"` |
| `enabled` | boolean | ✅ | Enable/disable wake word |
| `wake_word` | string | No | Custom wake word |
| `sensitivity` | number | No | 0.0–1.0 |

**Response**

```json
{"type": "sync_voice_wake", "success": true}
```

---

#### 6.11.6 Sync Custom Commands

Push a list of custom voice/gesture commands.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `sync_custom_commands` |
| **Short type** | `sccmd` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"sync_custom_commands"` |
| `commands` | array | ✅ | Array of `{trigger: string, action: string, params?: object}` |

**Response**

```json
{"type": "sync_custom_commands", "success": true}
```

**Example**

```json
// Request
{
  "type": "sync_custom_commands",
  "commands": [
    {"trigger": "take a photo", "action": "capture_photo"},
    {"trigger": "start recording", "action": "start_recording"},
    {"trigger": "show time", "action": "display_text", "params": {"text": "Current time: {time}"}}
  ]
}

// Response
{"type": "sync_custom_commands", "success": true}
```

---

#### 6.11.7 Quick Center Config

Configure the Quick Center overlay behavior.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `quick_center_config` |
| **Short type** | `qccfg` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"quick_center_config"` |
| `enabled` | boolean | No | Enable/disable Quick Center |
| `trigger_words` | string[] | No | Words that activate Quick Center |
| `auto_dismiss_seconds` | integer | No | Auto-hide after N seconds (0 = manual) |
| `position` | string | No | `"center"`, `"top-left"`, `"top-right"`, `"bottom-left"`, `"bottom-right"` |

**Response**

```json
{"type": "quick_center_config", "success": true}
```

**Example**

```json
// Request
{
  "type": "quick_center_config",
  "trigger_words": ["translate", "identify", "what is", "search", "weather"],
  "auto_dismiss_seconds": 10,
  "position": "center"
}

// Response
{"type": "quick_center_config", "success": true}
```

---

### 6.12 Bluetooth Peripherals

---

#### 6.12.1 Connect Bluetooth Audio / Pair A2DP

Pair and connect a Bluetooth audio device (headphones, speaker) to the glasses.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `connect_bluetooth_audio` or `bluetooth_audio_pair` |
| **Short type** | `btaud` / `bta_pair` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"connect_bluetooth_audio"` or `"bluetooth_audio_pair"` |
| `address` | string | ✅ | Bluetooth MAC address |
| `name` | string | No | Device name (for display) |

**Response**

```json
{
  "type": "connect_bluetooth_audio",
  "success": true,
  "name": "AirPods Pro",
  "address": "AA:BB:CC:DD:EE:FF"
}
```

**Example**

```json
// Request
{"type": "connect_bluetooth_audio", "address": "AA:BB:CC:DD:EE:FF", "name": "AirPods Pro"}

// Short
{"t": "btaud", "addr": "AA:BB:CC:DD:EE:FF", "name": "AirPods Pro"}

// Response
{"type": "connect_bluetooth_audio", "success": true, "name": "AirPods Pro", "address": "AA:BB:CC:DD:EE:FF"}
```

---

#### 6.12.2 Bluetooth HID Pair

Pair a Bluetooth HID device (keyboard, mouse, ring remote) to the glasses.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `bluetooth_hid_pair` |
| **Short type** | `bthid` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"bluetooth_hid_pair"` |
| `address` | string | ✅ | Bluetooth MAC address |
| `name` | string | No | Device name |

**Response**

```json
{"type": "bluetooth_hid_pair", "success": true, "name": "BT Ring Remote", "address": "11:22:33:44:55:66"}
```

---

#### 6.12.3 Bluetooth Tethering Enable / Disable

Toggle Bluetooth tethering (Internet sharing via BT PAN).

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `bluetooth_tethering_enable` / `bluetooth_tethering_disable` |
| **Short type** | `bton` / `btoff` |

**Request**

```json
{"type": "bluetooth_tethering_enable"}
```

**Response**

```json
{"type": "bluetooth_tethering_enable", "success": true}
```

**Example**

```json
// Enable
{"type": "bluetooth_tethering_enable"}

// Disable
{"type": "bluetooth_tethering_disable"}

// Short enable
{"t": "bton"}

// Short disable
{"t": "btoff"}
```

---

#### 6.12.4 HID Key Events

Send keyboard key events from phone to glasses (when glasses act as HID host or the phone is controlling the glasses' input).

##### hid_key_back

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `hid_key_back` |
| **Short type** | `hkback` |

```json
// Request
{"type": "hid_key_back"}

// Response
{"type": "hid_key_back", "success": true}
```

##### hid_key_home

| | |
|---|---|
| **Standard type** | `hid_key_home` |
| **Short type** | `hkhome` |

```json
{"type": "hid_key_home"}
```

##### hid_key_enter

| | |
|---|---|
| **Standard type** | `hid_key_enter` |
| **Short type** | `hkenter` |

```json
{"type": "hid_key_enter"}
```

##### hid_key_recent

| | |
|---|---|
| **Standard type** | `hid_key_recent` |
| **Short type** | `hkrecent` |

```json
{"type": "hid_key_recent"}
```

---

#### 6.12.5 HID Mouse Events

##### hid_mouse_move

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `hid_mouse_move` |
| **Short type** | `hmmove` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"hid_mouse_move"` |
| `x` | integer | ✅ | Relative X delta |
| `y` | integer | ✅ | Relative Y delta |

**Response**

```json
{"type": "hid_mouse_move", "success": true}
```

**Example**

```json
// Request
{"type": "hid_mouse_move", "x": 10, "y": -5}

// Short
{"t": "hmmove", "x": 10, "y": -5}
```

##### hid_mouse_click

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `hid_mouse_click` |
| **Short type** | `hmclick` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"hid_mouse_click"` |
| `button` | string | ✅ | `"left"`, `"right"`, or `"middle"` |
| `action` | string | No | `"click"`, `"down"`, `"up"`, `"double"` (default: `"click"`) |

**Response**

```json
{"type": "hid_mouse_click", "success": true}
```

**Example**

```json
// Request
{"type": "hid_mouse_click", "button": "left"}

// Short
{"t": "hmclick", "btn": "left"}

// Response
{"type": "hid_mouse_click", "success": true}
```

---

### 6.13 System

---

#### 6.13.1 Restart App

Restart the glasses companion application.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `restart_app` |
| **Short type** | `rapp` |

**Request**

```json
{"type": "restart_app"}
```

**Response**

```json
{"type": "restart_app", "success": true}
```

> **⚠️ Warning:** This disconnects BLE. The connection must be re-established.

---

#### 6.13.2 Restart BLE Service

Restart only the BLE GATT service without restarting the full app.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `restart_ble_service` |
| **Short type** | `rble` |

**Request**

```json
{"type": "restart_ble_service"}
```

**Response**

```json
{"type": "restart_ble_service", "success": true}
```

> **⚠️ Warning:** This disconnects BLE temporarily. Reconnect after a short delay (~2 seconds).

---

#### 6.13.3 Install App (OTA)

Install or update an application on the glasses over-the-air.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `install_app` |
| **Short type** | `iapk` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"install_app"` |
| `package_name` | string | ✅ | App package/bundle identifier |
| `file_url` | string | ✅ | Download URL for the APK/IPA |
| `version` | string | No | Version string |
| `checksum` | string | No | `"sha256:..."` for verification |

**Response**

```json
{
  "type": "install_app",
  "success": true,
  "package_name": "com.example.app",
  "status": "downloading"
}
```

**Progress updates (server push):**

```json
{
  "type": "install_app",
  "package_name": "com.example.app",
  "status": "installing",
  "progress": 75
}
```

**Completion:**

```json
{
  "type": "install_app",
  "success": true,
  "package_name": "com.example.app",
  "status": "completed"
}
```

**Example**

```json
// Request
{
  "type": "install_app",
  "package_name": "com.example.app",
  "file_url": "https://updates.example.com/app_v2.apk",
  "version": "2.0.0",
  "checksum": "sha256:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
}

// Response (acknowledgement)
{
  "type": "install_app",
  "success": true,
  "package_name": "com.example.app",
  "status": "downloading"
}
```

---

#### 6.13.4 Sync Reminders

Push a list of reminders to the glasses.

| | |
|---|---|
| **Direction** | Phone → Glasses |
| **Standard type** | `sync_reminders` |
| **Short type** | `srem` |

**Request**

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | `"sync_reminders"` |
| `reminders` | array | ✅ | List of reminder objects |
| `reminders[].id` | string | ✅ | Unique reminder ID |
| `reminders[].title` | string | ✅ | Reminder title |
| `reminders[].time` | string | ✅ | ISO 8601 datetime |
| `reminders[].repeat_type` | string | No | `"none"`, `"daily"`, `"weekly"`, `"monthly"`, `"custom"` |
| `reminders[].repeat_days` | integer[] | No | Days of week (1=Mon, 7=Sun) for weekly repeat |
| `reminders[].note` | string | No | Additional note |
| `reminders[].enabled` | boolean | No | Default: `true` |

**Response**

```json
{"type": "sync_reminders", "success": true, "count": 3}
```

**Example**

```json
// Request
{
  "type": "sync_reminders",
  "reminders": [
    {"id": "r1", "title": "Team standup", "time": "2026-07-03T09:00:00+08:00", "repeat_type": "daily"},
    {"id": "r2", "title": "Take medication", "time": "2026-07-03T12:00:00+08:00", "repeat_type": "daily"},
    {"id": "r3", "title": "Pick up dry cleaning", "time": "2026-07-03T17:30:00+08:00", "repeat_type": "none"}
  ]
}

// Response
{"type": "sync_reminders", "success": true, "count": 3}
```

---

## 7. Event Push Reference

These messages are **pushed unsolicited** from Glasses → Phone. Subscribe to the Response characteristic (notify) to receive them.

### 7.1 Connection Events

| Event Type | Short Type | Description |
|---|---|---|
| `connected_ack` | `conn` | Device info after handshake |
| `handshake_response` | `hsr` | Handshake acknowledgement |

### 7.2 Camera & Recording Events

| Event Type | Short Type | Description |
|---|---|---|
| `recording_state` | `recst` | Periodic recording status |
| `photo_captured` | `picap` | Photo taken successfully |
| `recording_started` | `recsta` | Recording began |
| `recording_stopped` | `recsto` | Recording ended |

### 7.3 File Events

| Event Type | Short Type | Description |
|---|---|---|
| `file_update` | `fupd` | File system changed |
| `file_transfer_info` | `fti` | Transfer metadata |
| `file_chunk` | `fchk` | Chunk of file data |
| `file_transfer_complete` | `ftc` | Transfer finished |
| `file_transfer_cancelled` | `ftcxl` | Transfer cancelled |

**file_update example:**

```json
{
  "type": "file_update",
  "file_count": 46,
  "video_count": 13,
  "photo_count": 33
}
```

### 7.4 WiFi Events

| Event Type | Short Type | Description |
|---|---|---|
| `wfd_info` | `wfdi` | WiFi Direct info available |
| `wfd_info_response` | `wfdir` | WiFi Direct connection details |
| `softap_info` | `sapi` | SoftAP created |
| `softap_closed` | `sapc` | SoftAP terminated |

### 7.5 Teleprompter Events

| Event Type | Short Type | Description |
|---|---|---|
| `teleprompter_scroll` | `tp_sc` | Scroll position update |
| `teleprompter_page` | `tp_pg` | Page change |
| `teleprompter_highlight` | `tp_hl` | Highlight range |
| `teleprompter_line_info` | `tp_li` | Line/pace info |
| `teleprompter_received` | `tp_rcv` | Script received |
| `teleprompter_sync` | `tp_sync` | Sync state response |

### 7.6 Translation Events

| Event Type | Short Type | Description |
|---|---|---|
| `translation_result` | `tran_r` | New translation output |

---

## 8. Error Handling

### 8.1 Error Response Format

When a command fails, the glasses respond with an error object:

```json
{
  "type": "error",
  "code": "INVALID_PARAMS",
  "message": "Missing required field: brightness",
  "command_type": "set_brightness",
  "timestamp": 1751554500000
}
```

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | string | ✅ | Always `"error"` |
| `code` | string | ✅ | Machine-readable error code |
| `message` | string | ✅ | Human-readable description |
| `command_type` | string | No | The command that triggered the error |
| `details` | object | No | Extra structured info |

**Short form:**

```json
{"t": "err", "code": "INVALID_PARAMS", "m": "Missing required field: brightness"}
```

### 8.2 Error Codes

| Code | Description |
|---|---|
| `INVALID_PARAMS` | Missing or invalid required fields |
| `INVALID_COMMAND` | Unknown command type |
| `NOT_CONNECTED` | Action requires WiFi/BT connection |
| `AUTH_FAILED` | WiFi authentication failure |
| `NETWORK_ERROR` | WiFi/network unavailable |
| `FILE_NOT_FOUND` | Requested file does not exist |
| `FILE_TOO_LARGE` | File exceeds transfer limits |
| `TRANSFER_IN_PROGRESS` | Another transfer is active |
| `TRANSFER_FAILED` | Transfer encountered an error |
| `CAMERA_IN_USE` | Camera is already active |
| `RECORDING_IN_PROGRESS` | Already recording |
| `NOT_RECORDING` | No active recording to stop |
| `STORAGE_FULL` | Device storage exhausted |
| `BATTERY_LOW` | Battery too low for operation |
| `PERMISSION_DENIED` | Operation requires user consent |
| `DEVICE_BUSY` | Hardware resource unavailable |
| `TIMEOUT` | Operation timed out |
| `UNSUPPORTED` | Feature not available on this model/firmware |
| `INTERNAL_ERROR` | Unexpected internal failure |

### 8.3 Client-Side Error Handling Best Practices

```python
def handle_error(error: dict):
    code = error.get("code", "UNKNOWN")
    
    if code == "TRANSFER_IN_PROGRESS":
        # Wait or cancel existing transfer
        pass
    elif code == "BATTERY_LOW":
        # Notify user, retry later
        pass
    elif code == "STORAGE_FULL":
        # Prompt user to free space
        pass
    elif code == "TIMEOUT":
        # Retry with exponential backoff
        pass
    elif code == "AUTH_FAILED":
        # Re-prompt for credentials
        pass
    else:
        # Log and report
        log_error(code, error.get("message"))
```

### 8.4 Timeout Handling

| Operation | Timeout | Notes |
|---|---|---|
| Handshake response | 8 seconds | Retry up to 3 times |
| Heartbeat pong | 10 seconds | Max 3 missed before disconnect |
| Command response | 15 seconds | General command timeout |
| File transfer chunk ack | 30 seconds | Per-chunk timeout |
| WiFi scan | 15 seconds | Network scan duration |
| WiFi connect | 30 seconds | Connection timeout |
| App install | 300 seconds | OTA download + install |

---

## 9. Version Compatibility

### 9.1 Protocol Versioning

The protocol version is inferred from the `firmware_version` and `app_version` fields in `connected_ack`. There is no explicit protocol version negotiation — clients should be forward-compatible with unknown fields.

### 9.2 Compatibility Matrix

| Firmware | Protocol Changes |
|---|---|
| 1.x | Initial protocol. Basic commands only. No short protocol. |
| 2.0 | Added short protocol, chunked transmission, teleprompter, translation. |
| 2.1 | Added casting, AI config sync, reminders, Bluetooth peripherals, desktop viewport, QuickCenter viewport. |

### 9.3 Forward Compatibility Rules

1. **Ignore unknown fields** — never reject a message because it has extra fields.
2. **Ignore unknown `type` values** — new command types may be added.
3. **Graceful degradation** — if a command returns `UNSUPPORTED`, fall back or skip.
4. **Check `firmware_version`** — use semver comparison to gate feature availability.

```python
def supports_feature(firmware_version: str, min_version: str) -> bool:
    from packaging.version import Version
    return Version(firmware_version) >= Version(min_version)

if supports_feature(connected_ack["firmware_version"], "2.1.0"):
    # Casting features available
    send_command({"type": "start_media_casting", ...})
else:
    # Gracefully skip
    log_info("Casting not supported on firmware < 2.1.0")
```

---

## 10. Appendix: Short Protocol Mapping Tables

### 10.1 Command Type Short Codes

| Standard Type | Short Code | Category |
|---|---|---|
| `handshake` | `hs` | Connection |
| `handshake_response` | `hsr` | Connection |
| `ping` | `p` | Connection |
| `pong` | `o` | Connection |
| `connected_ack` | `conn` | Connection |
| `notification_settings` | `ntfset` | Connection |
| `get_settings` | `gset` | Device Info |
| `get_status` | `gstat` | Device Info |
| `get_wifi_info` | `gwifi` | Device Info |
| `get_wifi_status` | `gwifi` | Device Info |
| `get_bluetooth_devices` | `gbt` | Device Info |
| `scan_bluetooth_devices` | `scanbt` | Device Info |
| `get_bluetooth_tethering_status` | `gbtt` | Device Info |
| `set_brightness` | `bri` | Display |
| `set_sleep_timeout` | `slpt` | Display |
| `set_volume` | `vol` | Display |
| `set_display_distance` | `dispdist` | Display |
| `set_rgb_ratio` | `rgb` | Display |
| `set_transform` | `xform` | Display |
| `desktop_viewport` | `dview` | Display |
| `quickcenter_viewport` | `qcview` | Display |
| `launch_camera` | `cam_on` | Camera |
| `release_camera_control` | `cam_off` | Camera |
| `capture_photo` | `photo` | Camera |
| `photo_captured` | `picap` | Camera |
| `start_recording` | `rec_s` | Camera |
| `stop_recording` | `rec_e` | Camera |
| `recording_started` | `recsta` | Camera |
| `recording_stopped` | `recsto` | Camera |
| `get_recording_duration` | `recdur` | Camera |
| `recording_state` | `recst` | Camera |
| `list_files` | `ls` | File |
| `request_file_list` | `flist` | File |
| `file_list_response` | `flistr` | File |
| `request_file_count` | `fcnt` | File |
| `request_file` | `rfile` | File |
| `request_transfer` | `rtfer` | File |
| `ble_transfer` | `btfer` | File |
| `ble_transfer_ack` | `btfack` | File |
| `file_transfer_info` | `fti` | File |
| `file_chunk` | `fchk` | File |
| `ble_chunk_ack` | `bchack` | File |
| `file_transfer_complete` | `ftc` | File |
| `file_transfer_cancelled` | `ftcxl` | File |
| `transfer_complete` | `tferok` | File |
| `file_update` | `fupd` | File |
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
| `teleprompter` | `tp` | Teleprompter |
| `teleprompter_enter` | `tp_ent` | Teleprompter |
| `teleprompter_control` | `tp_ctrl` | Teleprompter |
| `teleprompter_config` | `tp_cfg` | Teleprompter |
| `teleprompter_sync_request` | `tp_sr` | Teleprompter |
| `teleprompter_sync` | `tp_sync` | Teleprompter |
| `teleprompter_file` | `tp_file` | Teleprompter |
| `teleprompter_file_chunk` | `tp_fchk` | Teleprompter |
| `teleprompter_file_complete` | `tp_fok` | Teleprompter |
| `teleprompter_scroll` | `tp_sc` | Teleprompter |
| `teleprompter_page` | `tp_pg` | Teleprompter |
| `teleprompter_highlight` | `tp_hl` | Teleprompter |
| `teleprompter_line_info` | `tp_li` | Teleprompter |
| `teleprompter_received` | `tp_rcv` | Teleprompter |
| `notification` | `ntf` | Notification |
| `navigation_start` | `nav_s` | Navigation |
| `navigation_end` | `nav_e` | Navigation |
| `navigation_display_mode` | `navdm` | Navigation |
| `gps_data` | `gps` | GPS |
| `start_translation` | `tran_s` | Translation |
| `stop_translation` | `tran_e` | Translation |
| `update_translation_style` | `tran_sty` | Translation |
| `get_translation_status` | `gtran` | Translation |
| `translation_result` | `tran_r` | Translation |
| `start_media_casting` | `cast_m` | Casting |
| `start_screen_mirroring` | `cast_s` | Casting |
| `stop_casting` | `cast_e` | Casting |
| `get_ai_config` | `gaicfg` | AI |
| `sync_ai_config` | `saicfg` | AI |
| `sync_voice_ai` | `svai` | AI |
| `sync_vision_ai` | `sviai` | AI |
| `sync_voice_wake` | `svw` | AI |
| `sync_custom_commands` | `sccmd` | AI |
| `quick_center_config` | `qccfg` | AI |
| `connect_bluetooth_audio` | `btaud` | BT Peripheral |
| `bluetooth_audio_pair` | `bta_pair` | BT Peripheral |
| `bluetooth_hid_pair` | `bthid` | BT Peripheral |
| `bluetooth_tethering_enable` | `bton` | BT Peripheral |
| `bluetooth_tethering_disable` | `btoff` | BT Peripheral |
| `hid_key_back` | `hkback` | BT Peripheral |
| `hid_key_home` | `hkhome` | BT Peripheral |
| `hid_key_enter` | `hkenter` | BT Peripheral |
| `hid_key_recent` | `hkrecent` | BT Peripheral |
| `hid_mouse_move` | `hmmove` | BT Peripheral |
| `hid_mouse_click` | `hmclick` | BT Peripheral |
| `restart_app` | `rapp` | System |
| `restart_ble_service` | `rble` | System |
| `install_app` | `iapk` | System |
| `sync_reminders` | `srem` | System |
| `error` | `err` | Error |

### 10.2 Field Name Short Codes

| Standard Field | Short Code | Type |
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

### 10.3 Short Protocol Detection

```
if "t" in message:
    # Short protocol — use short code tables
    command_type = SHORT_TO_STANDARD_TYPE[message["t"]]
else:
    # Standard protocol
    command_type = message["type"]
```

### 10.4 Implementation Reference

```python
# Short protocol encoding helper
STANDARD_TO_SHORT_FIELD = {
    "type": "t", "success": "s", "message": "m",
    "text": "txt", "title": "ti", "content": "c",
    "file_path": "fp", "file_size": "fs", "file_name": "fn",
    "file_id": "fid", "chunk_index": "ci", "total_chunks": "tc",
    "timestamp": "ts", "lat": "la", "lng": "ln",
    "accuracy": "ac", "speed": "sp", "bearing": "br",
    "ssid": "ss", "password": "pw", "ip": "ip",
    # ... (full table above)
}

STANDARD_TO_SHORT_TYPE = {
    "ping": "p", "pong": "o", "handshake": "hs",
    "capture_photo": "photo", "start_recording": "rec_s",
    "stop_recording": "rec_e",
    # ... (full table in §10.1)
}

def encode_short(message: dict) -> dict:
    """Convert standard message to short protocol."""
    result = {}
    for key, value in message.items():
        if key == "type":
            result["t"] = STANDARD_TO_SHORT_TYPE.get(value, value)
        else:
            short_key = STANDARD_TO_SHORT_FIELD.get(key, key)
            # Recursively encode nested objects/arrays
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
    """Determine if short protocol should be used."""
    json_str = json.dumps(message, separators=(",", ":"), ensure_ascii=False)
    return len(json_str.encode("utf-8")) > 100
```

---

> **Document version:** 1.0.0  
> **Maintained by:** XOS Smart Glasses Engineering Team  
> **Questions / feedback:** dev@xosglasses.com
