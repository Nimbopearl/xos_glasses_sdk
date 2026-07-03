/// Settings Manager implementation (internal).
/// Now with proper response parsing via CommandTransmitter.
library settings_manager_impl;

import 'dart:async';
import 'package:xos_glasses_sdk/src/models/models.dart';
import '../connection/ble_transport.dart';
import '../command/command_transmitter_impl.dart';
import '../forward/teleprompter_controller.dart';
import 'settings_manager.dart';

class SettingsManagerImpl implements SettingsManager {
  final BleTransport _transport;
  final CommandTransmitterImpl _command;
  late final TeleprompterController _teleprompter;

  DeviceInfo? _currentInfo;
  WiFiStatus? _currentWiFi;
  String? _currentIP;
  SoftAPInfo? _currentSoftAP;

  final _infoController = StreamController<DeviceInfo>.broadcast();
  final _wifiController = StreamController<WiFiStatus>.broadcast();
  final _ipController = StreamController<String?>.broadcast();
  final _softAPController = StreamController<SoftAPInfo?>.broadcast();

  StreamSubscription? _msgSub;

  SettingsManagerImpl(this._transport, this._command) {
    _teleprompter = TeleprompterController(_transport, _command);
    _msgSub = _transport.onMessage.listen(_onMessage);
    _transport.onDeviceInfoChanged.listen((info) {
      _currentInfo = info;
      _infoController.add(info);
    });
    _transport.onWiFiStatusChanged.listen((wifi) {
      _currentWiFi = wifi;
      _wifiController.add(wifi);
      _currentIP = wifi.ip;
      _ipController.add(wifi.ip);
    });
  }

  void _onMessage(Map<String, dynamic> msg) {
    final type = msg['type'];
    if (type == 'softap_info' || type == 'wfd_info') {
      _currentSoftAP = SoftAPInfo(
        ssid: msg['ssid'] as String? ?? '',
        ip: msg['ip'] as String? ?? '',
        port: msg['port'] as int? ?? 0,
        password: msg['password'] as String?,
        expiresIn: msg['expires_in'] as int? ?? 300,
      );
      _softAPController.add(_currentSoftAP);
    } else if (type == 'softap_closed') {
      _currentSoftAP = null;
      _softAPController.add(null);
    }
  }

  // ---- Display ----

  @override
  Future<bool> setBrightness(int level) async {
    final resp = await _command.sendAndWait(
      {'type': 'set_brightness', 'brightness': level},
      'success',
      timeout: const Duration(seconds: 3),
    );
    return resp?['success'] == true;
  }

  @override
  Future<bool> setSleepTimeout(int seconds) async {
    final resp = await _command.sendAndWait(
      {'type': 'set_sleep_timeout', 'timeout': seconds},
      'success',
      timeout: const Duration(seconds: 3),
    );
    return resp?['success'] == true;
  }

  @override
  Future<bool> setDisplayDistance(int centimeters) async {
    final resp = await _command.sendAndWait(
      {'type': 'set_display_distance', 'distance': centimeters},
      'success',
      timeout: const Duration(seconds: 3),
    );
    return resp?['success'] == true;
  }

  @override
  Future<bool> setRgbRatio({required int red, required int green, required int blue}) async {
    final resp = await _command.sendAndWait({
      'type': 'set_rgb_ratio',
      'red': red, 'green': green, 'blue': blue,
    }, 'success', timeout: const Duration(seconds: 3));
    return resp?['success'] == true;
  }

  @override
  Future<bool> setDesktopViewport({required int x, required int y, required int w, required int h}) async {
    final resp = await _command.sendAndWait({
      'type': 'desktop_viewport',
      'x': x, 'y': y, 'w': w, 'h': h,
    }, 'success', timeout: const Duration(seconds: 3));
    return resp?['success'] == true;
  }

  @override
  Future<bool> resetDesktopViewport() async {
    final resp = await _command.sendAndWait(
      {'type': 'reset'}, 'success',
      timeout: const Duration(seconds: 3));
    return resp?['success'] == true;
  }

  @override
  Future<DisplaySettings> getDisplaySettings() async {
    final resp = await _command.sendAndWait(
      {'type': 'get_settings'}, 'settings',
      timeout: const Duration(seconds: 5));
    if (resp != null && resp['success'] != false) {
      return DisplaySettings(
        brightness: resp['brightness'] as int? ?? 50,
        sleepTimeout: resp['timeout'] as int? ?? 30,
        displayDistance: resp['distance'] as int?,
      );
    }
    return const DisplaySettings();
  }

  // ---- Audio ----

  @override
  Future<bool> setVolume(int level) async {
    final resp = await _command.sendAndWait(
      {'type': 'set_volume', 'volume': level},
      'success', timeout: const Duration(seconds: 3));
    return resp?['success'] == true;
  }

  // ---- WiFi ----

  @override
  Future<List<WiFiNetwork>> scanWiFiNetworks() async {
    final resp = await _command.sendAndWait(
      {'type': 'scan_wifi'}, 'networks',
      timeout: const Duration(seconds: 10));
    if (resp != null && resp['networks'] != null) {
      return (resp['networks'] as List).map((n) => WiFiNetwork(
            ssid: n['ssid'] as String? ?? '',
            signalStrength: n['signal'] as int? ?? 0,
            isEncrypted: n['encrypted'] as bool? ?? true,
          )).toList();
    }
    return [];
  }

  @override
  Future<bool> connectWiFi(String ssid, String password) async {
    final resp = await _command.sendAndWait({
      'type': 'connect_wifi',
      'ssid': ssid, 'password': password,
    }, 'success', timeout: const Duration(seconds: 15));
    return resp?['success'] == true;
  }

  @override
  Future<bool> disconnectWiFi() async {
    final resp = await _command.sendAndWait(
      {'type': 'disconnect_wifi'}, 'success',
      timeout: const Duration(seconds: 5));
    return resp?['success'] == true;
  }

  @override
  Future<List<WiFiNetwork>> getSavedWiFiNetworks() async {
    final resp = await _command.sendAndWait(
      {'type': 'get_saved_wifi_networks'}, 'networks',
      timeout: const Duration(seconds: 5));
    if (resp != null && resp['networks'] != null) {
      return (resp['networks'] as List).map((n) => WiFiNetwork(
            ssid: n['ssid'] as String? ?? '',
            signalStrength: n['signal'] as int? ?? 0,
            isEncrypted: n['encrypted'] as bool? ?? true,
          )).toList();
    }
    return [];
  }

  @override
  Future<bool> connectSavedWiFi(String ssid) async {
    final resp = await _command.sendAndWait(
      {'type': 'connect_saved_wifi', 'ssid': ssid}, 'success',
      timeout: const Duration(seconds: 10));
    return resp?['success'] == true;
  }

  @override
  Future<bool> forgetWiFiNetwork(String ssid) async {
    final resp = await _command.sendAndWait(
      {'type': 'forget_wifi_network', 'ssid': ssid}, 'success',
      timeout: const Duration(seconds: 5));
    return resp?['success'] == true;
  }

  // ---- Bluetooth Tethering ----

  @override
  Future<bool> enableBluetoothTethering() async {
    final resp = await _command.sendAndWait(
      {'type': 'bluetooth_tethering_enable'}, 'success',
      timeout: const Duration(seconds: 5));
    return resp?['success'] == true;
  }

  @override
  Future<bool> disableBluetoothTethering() async {
    final resp = await _command.sendAndWait(
      {'type': 'bluetooth_tethering_disable'}, 'success',
      timeout: const Duration(seconds: 5));
    return resp?['success'] == true;
  }

  @override
  Future<bool> isBluetoothTetheringEnabled() async {
    final resp = await _command.sendAndWait(
      {'type': 'get_bluetooth_tethering_status'}, 'tethering',
      timeout: const Duration(seconds: 5));
    return resp?['bluetooth_tethering'] == true;
  }

  // ---- Bluetooth Peripherals ----

  @override
  Future<bool> connectBluetoothAudio(String address) async {
    final resp = await _command.sendAndWait(
      {'type': 'connect_bluetooth_audio', 'address': address}, 'success',
      timeout: const Duration(seconds: 10));
    return resp?['success'] == true;
  }

  @override
  Future<bool> hidKeyBack() => _sendSimpleCommand('hid_key_back');

  @override
  Future<bool> hidKeyHome() => _sendSimpleCommand('hid_key_home');

  @override
  Future<bool> hidKeyEnter() => _sendSimpleCommand('hid_key_enter');

  @override
  Future<bool> hidKeyRecent() => _sendSimpleCommand('hid_key_recent');

  @override
  Future<bool> hidMouseMove({required int x, required int y}) =>
      _sendSimpleCommand('hid_mouse_move', {'x': x, 'y': y});

  @override
  Future<bool> hidMouseClick({String button = 'left'}) =>
      _sendSimpleCommand('hid_mouse_click', {'button': button});

  @override
  Future<List<PairedDevice>> getGlassesBluetoothDevices() async {
    final resp = await _command.sendAndWait(
      {'type': 'get_bluetooth_devices'}, 'devices',
      timeout: const Duration(seconds: 5));
    if (resp != null && resp['devices'] != null) {
      return (resp['devices'] as List).map((d) => PairedDevice(
            deviceId: d['id'] as String? ?? '',
            name: d['name'] as String? ?? '',
          )).toList();
    }
    return [];
  }

  // ---- Device Info ----

  @override
  Future<DeviceInfo> getDeviceInfo() async =>
      _currentInfo ?? DeviceInfo(deviceId: '');

  @override
  Stream<DeviceInfo> get onDeviceInfoChanged => _infoController.stream;

  @override
  DeviceInfo? get currentDeviceInfo => _currentInfo;

  @override
  Future<int> getBatteryLevel() async => _currentInfo?.batteryLevel ?? 0;

  @override
  Future<bool> isCharging() async => _currentInfo?.isCharging ?? false;

  @override
  Future<WiFiStatus> getWiFiStatus() async =>
      _currentWiFi ?? const WiFiStatus();

  @override
  Stream<WiFiStatus> get onWiFiStatusChanged => _wifiController.stream;

  @override
  Future<String?> getDeviceIP() async => _currentIP;

  @override
  Stream<String?> get onDeviceIPChanged => _ipController.stream;

  @override
  Future<SoftAPInfo?> getSoftAPInfo() async => _currentSoftAP;

  @override
  Stream<SoftAPInfo?> get onSoftAPInfoChanged => _softAPController.stream;

  // ---- System ----

  @override
  Future<bool> restartGlassesApp() async {
    final resp = await _command.sendAndWait(
      {'type': 'restart_app'}, 'success',
      timeout: const Duration(seconds: 3));
    return resp?['success'] == true;
  }

  // ---- Teleprompter ----

  @override
  Stream<TeleprompterState> get onTeleprompterSync => _teleprompter.onSync;

  @override
  Stream<TeleprompterScrollInfo> get onTeleprompterScroll => _teleprompter.onScroll;

  // ---- Pairing ----

  @override
  Future<bool> pair(String deviceId) async => true;

  @override
  Future<bool> unpair(String deviceId) async => true;

  @override
  bool get hasPairedDevice => false;

  @override
  PairedDevice? get pairedDevice => null;

  @override
  void notifySystemPairingChanged() {}

  // ---- Helpers ----

  Future<bool> _sendSimpleCommand(String type, [Map<String, dynamic>? extra]) async {
    final cmd = {'type': type, if (extra != null) ...extra};
    final resp = await _command.sendAndWait(cmd, 'success',
        timeout: const Duration(seconds: 3));
    return resp?['success'] == true;
  }

  @override
  void dispose() {
    _msgSub?.cancel();
    _teleprompter.dispose();
    _infoController.close();
    _wifiController.close();
    _ipController.close();
    _softAPController.close();
  }
}
