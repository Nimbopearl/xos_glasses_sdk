/// Media Controller (internal)
///
/// Camera capture, video recording, media casting, and screen mirroring.
library media_controller;

import 'package:xos_glasses_sdk/src/models/models.dart';

/// Internal media control interface.
abstract class MediaController {
  /// Capture a photo. Returns the file path on device.
  Future<String?> capturePhoto();

  /// Start video recording.
  Future<bool> startRecording();

  /// Stop video recording.
  Future<bool> stopRecording();

  /// Get recording status.
  Future<RecordingStatus> getRecordingStatus();

  /// Stream of recording status changes.
  Stream<RecordingStatus> get onRecordingStatusChanged;

  /// Launch camera preview.
  Future<bool> launchCamera();

  /// Release camera control.
  Future<bool> closeCamera();

  /// Cast media to glasses display.
  Future<bool> startMediaCasting({
    required String mediaPath,
    CastProtocol? protocol,
    bool fullscreen = false,
    bool soundEnabled = true,
  });

  /// Start screen mirroring.
  Future<bool> startScreenMirroring();

  /// Stop casting/mirroring.
  Future<bool> stopCasting();

  /// Stream of photo capture events.
  Stream<String> get onPhotoCaptured;

  /// Release resources.
  void dispose();
}
