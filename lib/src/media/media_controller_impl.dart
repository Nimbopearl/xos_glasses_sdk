/// Media Controller implementation (internal).
/// Now with proper response parsing.
library media_controller_impl;

import 'dart:async';
import 'package:xos_glasses_sdk/src/models/models.dart';
import '../connection/ble_transport.dart';
import '../command/command_transmitter_impl.dart';
import 'media_controller.dart';

class MediaControllerImpl implements MediaController {
  final BleTransport _transport;
  final CommandTransmitterImpl _command;

  final _photoController = StreamController<String>.broadcast();
  final _recordingController = StreamController<RecordingStatus>.broadcast();
  StreamSubscription? _msgSub;

  MediaControllerImpl(this._transport, this._command) {
    _msgSub = _transport.onMessage.listen(_onMessage);
    _transport.onRecordingStatusChanged.listen(_recordingController.add);
  }

  void _onMessage(Map<String, dynamic> msg) {
    if (msg['type'] == 'photo_captured') {
      _photoController.add(msg['file_path'] as String? ?? '');
    }
  }

  @override
  Future<String?> capturePhoto() async {
    final resp = await _command.sendAndWait(
      {'type': 'capture_photo'}, 'photo_captured',
      timeout: const Duration(seconds: 10));
    if (resp != null) {
      final path = resp['file_path'] as String?;
      if (path != null) _photoController.add(path);
      return path;
    }
    return null;
  }

  @override
  Future<bool> startRecording() async {
    final resp = await _command.sendAndWait(
      {'type': 'start_recording'}, 'recording_started',
      timeout: const Duration(seconds: 5));
    return resp?['success'] == true || resp?['type'] == 'recording_started';
  }

  @override
  Future<bool> stopRecording() async {
    final resp = await _command.sendAndWait(
      {'type': 'stop_recording'}, 'recording_stopped',
      timeout: const Duration(seconds: 5));
    return resp?['success'] == true || resp?['type'] == 'recording_stopped';
  }

  @override
  Future<RecordingStatus> getRecordingStatus() async {
    final resp = await _command.sendAndWait(
      {'type': 'get_recording_duration'}, 'recording_duration',
      timeout: const Duration(seconds: 5));
    if (resp != null) {
      return RecordingStatus(
        isRecording: resp['is_recording'] == true,
        durationSeconds: resp['duration'] as int? ?? 0,
      );
    }
    return const RecordingStatus();
  }

  @override
  Stream<RecordingStatus> get onRecordingStatusChanged =>
      _recordingController.stream;

  @override
  Future<bool> launchCamera() async {
    final resp = await _command.sendAndWait(
      {'type': 'launch_camera'}, 'success',
      timeout: const Duration(seconds: 5));
    return resp?['success'] == true;
  }

  @override
  Future<bool> closeCamera() async {
    final resp = await _command.sendAndWait(
      {'type': 'release_camera_control'}, 'success',
      timeout: const Duration(seconds: 3));
    return resp?['success'] == true;
  }

  @override
  Future<bool> startMediaCasting({
    required String mediaPath, CastProtocol? protocol,
    bool fullscreen = false, bool soundEnabled = true,
  }) async {
    final resp = await _command.sendAndWait({
      'type': 'start_media_casting',
      'media_path': mediaPath,
      if (protocol != null) 'protocol': protocol.name,
      'fullscreen': fullscreen,
      'sound_enabled': soundEnabled,
    }, 'success', timeout: const Duration(seconds: 10));
    return resp?['success'] == true;
  }

  @override
  Future<bool> startScreenMirroring() async {
    final resp = await _command.sendAndWait(
      {'type': 'start_screen_mirroring'}, 'success',
      timeout: const Duration(seconds: 5));
    return resp?['success'] == true;
  }

  @override
  Future<bool> stopCasting() async {
    final resp = await _command.sendAndWait(
      {'type': 'stop_casting'}, 'success',
      timeout: const Duration(seconds: 5));
    return resp?['success'] == true;
  }

  @override
  Stream<String> get onPhotoCaptured => _photoController.stream;

  @override
  void dispose() {
    _msgSub?.cancel();
    _photoController.close();
    _recordingController.close();
  }
}
