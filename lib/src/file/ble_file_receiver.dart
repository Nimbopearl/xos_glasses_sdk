/// BLE File Receiver (internal).
///
/// Handles receiving chunked files from glasses over BLE.
/// Manages chunk assembly, progress tracking, and file saving.
library ble_file_receiver;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';


import 'package:xos_glasses_sdk/src/models/models.dart';

/// Single file receive session
class _ReceiveSession {
  final String fileId;
  final String fileName;
  final int fileSize;
  final int totalChunks;
  final List<Uint8List?> chunks; // indexed by chunk_index
  int receivedChunks = 0;
  final DateTime startTime = DateTime.now();

  _ReceiveSession({
    required this.fileId,
    required this.fileName,
    required this.fileSize,
    required this.totalChunks,
  }) : chunks = List.filled(totalChunks + 1, null);

  double get progress =>
      totalChunks > 0 ? receivedChunks / (totalChunks + 1) : 0.0;

  bool get isComplete => receivedChunks == totalChunks + 1;

  void addChunk(int index, Uint8List data) {
    if (index >= 0 && index < chunks.length && chunks[index] == null) {
      chunks[index] = data;
      receivedChunks++;
    }
  }
}

class BleFileReceiver {
  final void Function(String fileId, FileTransferTask task) onTaskUpdated;

  final Map<String, _ReceiveSession> _sessions = {};
  final Map<String, FileTransferTask> _tasks = {};
  static const Duration _sessionTimeout = Duration(seconds: 60);

  BleFileReceiver({
    required this.onTaskUpdated,
  });

  /// Handle file_transfer_info message — start a new receive session
  bool handleTransferInfo(Map<String, dynamic> msg) {
    final fileId = msg['file_id'] as String?;
    final fileName = msg['file_name'] as String?;
    final fileSize = msg['file_size'] as int?;
    final totalChunks = msg['total_chunks'] as int?;

    if (fileId == null || fileName == null || fileSize == null || totalChunks == null) {
      return false;
    }

    // Cancel any existing session for this file
    _sessions.remove(fileId);

    final session = _ReceiveSession(
      fileId: fileId,
      fileName: fileName,
      fileSize: fileSize,
      totalChunks: totalChunks,
    );
    _sessions[fileId] = session;

    _updateTask(fileId, TransferPhase.transferring, progress: 0, totalBytes: fileSize);
    return true;
  }

  /// Handle file_chunk message — store one chunk
  int? handleChunk(Map<String, dynamic> msg) {
    final fileId = msg['file_id'] as String?;
    final chunkIndex = msg['chunk_index'] as int?;
    final dataStr = msg['data'] as String?;

    if (fileId == null || chunkIndex == null || dataStr == null) return null;

    final session = _sessions[fileId];
    if (session == null) return null; // no session — needs transfer_info first

    try {
      final data = base64Decode(dataStr);
      session.addChunk(chunkIndex, Uint8List.fromList(data));

      _updateTask(fileId, TransferPhase.transferring,
          progress: session.progress, transferredBytes: _estimateBytes(session));

      return chunkIndex; // caller should ack this chunk
    } catch (_) {
      return null;
    }
  }

  /// Handle file_transfer_complete — save file and confirm
  Future<String?> handleTransferComplete(Map<String, dynamic> msg) async {
    final fileId = msg['file_id'] as String?;
    final success = msg['success'] as bool?;

    if (fileId == null) return null;

    final session = _sessions.remove(fileId);
    if (session == null) return null;

    if (success != true || !session.isComplete) {
      _updateTask(fileId, TransferPhase.failed,
          errorMessage: 'Transfer incomplete: ${session.receivedChunks}/${session.totalChunks + 1} chunks');
      return null;
    }

    // Assemble all chunks into full file
    try {
      final fullData = BytesBuilder();
      for (final chunk in session.chunks) {
        if (chunk != null) fullData.add(chunk);
      }

      // Save to downloads directory
      final dir = await getApplicationDocumentsDirectory();
      final xferDir = Directory('${dir.path}/xos_transfers');
      if (!await xferDir.exists()) await xferDir.create(recursive: true);

      final file = File('${xferDir.path}/${session.fileName}');
      await file.writeAsBytes(fullData.toBytes());

      // Verify size
      final actualSize = await file.length();
      if (actualSize != session.fileSize) {
        _updateTask(fileId, TransferPhase.failed,
            errorMessage: 'Size mismatch: expected ${session.fileSize}, got $actualSize');
        return null;
      }

      final filePath = file.path;
      _updateTask(fileId, TransferPhase.completed,
          progress: 1.0, transferredBytes: actualSize);
      return filePath;
    } catch (e) {
      _updateTask(fileId, TransferPhase.failed, errorMessage: 'Save error: $e');
      return null;
    }
  }

  void _updateTask(String fileId, TransferPhase phase, {
    double? progress,
    int? transferredBytes,
    int? totalBytes,
    String? errorMessage,
  }) {
    final task = _tasks[fileId] ?? FileTransferTask(
          id: fileId, direction: TransferDirection.download,
          fileIds: [fileId]);
    final updated = FileTransferTask(
      id: task.id,
      direction: task.direction,
      phase: phase,
      progress: progress ?? task.progress,
      transferredBytes: transferredBytes ?? task.transferredBytes,
      totalBytes: totalBytes ?? task.totalBytes,
      fileIds: task.fileIds,
      errorMessage: errorMessage,
    );
    _tasks[fileId] = updated;
    onTaskUpdated(fileId, updated);
  }

  int _estimateBytes(_ReceiveSession session) {
    return (session.receivedChunks * (session.totalChunks > 0
        ? session.fileSize / (session.totalChunks + 1)
        : 0)).round();
  }

  /// Get active task by fileId
  FileTransferTask? getTask(String fileId) => _tasks[fileId];

  /// Clean up stale sessions
  void cleanup() {
    final now = DateTime.now();
    _sessions.removeWhere((id, session) {
      if (now.difference(session.startTime) > _sessionTimeout) {
        _updateTask(id, TransferPhase.failed, errorMessage: 'Session timeout');
        return true;
      }
      return false;
    });
  }

  void dispose() {
    _sessions.clear();
    _tasks.clear();
  }
}
