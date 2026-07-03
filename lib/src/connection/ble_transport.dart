/// Low-level BLE transport layer (internal).
///
/// Wraps all raw BLE operations: scanning, connection, service discovery,
/// handshake, heartbeat, command send/receive with chunking and short protocol.
///
/// This is the foundation layer used by all higher-level SDK modules.
library ble_transport;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart' as fb;
import 'package:permission_handler/permission_handler.dart';

import '../models/models.dart';
import '../command/protocol_codec.dart';

/// Internal BLE transport — do not use directly.
class BleTransport {
  // ============================================================
  // UUIDs
  // ============================================================

  static const String serviceUuid = 'E17B30C9-D86B-4181-8FD0-0927ACD46008';
  static const String charCommandUuid = '9DF3E764-5883-4441-AAD1-248DDCF91045';
  static const String charResponseUuid = '6D71D605-4D90-4EF7-9A8F-616BAC0A337D';

  static const int manufacturerId = 0xFFFF;

  // ============================================================
  // State
  // ============================================================

  fb.BluetoothDevice? _device;
  fb.BluetoothCharacteristic? _writeChar;
  fb.BluetoothCharacteristic? _notifyChar;
  StreamSubscription? _notifySub;
  StreamSubscription? _scanSub;

  bool _isConnected = false;
  bool _isScanning = false;
  bool _isSendingChunked = false;
  bool _isReconnecting = false;
  bool _isConnectionFailed = false;

  Timer? _heartbeatTimer;
  DateTime? _lastHeartbeatResponse;
  int _consecutiveMissedHeartbeats = 0;
  static const Duration _heartbeatInterval = Duration(seconds: 10);
  static const Duration _heartbeatTimeout = Duration(seconds: 30);
  static const int _maxMissedHeartbeats = 3;

  final Map<String, fb.ScanResult> _discoveredDevices = {};
  final Map<String, String> _deviceSerialNumbers = {};

  // ============================================================
  // Stream Controllers
  // ============================================================

  final _messageController = StreamController<Map<String, dynamic>>.broadcast();
  final _deviceController = StreamController<DiscoveredDevice>.broadcast();
  final _connectionStateController = StreamController<ConnectionStateInfo>.broadcast();
  final _deviceInfoController = StreamController<DeviceInfo>.broadcast();
  final _wifiStatusController = StreamController<WiFiStatus>.broadcast();
  final _recordingStateController = StreamController<RecordingStatus>.broadcast();

  String? _errorMessage;

  // ============================================================
  // Public accessors
  // ============================================================

  Stream<Map<String, dynamic>> get onMessage => _messageController.stream;
  Stream<DiscoveredDevice> get onDeviceDiscovered => _deviceController.stream;
  Stream<ConnectionStateInfo> get onConnectionStateChanged => _connectionStateController.stream;
  Stream<DeviceInfo> get onDeviceInfoChanged => _deviceInfoController.stream;
  Stream<WiFiStatus> get onWiFiStatusChanged => _wifiStatusController.stream;
  Stream<RecordingStatus> get onRecordingStatusChanged => _recordingStateController.stream;

  bool get isConnected => _isConnected;
  bool get isScanning => _isScanning;
  bool get isReconnecting => _isReconnecting;
  bool get isConnectionFailed => _isConnectionFailed;
  bool get isSendingChunked => _isSendingChunked;
  String? get errorMessage => _errorMessage;
  fb.BluetoothDevice? get device => _device;

  // ============================================================
  // Initialization
  // ============================================================

  Future<bool> initialize() async {
    try {
      final granted = await _requestPermissions();
      if (!granted) {
        _errorMessage = 'Bluetooth permissions not granted';
        return false;
      }
      if (await fb.FlutterBluePlus.isAvailable == false) {
        _errorMessage = 'Bluetooth not supported on this device';
        return false;
      }
      final adapterState = await fb.FlutterBluePlus.adapterState.first;
      if (adapterState != fb.BluetoothAdapterState.on) {
        _errorMessage = 'Please enable Bluetooth';
        return false;
      }
      await Future.delayed(const Duration(seconds: 1));
      _errorMessage = null;
      return true;
    } catch (e) {
      _errorMessage = 'Bluetooth init failed: $e';
      return false;
    }
  }

  Future<bool> _requestPermissions() async {
    final btStatus = await Permission.bluetooth.request();
    final btScanStatus = await Permission.bluetoothScan.request();
    final btConnectStatus = await Permission.bluetoothConnect.request();
    final locStatus = await Permission.locationWhenInUse.request();
    return btStatus.isGranted && btScanStatus.isGranted &&
        btConnectStatus.isGranted && locStatus.isGranted;
  }

  // ============================================================
  // Scanning
  // ============================================================

  Future<void> startDiscovery({
    int retryCount = 0,
    bool autoReconnect = false,
    String? expectedDeviceId,
  }) async {
    if (_isScanning) return;
    _isScanning = true;

    if (retryCount == 0) _discoveredDevices.clear();
    await _scanSub?.cancel();

    bool deviceFound = false;

    _scanSub = fb.FlutterBluePlus.scanResults.listen((results) {
      if (!_isScanning || deviceFound) return;

      for (final result in results) {
        final device = result.device;
        final name = device.platformName.toLowerCase();
        final deviceId = device.remoteId.toString();
        final serialNumber = _parseSerialNumberFromAdvertisement(result);

        // Auto-reconnect mode: match by serial
        if (autoReconnect && expectedDeviceId != null && serialNumber != null) {
          if (_isDeviceIdMatch(serialNumber, expectedDeviceId)) {
            deviceFound = true;
            _emitDeviceDiscovered(device, result.rssi, serialNumber, true);
            stopDiscovery();
            return;
          }
          continue;
        }

        // Normal scan: collect glasses devices
        if (name.contains('coray') || name.contains('ai') || name.contains('exumu') || name.contains('glass')) {
          if (!_discoveredDevices.containsKey(deviceId) ||
              _discoveredDevices[deviceId]!.rssi < result.rssi) {
            final isNew = !_discoveredDevices.containsKey(deviceId);
            _discoveredDevices[deviceId] = result;
            if (serialNumber != null) {
              _deviceSerialNumbers[deviceId] = '0x${serialNumber.toRadixString(16).toUpperCase().padLeft(8, '0')}';
            }
            if (isNew) {
              _emitDeviceDiscovered(device, result.rssi, serialNumber, false);
            }
          }
        }
      }
    });

    try {
      final scanDuration = autoReconnect ? 5 : 8;
      await fb.FlutterBluePlus.startScan(
        timeout: Duration(seconds: scanDuration),
        androidUsesFineLocation: false,
      );

      int waited = 0;
      while (_isScanning && waited < scanDuration) {
        await Future.delayed(const Duration(seconds: 1));
        waited++;
      }

      if (_isScanning) {
        await stopDiscovery();
        if (!autoReconnect && _discoveredDevices.isEmpty && retryCount < 3) {
          await Future.delayed(const Duration(seconds: 2));
          await startDiscovery(retryCount: retryCount + 1);
        } else if (autoReconnect && !deviceFound && retryCount < 3) {
          await Future.delayed(const Duration(seconds: 2));
          await startDiscovery(
            retryCount: retryCount + 1,
            autoReconnect: true,
            expectedDeviceId: expectedDeviceId,
          );
        }
      }
    } catch (e) {
      _isScanning = false;
      _errorMessage = 'Scan failed: $e';
    }
  }

  Future<void> stopDiscovery() async {
    _isScanning = false;
    try {
      await fb.FlutterBluePlus.stopScan();
      await _scanSub?.cancel();
      _scanSub = null;
    } catch (_) {}
  }

  void _emitDeviceDiscovered(
    fb.BluetoothDevice device,
    int rssi,
    int? serialNumber,
    bool isPaired,
  ) {
    _deviceController.add(DiscoveredDevice(
      deviceId: device.remoteId.toString(),
      name: device.platformName,
      rssi: rssi,
      serialNumber: serialNumber != null
          ? '0x${serialNumber.toRadixString(16).toUpperCase().padLeft(8, '0')}'
          : null,
      isPaired: isPaired,
    ));
  }

  // ============================================================
  // Serial Number / Device ID Matching
  // ============================================================

  int? _parseSerialNumberFromAdvertisement(fb.ScanResult result) {
    final data = result.advertisementData.manufacturerData;
    if (data.containsKey(manufacturerId)) {
      final bytes = data[manufacturerId]!;
      if (bytes.length >= 5) {
        return ((bytes[1] & 0xFF) << 24) |
            ((bytes[2] & 0xFF) << 16) |
            ((bytes[3] & 0xFF) << 8) |
            (bytes[4] & 0xFF);
      }
    }
    return null;
  }

  bool _isDeviceIdMatch(int broadcastSerial, String savedDeviceId) {
    if (savedDeviceId.length < 4) return false;
    try {
      final prefix = savedDeviceId.substring(0, 4);
      int expected = 0;
      for (int i = 0; i < prefix.length; i++) {
        expected = (expected << 8) | (prefix.codeUnitAt(i) & 0xFF);
      }
      return broadcastSerial == expected;
    } catch (_) {
      return false;
    }
  }

  // ============================================================
  // Connection
  // ============================================================

  Future<bool> connect(fb.BluetoothDevice device) async {
    try {
      _updateConnectionState(ConnectionState.connecting);

      await device.connect(
        timeout: const Duration(seconds: 15),
        autoConnect: false,
      );

      // Discover services
      final srvcs = await _discoverServicesWithTimeout(device);
      if (srvcs == null || srvcs.isEmpty) {
        _updateConnectionState(ConnectionState.failed, 'No services found');
        return false;
      }

      if (!await _findCharacteristics(srvcs)) {
        _updateConnectionState(ConnectionState.failed, 'Characteristics not found');
        return false;
      }

      // Request high connection priority
      await _requestConnectionPriority();

      // Enable notifications
      await _notifyChar!.setNotifyValue(true);
      _notifySub?.cancel();
      _notifySub = _notifyChar!.lastValueStream.listen(_onDataReceived);

      // Perform handshake
      if (!await _performHandshake()) {
        await device.disconnect();
        _updateConnectionState(ConnectionState.failed, 'Handshake failed');
        return false;
      }

      _device = device;
      _isConnected = true;
      _updateConnectionState(ConnectionState.connected);
      _startHeartbeat();
      return true;
    } catch (e) {
      _updateConnectionState(ConnectionState.failed, 'Connection error: $e');
      try { await device.disconnect(); } catch (_) {}
      return false;
    }
  }

  Future<List<fb.BluetoothService>?> _discoverServicesWithTimeout(
    fb.BluetoothDevice device,
  ) async {
    try {
      return await device.discoverServices().timeout(
        const Duration(seconds: 10),
      );
    } catch (_) {
      return null;
    }
  }

  Future<bool> _findCharacteristics(List<fb.BluetoothService> services) async {
    for (final service in services) {
      if (service.uuid.toString().toLowerCase() == serviceUuid.toLowerCase()) {
        for (final char in service.characteristics) {
          final uuid = char.uuid.toString().toLowerCase();
          if (uuid == charCommandUuid.toLowerCase()) {
            _writeChar = char;
          } else if (uuid == charResponseUuid.toLowerCase()) {
            _notifyChar = char;
          }
        }
      }
    }
    return _writeChar != null && _notifyChar != null;
  }

  Future<void> _requestConnectionPriority() async {
    try {
      await _device?.requestConnectionPriority(
        connectionPriorityRequest: fb.ConnectionPriority.high,
      );
    } catch (_) {}
  }

  // ============================================================
  // Disconnection
  // ============================================================

  Future<void> disconnect() async {
    _stopHeartbeat();
    _isConnected = false;
    await _notifySub?.cancel();
    _notifySub = null;
    try { await _device?.disconnect(); } catch (_) {}
    _device = null;
    _writeChar = null;
    _notifyChar = null;
    _updateConnectionState(ConnectionState.disconnected);
  }

  // ============================================================
  // Handshake
  // ============================================================

  static const int _handshakeRetryCount = 3;
  static const Duration _handshakeTimeout = Duration(seconds: 8);

  Future<bool> _performHandshake() async {
    for (int retry = 0; retry < _handshakeRetryCount; retry++) {
      try {
        await _sendRaw(jsonEncode({
          'type': 'handshake',
          'timestamp': DateTime.now().millisecondsSinceEpoch,
        }));

        final completer = Completer<bool>();
        late StreamSubscription sub;
        sub = _messageController.stream.listen((msg) {
          if (msg['type'] == 'handshake_response') {
            completer.complete(true);
          }
        });

        final result = await completer.future.timeout(
          _handshakeTimeout,
          onTimeout: () => false,
        );
        await sub.cancel();

        if (result) return true;

        if (retry < _handshakeRetryCount - 1) {
          await Future.delayed(const Duration(seconds: 1));
        }
      } catch (_) {
        if (retry < _handshakeRetryCount - 1) {
          await Future.delayed(const Duration(seconds: 1));
        }
      }
    }

    // All retries failed - request BLE restart on glasses
    try {
      await _sendRaw(jsonEncode({'type': 'restart_ble_service'}));
      await Future.delayed(const Duration(seconds: 2));
    } catch (_) {}
    return false;
  }

  // ============================================================
  // Heartbeat
  // ============================================================

  void _startHeartbeat() {
    _stopHeartbeat();
    _lastHeartbeatResponse = DateTime.now();
    _consecutiveMissedHeartbeats = 0;

    _heartbeatTimer = Timer.periodic(_heartbeatInterval, (_) async {
      if (!_isConnected || _isSendingChunked) return;

      try {
        await _sendRaw(jsonEncode({'type': 'ping'}), timeout: Duration.zero);

        final elapsed = DateTime.now().difference(_lastHeartbeatResponse!);
        if (elapsed > _heartbeatTimeout) {
          _consecutiveMissedHeartbeats++;
          if (_consecutiveMissedHeartbeats >= _maxMissedHeartbeats) {
            _handleDisconnection();
          }
        } else {
          if (_consecutiveMissedHeartbeats > 0) {
            _consecutiveMissedHeartbeats = 0;
          }
        }
      } catch (_) {
        _consecutiveMissedHeartbeats++;
        if (_consecutiveMissedHeartbeats >= _maxMissedHeartbeats) {
          _handleDisconnection();
        }
      }
    });
  }

  void _stopHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
  }

  void _handleHeartbeatResponse(Map<String, dynamic> message) {
    _lastHeartbeatResponse = DateTime.now();
  }

  // ============================================================
  // Send Commands
  // ============================================================

  Future<bool> sendCommand(
    Map<String, dynamic> command, {
    int maxRetries = 2,
    bool useShortProtocol = true,
  }) async {
    if (!_isConnected || _writeChar == null) return false;

    // Wait for any in-progress chunked send
    int waitCount = 0;
    while (_isSendingChunked && waitCount < 100) {
      await Future.delayed(const Duration(milliseconds: 100));
      waitCount++;
    }
    if (_isSendingChunked) return false;

    Map<String, dynamic> finalCmd = command;
    if (useShortProtocol) {
      finalCmd = ProtocolCodec.toShortProtocol(command);
    }

    final jsonStr = jsonEncode(finalCmd);
    final data = Uint8List.fromList(utf8.encode('$jsonStr\n'));

    for (int retry = 0; retry <= maxRetries; retry++) {
      try {
        // Request larger MTU if needed
        if (data.length > 20 && retry == 0) {
          try {
            final mtu = await _device!.mtu.first;
            if (mtu < data.length + 3) {
              await _device!.requestMtu(data.length + 3);
            }
          } catch (_) {}
        }

        final mtu = await _device!.mtu.first;
        final maxChunkSize = mtu - 3;

        if (data.length > maxChunkSize) {
          return await _sendChunked(data, maxChunkSize);
        }

        await _writeChar!.write(data, withoutResponse: false)
            .timeout(const Duration(seconds: 5));

        return true;
      } catch (e) {
        if (retry >= maxRetries) return false;
        await Future.delayed(Duration(milliseconds: 200 * (retry + 1)));
      }
    }
    return false;
  }

  Future<bool> _sendRaw(String json, {Duration timeout = Duration.zero}) async {
    if (!_isConnected || _writeChar == null) return false;
    try {
      final data = Uint8List.fromList(utf8.encode('$json\n'));
      final req = _writeChar!.write(data, withoutResponse: timeout == Duration.zero);
      if (timeout == Duration.zero) {
        await req;
      } else {
        await req.timeout(timeout);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  // ============================================================
  // Chunked Send
  // ============================================================

  Future<bool> _sendChunked(Uint8List data, int chunkSize) async {
    if (_isSendingChunked) return false;
    _isSendingChunked = true;

    try {
      // Send start marker
      final startMarker = Uint8List.fromList(
          utf8.encode('{"t":"s","l":${data.length}}'));
      if (!await _writeChunkWithRetry(startMarker, 'start_marker')) {
        return false;
      }

      final safeChunkSize = chunkSize - 10;
      int offset = 0;
      int chunkNum = 0;

      while (offset < data.length) {
        int end = offset + safeChunkSize;
        if (end > data.length) {
          end = data.length;
        } else {
          // Ensure we don't cut mid-UTF8 character
          // 10xxxxxx = continuation byte
          while (end < data.length && end > offset) {
            if ((data[end] & 0xC0) == 0x80) {
              end--;
            } else {
              break;
            }
          }
        }

        final chunk = data.sublist(offset, end);
        if (!await _writeChunkWithRetry(chunk, 'chunk_$chunkNum')) {
          return false;
        }

        offset = end;
        chunkNum++;
      }

      // Send end marker
      final endMarker = Uint8List.fromList(utf8.encode('{"t":"d"}'));
      return await _writeChunkWithRetry(endMarker, 'end_marker');
    } finally {
      _isSendingChunked = false;
    }
  }

  Future<bool> _writeChunkWithRetry(
    Uint8List chunk,
    String chunkName, {
    int maxRetries = 3,
  }) async {
    for (int retry = 0; retry <= maxRetries; retry++) {
      try {
        await _writeChar!.write(chunk, withoutResponse: false);
        return true;
      } catch (e) {
        if (retry >= maxRetries) return false;
        await Future.delayed(Duration(milliseconds: 200 * (retry + 1)));
      }
    }
    return false;
  }

  // ============================================================
  // Receive Data
  // ============================================================

  void _onDataReceived(List<int> data) {
    try {
      final jsonStr = utf8.decode(data);
      _processMessage(jsonStr);
    } catch (e) {
      // Ignore malformed data
    }
  }

  void _processMessage(String jsonStr) {
    try {
      Map<String, dynamic> message = jsonDecode(jsonStr);

      // Convert short protocol to long
      final isShort = message.containsKey('t') && !message.containsKey('type');
      if (isShort) {
        message = ProtocolCodec.fromShortProtocol(message);
      }

      final type = message['type'] as String?;

      // Handle pong
      if (type == 'pong') {
        _handleHeartbeatResponse(message);
        return;
      }

      // Handle connected_ack with device info
      if (type == 'connected_ack') {
        _handleConnectedAck(message);
        return;
      }

      // Handle recording state push
      if (type == 'recording_state') {
        _recordingStateController.add(RecordingStatus(
          isRecording: message['is_recording'] == true,
          durationSeconds: message['duration'] as int? ?? 0,
        ));
      }

      // Broadcast to all listeners
      _messageController.add(message);
    } catch (_) {}
  }

  void _handleConnectedAck(Map<String, dynamic> message) {
    final info = DeviceInfo(
      deviceId: message['device_id'] as String? ?? '',
      deviceModel: message['device_model'] as String?,
      firmwareVersion: message['firmware_version'] as String?,
      appVersion: message['app_version'] as String?,
      batteryLevel: message['battery_level'] as int? ?? 0,
      isCharging: message['is_charging'] as bool? ?? false,
      fileCount: message['file_count'] as int? ?? 0,
      videoCount: message['video_count'] as int? ?? 0,
      photoCount: message['photo_count'] as int? ?? 0,
    );
    _deviceInfoController.add(info);

    // Handle WiFi status
    final wifiConnected = message['wifi_connected'] as bool?;
    if (wifiConnected != null) {
      _wifiStatusController.add(WiFiStatus(
        isConnected: wifiConnected,
        ssid: message['wifi_ssid'] as String?,
        ip: message['wifi_ip'] as String?,
        isHotspot: message['is_hotspot'] as bool? ?? false,
      ));
    }
  }

  // ============================================================
  // Disconnection Handling
  // ============================================================

  void _handleDisconnection() {
    print('[BleTransport] Connection lost from heartbeat timeout');
    _stopHeartbeat();
    _isConnected = false;
    _updateConnectionState(ConnectionState.disconnected, 'Heartbeat timeout');
  }

  void _updateConnectionState(ConnectionState state, [String? error]) {
    _connectionStateController.add(ConnectionStateInfo(
      state: state,
      deviceName: _device?.platformName,
      errorMessage: error,
    ));

    if (state == ConnectionState.disconnected || state == ConnectionState.failed) {
      _isConnected = false;
    }
  }

  // ============================================================
  // Cleanup
  // ============================================================

  void dispose() {
    _stopHeartbeat();
    _notifySub?.cancel();
    _scanSub?.cancel();
    _messageController.close();
    _deviceController.close();
    _connectionStateController.close();
    _deviceInfoController.close();
    _wifiStatusController.close();
    _recordingStateController.close();
  }
}
