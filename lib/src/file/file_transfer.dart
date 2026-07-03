/// File Transfer Channel (internal)
///
/// Manages file transfers between phone and glasses.
/// Automatically selects BLE (small files) or WiFi Direct (large files).
library file_transfer;

import 'package:xos_glasses_sdk/src/models/models.dart';

/// Internal file transfer interface.
abstract class FileTransferChannel {
  /// Request file list from device.
  Future<void> requestFileList();

  /// Request file count from device.
  Future<int> requestFileCount();

  /// Start downloading files from device.
  ///
  /// Returns a task ID for progress tracking.
  Future<FileTransferTask> startDownload({required List<String> fileIds});

  /// Start uploading a file to device.
  ///
  /// Returns a task ID for progress tracking.
  Future<FileTransferTask> startUpload(String localFilePath);

  /// Send a teleprompter script file to device.
  Future<bool> sendTeleprompterFile(String localFilePath);

  /// Cancel an active transfer.
  Future<bool> cancelTransfer(String taskId);

  /// Active transfer tasks.
  List<FileTransferTask> get activeTransfers;

  /// Stream of file list responses.
  Stream<List<GlassesFile>> get onFileList;

  /// Stream of file count responses.
  Stream<int> get onFileCount;

  /// Stream of transfer task updates.
  Stream<FileTransferTask> get onTransferUpdated;

  /// Release resources.
  void dispose();
}
