/// File Transfer Channel implementation (internal).
library file_transfer_impl;

import 'dart:async';
import 'package:xos_glasses_sdk/src/models/models.dart';
import '../connection/ble_transport.dart';
import '../command/command_transmitter_impl.dart';
import 'file_transfer.dart';
import 'ble_file_receiver.dart';
import 'wifi_file_downloader.dart';
import '../forward/teleprompter_controller.dart';

class FileTransferChannelImpl implements FileTransferChannel {
  final BleTransport _transport;
  final CommandTransmitterImpl _command;
  late final BleFileReceiver _bleReceiver;
  late final WifiFileDownloader _wifiDownloader;
  late final TeleprompterController _teleprompter;

  final _fileListController = StreamController<List<GlassesFile>>.broadcast();
  final _fileCountController = StreamController<int>.broadcast();
  final _transferController = StreamController<FileTransferTask>.broadcast();
  final _tasks = <String, FileTransferTask>{};
  StreamSubscription? _msgSub;

  FileTransferChannelImpl(this._transport, this._command) {
    _bleReceiver = BleFileReceiver(
      onTaskUpdated: (fileId, task) {
        _tasks[fileId] = task;
        _transferController.add(task);
      },
    );
    _wifiDownloader = WifiFileDownloader(
      onProgress: (fileId, progress) {
        final task = _tasks[fileId];
        if (task != null) {
          final updated = FileTransferTask(
            id: task.id, direction: task.direction,
            phase: TransferPhase.transferring, progress: progress,
            fileIds: task.fileIds, totalBytes: task.totalBytes,
            transferredBytes: (task.totalBytes * progress).round(),
          );
          _tasks[fileId] = updated;
          _transferController.add(updated);
        }
      },
    );
    _teleprompter = TeleprompterController(_transport, _command);
    _msgSub = _transport.onMessage.listen(_onMessage);
  }

  void _onMessage(Map<String, dynamic> msg) {
    final type = msg['type'];

    if (type == 'file_list_response') {
      final files = (msg['files'] as List?)
          ?.map((f) => GlassesFile.fromMap(f as Map<String, dynamic>))
          .toList() ?? [];
      _fileListController.add(files);
      return;
    }

    if (type == 'file_update') {
      final count = msg['file_count'] as int?;
      if (count != null) _fileCountController.add(count);
      return;
    }

    if (type == 'file_transfer_info') {
      final accepted = _bleReceiver.handleTransferInfo(msg);
      _sendBleTransferAck(msg['file_id'] as String? ?? '', accepted: accepted);
      return;
    }

    if (type == 'file_chunk') {
      final chunkIndex = _bleReceiver.handleChunk(msg);
      if (chunkIndex != null) _sendChunkAck(chunkIndex);
      return;
    }

    if (type == 'file_transfer_complete') {
      _handleTransferComplete(msg);
      return;
    }
  }

  void _sendBleTransferAck(String fileId, {required bool accepted}) {
    _transport.sendCommand({'type': 'ble_transfer_ack', 'accepted': accepted},
        useShortProtocol: true);
  }

  void _sendChunkAck(int chunkIndex) {
    _transport.sendCommand(
        {'type': 'ble_chunk_ack', 'chunk_index': chunkIndex},
        useShortProtocol: true);
  }

  Future<void> _handleTransferComplete(Map<String, dynamic> msg) async {
    final fileId = msg['file_id'] as String? ?? '';
    final path = await _bleReceiver.handleTransferComplete(msg);

    if (path != null) {
      _transport.sendCommand({
        'type': 'transfer_complete',
        'received_files': [fileId],
      }, useShortProtocol: true);

      final task = _tasks[fileId];
      if (task != null) {
        final completed = FileTransferTask(
          id: task.id, direction: task.direction,
          phase: TransferPhase.completed, progress: 1.0,
          transferredBytes: task.totalBytes, totalBytes: task.totalBytes,
          fileIds: task.fileIds,
        );
        _tasks[fileId] = completed;
        _transferController.add(completed);
      }
    }
  }

  Future<SoftAPInfo?> _getSoftAPInfo() async {
    final resp = await _command.sendAndWait(
      {'type': 'get_wfd_info'}, 'wfd_info',
      timeout: const Duration(seconds: 5));
    if (resp != null && resp['ssid'] != null) {
      return SoftAPInfo(
        ssid: resp['ssid'] as String? ?? '',
        ip: resp['ip'] as String? ?? '',
        port: resp['port'] as int? ?? 8080,
        password: resp['password'] as String?,
      );
    }
    return null;
  }

  void _updateTaskPhase(String taskId, TransferPhase phase) {
    final task = _tasks[taskId];
    if (task != null) {
      _tasks[taskId] = FileTransferTask(
        id: task.id, direction: task.direction,
        phase: phase, fileIds: task.fileIds,
      );
      _transferController.add(_tasks[taskId]!);
    }
  }

  // ============================================================
  // Public API
  // ============================================================

  @override
  Future<void> requestFileList() async {
    await _command.sendAndWait(
      {'type': 'request_file_list'}, 'file_list_response',
      timeout: const Duration(seconds: 10));
  }

  @override
  Future<int> requestFileCount() async {
    final resp = await _command.sendAndWait(
      {'type': 'request_file_count'}, 'count',
      timeout: const Duration(seconds: 5));
    if (resp != null) {
      final count = resp['count'] as int? ?? resp['file_count'] as int? ?? 0;
      _fileCountController.add(count);
      return count;
    }
    return 0;
  }

  @override
  Future<FileTransferTask> startDownload({required List<String> fileIds}) async {
    final taskId = DateTime.now().millisecondsSinceEpoch.toString();
    final task = FileTransferTask(
      id: taskId, direction: TransferDirection.download,
      fileIds: fileIds, phase: TransferPhase.pending,
    );
    _tasks[taskId] = task;
    _transferController.add(task);

    // Try WiFi Direct first for large files
    final softAP = await _getSoftAPInfo();
    if (softAP != null && softAP.ip.isNotEmpty) {
      _updateTaskPhase(taskId, TransferPhase.connecting);

      final savedPaths = await _wifiDownloader.downloadFiles(
        fileIds: fileIds,
        fileNames: fileIds,
        ip: softAP.ip,
        port: softAP.port,
      );

      if (savedPaths.isNotEmpty) {
        await _command.sendAndWait({
          'type': 'transfer_complete', 'received_files': fileIds,
        }, 'success', timeout: const Duration(seconds: 5));

        final completed = FileTransferTask(
          id: taskId, direction: TransferDirection.download,
          phase: TransferPhase.completed, progress: 1.0,
          fileIds: fileIds,
        );
        _tasks[taskId] = completed;
        _transferController.add(completed);
        return completed;
      }
    }

    // Fallback to BLE chunked transfer
    final resp = await _command.sendAndWait({
      'type': 'request_transfer', 'file_ids': fileIds,
    }, 'file_transfer_info', timeout: const Duration(seconds: 10));

    if (resp != null && resp['success'] != false) {
      final updated = FileTransferTask(
        id: taskId, direction: TransferDirection.download,
        fileIds: fileIds, phase: TransferPhase.transferring,
        totalBytes: resp['file_size'] as int? ?? 0,
      );
      _tasks[taskId] = updated;
      _transferController.add(updated);
      return updated;
    }
    return task;
  }

  @override
  Future<FileTransferTask> startUpload(String localFilePath) async {
    final taskId = DateTime.now().millisecondsSinceEpoch.toString();
    final task = FileTransferTask(
      id: taskId, direction: TransferDirection.upload,
      fileIds: [localFilePath], phase: TransferPhase.pending,
    );
    _tasks[taskId] = task;
    _transferController.add(task);
    return task;
  }

  @override
  Future<bool> sendTeleprompterFile(String localFilePath) async {
    return _teleprompter.sendFile(localFilePath);
  }

  @override
  Future<bool> cancelTransfer(String taskId) async {
    final task = _tasks[taskId];
    if (task != null) {
      _tasks.remove(taskId);
      _transferController.add(FileTransferTask(
        id: task.id, direction: task.direction,
        phase: TransferPhase.failed, errorMessage: 'Cancelled'));
    }
    return true;
  }

  @override
  List<FileTransferTask> get activeTransfers =>
      _tasks.values.where((t) =>
          t.phase != TransferPhase.completed &&
          t.phase != TransferPhase.failed).toList();

  @override
  Stream<List<GlassesFile>> get onFileList => _fileListController.stream;

  @override
  Stream<int> get onFileCount => _fileCountController.stream;

  @override
  Stream<FileTransferTask> get onTransferUpdated => _transferController.stream;

  @override
  void dispose() {
    _msgSub?.cancel();
    _bleReceiver.dispose();
    _wifiDownloader.dispose();
    _teleprompter.dispose();
    _fileListController.close();
    _fileCountController.close();
    _transferController.close();
  }
}
