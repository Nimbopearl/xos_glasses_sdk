/// Teleprompter Controller (internal).
///
/// Handles teleprompter synchronization:
/// - Script file upload (chunked) to glasses
/// - Scroll/line/page/highlight sync events from glasses
/// - Control commands (play, pause, scroll, config)
library teleprompter_controller;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:xos_glasses_sdk/src/models/models.dart';
import '../connection/ble_transport.dart';
import '../command/command_transmitter_impl.dart';

class TeleprompterController {
  final BleTransport _transport;
  final CommandTransmitterImpl _command;

  final _syncController = StreamController<TeleprompterState>.broadcast();
  final _scrollController = StreamController<TeleprompterScrollInfo>.broadcast();
  final _lineInfoController = StreamController<Map<String, dynamic>>.broadcast();
  final _pageController = StreamController<Map<String, dynamic>>.broadcast();
  final _highlightController = StreamController<Map<String, dynamic>>.broadcast();
  final _receivedController = StreamController<bool>.broadcast();

  StreamSubscription? _msgSub;
  bool _isUploading = false;

  TeleprompterController(this._transport, this._command) {
    _msgSub = _transport.onMessage.listen(_onMessage);
  }

  void _onMessage(Map<String, dynamic> msg) {
    final type = msg['type'];

    switch (type) {
      case 'teleprompter_sync':
        _syncController.add(TeleprompterState(
          currentLine: msg['currentLine'] as int? ?? 0,
          totalLines: msg['totalLines'] as int? ?? 0,
          isPlaying: msg['isPlaying'] as bool? ?? false,
          charPosition: msg['charPosition'] as int?,
        ));
        break;
      case 'teleprompter_scroll':
        _scrollController.add(TeleprompterScrollInfo(
          scrollPosition: msg['position'] as int? ?? msg['scrollPosition'] as int? ?? 0,
        ));
        break;
      case 'teleprompter_line_info':
      case 'line_info':
      case 'li':
        _lineInfoController.add(msg);
        break;
      case 'teleprompter_page':
      case 'tpp':
        _pageController.add(msg);
        break;
      case 'teleprompter_highlight':
      case 'tphl':
        _highlightController.add(msg);
        break;
      case 'teleprompter_received':
      case 'tprcv':
        _receivedController.add(msg['success'] == true);
        break;
    }
  }

  // ============================================================
  // Script Upload
  // ============================================================

  /// Send a teleprompter script text directly
  Future<bool> sendText(String script) async {
    final resp = await _command.sendAndWait({
      'type': 'teleprompter',
      'text': script,
    }, 'teleprompter_received', timeout: const Duration(seconds: 10));
    return resp?['type'] == 'teleprompter_received' || resp?['success'] == true;
  }

  /// Upload a script file to glasses via BLE chunks
  Future<bool> sendFile(String filePath) async {
    if (_isUploading) return false;
    _isUploading = true;

    try {
      final file = File(filePath);
      if (!await file.exists()) return false;

      final fileData = await file.readAsBytes();
      final fileName = filePath.split('/').last;

      // Step 1: Announce file transfer
      await _command.sendAndWait({
        'type': 'teleprompter_file',
        'file_name': fileName,
        'file_size': fileData.length,
      }, 'success', timeout: const Duration(seconds: 5));

      // Step 2: Send chunks using BleTransport's chunked mechanism
      // We wrap the raw data as a teleprompter_file_chunk command
      const chunkSize = 400; // conservative BLE-safe size
      int offset = 0;
      int chunkIndex = 0;
      final totalChunks = (fileData.length / chunkSize).ceil();

      while (offset < fileData.length) {
        int end = offset + chunkSize;
        if (end > fileData.length) end = fileData.length;

        // Ensure UTF-8 safe boundary
        while (end < fileData.length && end > offset) {
          if ((fileData[end] & 0xC0) == 0x80) { end--; }
          else { break; }
        }

        final chunk = fileData.sublist(offset, end);
        final base64Chunk = base64Encode(chunk);

        final sent = await _command.sendAndWait({
          'type': 'teleprompter_file_chunk',
          'file_name': fileName,
          'chunk_index': chunkIndex,
          'total_chunks': totalChunks,
          'data': base64Chunk,
        }, 'success', timeout: const Duration(seconds: 10));

        if (sent == null || sent['success'] != true) {
          // Retry this chunk
          final retry = await _command.sendAndWait({
            'type': 'teleprompter_file_chunk',
            'file_name': fileName,
            'chunk_index': chunkIndex,
            'total_chunks': totalChunks,
            'data': base64Chunk,
          }, 'success', timeout: const Duration(seconds: 10));

          if (retry == null || retry['success'] != true) {
            return false;
          }
        }

        offset = end;
        chunkIndex++;
      }

      // Step 3: Signal file complete
      final complete = await _command.sendAndWait({
        'type': 'teleprompter_file_complete',
        'file_name': fileName,
        'total_chunks': totalChunks,
      }, 'teleprompter_received', timeout: const Duration(seconds: 10));

      return complete?['type'] == 'teleprompter_received' || complete?['success'] == true;
    } catch (e) {
      return false;
    } finally {
      _isUploading = false;
    }
  }

  // ============================================================
  // Control Commands
  // ============================================================

  /// Enter teleprompter mode
  Future<bool> enter() async {
    final resp = await _command.sendAndWait(
      {'type': 'teleprompter_enter'}, 'success',
      timeout: const Duration(seconds: 3));
    return resp?['success'] == true;
  }

  /// Send control command: play, pause, or scroll
  Future<bool> control({
    String? action,       // 'play', 'pause', 'stop'
    int? scrollTo,        // scroll to specific position
    double? speed,        // scroll speed
  }) async {
    final cmd = <String, dynamic>{'type': 'teleprompter_control'};
    if (action != null) cmd['action'] = action;
    if (scrollTo != null) cmd['position'] = scrollTo;
    if (speed != null) cmd['speed'] = speed;

    final resp = await _command.sendAndWait(cmd, 'success',
        timeout: const Duration(seconds: 3));
    return resp?['success'] == true;
  }

  /// Configure teleprompter display
  Future<bool> configure({
    int? fontSize,
    double? speed,
    String? color,
    String? backgroundColor,
  }) async {
    final cmd = <String, dynamic>{'type': 'teleprompter_config'};
    if (fontSize != null) cmd['fontSize'] = fontSize;
    if (speed != null) cmd['speed'] = speed;
    if (color != null) cmd['color'] = color;
    if (backgroundColor != null) cmd['backgroundColor'] = backgroundColor;

    final resp = await _command.sendAndWait(cmd, 'success',
        timeout: const Duration(seconds: 3));
    return resp?['success'] == true;
  }

  /// Request sync from glasses
  Future<bool> requestSync() async {
    final resp = await _command.sendAndWait(
      {'type': 'teleprompter_sync_request'}, 'teleprompter_sync',
      timeout: const Duration(seconds: 5));
    return resp?['success'] == true || resp?['type'] == 'teleprompter_sync';
  }

  // ============================================================
  // Event Streams
  // ============================================================

  /// Teleprompter sync state (currentLine, totalLines, isPlaying, charPosition)
  Stream<TeleprompterState> get onSync => _syncController.stream;

  /// Scroll position changes
  Stream<TeleprompterScrollInfo> get onScroll => _scrollController.stream;

  /// Detailed line position information
  Stream<Map<String, dynamic>> get onLineInfo => _lineInfoController.stream;

  /// Page changes
  Stream<Map<String, dynamic>> get onPage => _pageController.stream;

  /// Highlighted line changes
  Stream<Map<String, dynamic>> get onHighlight => _highlightController.stream;

  /// Script received acknowledgment
  Stream<bool> get onReceived => _receivedController.stream;

  // ============================================================
  // Cleanup
  // ============================================================

  void dispose() {
    _msgSub?.cancel();
    _syncController.close();
    _scrollController.close();
    _lineInfoController.close();
    _pageController.close();
    _highlightController.close();
    _receivedController.close();
  }
}
