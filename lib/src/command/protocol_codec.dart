/// BLE Protocol Codec (internal).
///
/// Handles short protocol encoding/decoding to reduce BLE payload size.
/// Maps long command type names to short abbreviations and vice versa.
library protocol_codec;

/// Internal protocol codec — do not use directly.
class ProtocolCodec {
  /// Command type abbreviations
  static const Map<String, String> _typeMap = {
    'ping': 'p', 'pong': 'o', 'connected': 'conn',
    'connected_ack': 'cack', 'handshake': 'hs', 'handshake_response': 'hsr',
    'start_recording': 'rec_s', 'stop_recording': 'rec_e',
    'capture_photo': 'photo', 'launch_camera': 'cam',
    'release_camera_control': 'rcc', 'get_recording_duration': 'rdur',
    'list_files': 'ls', 'request_file': 'get',
    'request_file_list': 'fl', 'request_file_count': 'fc',
    'request_transfer': 'xfer', 'transfer_complete': 'done',
    'ble_transfer': 'blt', 'ble_transfer_ack': 'bta', 'ble_chunk_ack': 'bca',
    'file_list_response': 'flr', 'file_transfer_info': 'fti',
    'file_chunk': 'fcnk', 'file_transfer_complete': 'ftc',
    'file_transfer_cancelled': 'ftx', 'file_update': 'fupd',
    'scan_wifi': 'wscan', 'connect_wifi': 'wcon', 'get_wifi_status': 'wst',
    'enable_wifi': 'ew', 'disable_wifi': 'dw', 'disconnect_wifi': 'dconw',
    'get_saved_wifi_networks': 'gswn', 'connect_saved_wifi': 'csw',
    'forget_wifi_network': 'fwn',
    'get_settings': 'gst', 'set_volume': 'svol',
    'set_brightness': 'sbrt', 'set_sleep_timeout': 'sst',
    'set_display_distance': 'sdd', 'set_rgb_ratio': 'srgb',
    'desktop_viewport': 'dvp', 'reset': 'rst', 'quickcenter_viewport': 'qcvp',
    'teleprompter': 'tp', 'teleprompter_enter': 'tpe',
    'teleprompter_control': 'tpc', 'teleprompter_config': 'tpconf',
    'teleprompter_sync_request': 'tpsync', 'teleprompter_file': 'tpf',
    'teleprompter_file_chunk': 'tpfc', 'teleprompter_file_complete': 'tpfcp',
    'teleprompter_scroll': 'tpsc', 'teleprompter_page': 'tpp',
    'teleprompter_highlight': 'tphl', 'teleprompter_sync': 'tpsyn',
    'teleprompter_line_info': 'tpli', 'teleprompter_received': 'tprcv',
    'notification': 'ntf', 'notification_settings': 'ntfset',
    'navigation_start': 'navs', 'navigation_end': 'nave',
    'navigation_display_mode': 'navm', 'gps_data': 'gps',
    'start_translation': 'trs', 'stop_translation': 'tre',
    'update_translation_style': 'trsty', 'get_translation_status': 'trst',
    'start_media_casting': 'cast', 'start_screen_mirroring': 'mirror',
    'stop_casting': 'scast',
    'softap_info': 'sap', 'softap_closed': 'sac',
    'recording_started': 'recs', 'recording_stopped': 'rece',
    'photo_captured': 'photoc', 'recording_state': 'recst',
    'error': 'err', 'pos': 'pos', 'li': 'li', 'line_info': 'li',
    'restart_ble_service': 'rbs', 'restart_app': 'rapp',
    'get_ai_config': 'gaic', 'sync_ai_config': 'saic',
    'sync_voice_ai': 'svai', 'sync_vision_ai': 'sviai',
    'sync_voice_wake': 'svw', 'sync_custom_commands': 'scc',
    'quick_center_config': 'qccfg',
    'get_bluetooth_devices': 'gbtd', 'scan_bluetooth_devices': 'sbtd',
    'connect_bluetooth_audio': 'cba', 'bluetooth_audio_pair': 'bap',
    'bluetooth_hid_pair': 'bhp',
    'bluetooth_tethering_enable': 'bte', 'bluetooth_tethering_disable': 'btd',
    'get_bluetooth_tethering_status': 'gbts',
    'hid_key_back': 'hkb', 'hid_key_home': 'hkh',
    'hid_key_enter': 'hke', 'hid_key_recent': 'hkr',
    'hid_mouse_move': 'hmm', 'hid_mouse_click': 'hmc',
    'install_app': 'iapp', 'sync_reminders': 'srem',
    'get_wfd_info': 'gwfd', 'wfd_info': 'wfd',
    'wfd_info_response': 'wfdr',
    'set_transform': 'str', 'display_settings': 'ds',
    'get_status': 'gstt',
    'chunk': 'c', 'done': 'd', 'cancel': 'x',
  };

  /// Field name abbreviations
  static const Map<String, String> _fieldMap = {
    'type': 't', 'action': 'a', 'success': 's', 'message': 'm',
    'text': 'txt', 'title': 'ti', 'content': 'c', 'app': 'ap',
    'appName': 'an', 'packageName': 'pn', 'file_path': 'fp',
    'file_size': 'fs', 'file_name': 'fn', 'file_id': 'fid',
    'chunk_index': 'ci', 'total_chunks': 'tc', 'timestamp': 'ts',
    'lat': 'la', 'lng': 'ln', 'accuracy': 'ac', 'speed': 'sp',
    'bearing': 'br', 'fontSize': 'fsz', 'currentLine': 'cl',
    'totalLines': 'tl', 'charPosition': 'cp', 'totalChars': 'tch',
    'isPlaying': 'ip', 'ssid': 'ss', 'password': 'pw', 'ip': 'ip',
    'wifi_ip': 'wip', 'wifi_ssid': 'ws', 'wifi_connected': 'wc',
    'is_hotspot': 'hs', 'battery_level': 'bl', 'is_charging': 'bc',
    'bluetooth_tethering': 'bt', 'port': 'pt', 'device_id': 'did',
    'count': 'cnt', 'files': 'fls', 'data': 'd', 'length': 'l',
    'error': 'e', 'code': 'cd', 'md5': 'md', 'created_at': 'ca',
    'received_files': 'rf', 'expires_in': 'ex', 'start_chunk': 'sc',
    'accepted': 'acc', 'size': 'sz', 'isFinal': 'if',
    'source_lang': 'sl', 'target_lang': 'tgl',
    'source_text': 'stxt', 'target_text': 'ttxt',
    'source_color': 'scol', 'target_color': 'tcol',
    'source_font_size': 'sfs', 'target_font_size': 'tfs',
    'media_path': 'mp', 'protocol': 'prot',
    'fullscreen': 'fs', 'sound_enabled': 'snd',
    'lineStartPositions': 'lsp', 'device_model': 'dm',
    'firmware_version': 'fv', 'app_version': 'av',
    'file_count': 'fc', 'video_count': 'vc', 'photo_count': 'pc',
    'is_recording': 'ir', 'duration': 'dur',
    'brightness': 'br', 'timeout': 'to', 'distance': 'dis',
    'red': 'r', 'green': 'g', 'blue': 'b',
    'x': 'x', 'y': 'y', 'w': 'w', 'h': 'h',
    'signal': 'sig', 'encrypted': 'enc', 'networks': 'nets',
    'commands': 'cmds', 'trigger_words': 'tws',
    'voice_ai': 'vai', 'visual_ai': 'viai', 'voice_wake': 'vw',
    'is_active': 'ia',
    'repeat_type': 'rt',
  };

  /// Convert command to short protocol format
  static Map<String, dynamic> toShortProtocol(Map<String, dynamic> command) {
    final result = <String, dynamic>{};
    for (final entry in command.entries) {
      final shortKey = _fieldMap[entry.key] ?? entry.key;
      final value = entry.value;

      if (entry.key == 'type' && value is String) {
        result[shortKey] = _typeMap[value] ?? value;
      } else if (value is Map<String, dynamic>) {
        result[shortKey] = toShortProtocol(value);
      } else if (value is List) {
        result[shortKey] = value.map((item) {
          if (item is Map<String, dynamic>) return toShortProtocol(item);
          return item;
        }).toList();
      } else {
        result[shortKey] = value;
      }
    }
    return result;
  }

  /// Convert short protocol back to long format
  static Map<String, dynamic> fromShortProtocol(Map<String, dynamic> command) {
    final result = <String, dynamic>{};
    final reverseFieldMap = Map.fromEntries(
        _fieldMap.entries.map((e) => MapEntry(e.value, e.key)));
    final reverseTypeMap = Map.fromEntries(
        _typeMap.entries.map((e) => MapEntry(e.value, e.key)));

    for (final entry in command.entries) {
      final longKey = reverseFieldMap[entry.key] ?? entry.key;
      final value = entry.value;

      if (entry.key == 't' && value is String) {
        result[longKey] = reverseTypeMap[value] ?? value;
      } else if (value is Map<String, dynamic>) {
        result[longKey] = fromShortProtocol(value);
      } else if (value is List) {
        result[longKey] = value.map((item) {
          if (item is Map<String, dynamic>) return fromShortProtocol(item);
          return item;
        }).toList();
      } else {
        result[longKey] = value;
      }
    }
    return result;
  }
}
