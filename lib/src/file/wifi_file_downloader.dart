/// WiFi Direct File Downloader (internal).
///
/// Downloads large files from glasses over WiFi Direct / SoftAP HTTP.
/// Used when files are too large for BLE transfer.
library wifi_file_downloader;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

import 'package:xos_glasses_sdk/src/models/models.dart';

class WifiFileDownloader {
  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 120),
  ));

  final void Function(String fileId, double progress) onProgress;

  WifiFileDownloader({required this.onProgress});

  /// Download a single file from glasses' HTTP server
  Future<String?> downloadFile({
    required String fileId,
    required String fileName,
    required String ip,
    required int port,
    int? fileSize,
  }) async {
    try {
      final url = 'http://$ip:$port/files/$fileId';
      final dir = await getApplicationDocumentsDirectory();
      final xferDir = Directory('${dir.path}/xos_transfers');
      if (!await xferDir.exists()) await xferDir.create(recursive: true);

      final savePath = '${xferDir.path}/$fileName';

      await _dio.download(
        url,
        savePath,
        onReceiveProgress: (received, total) {
          final progress = total > 0 ? received / total : 0.0;
          onProgress(fileId, progress);
        },
      );

      // Verify file exists and has content
      final file = File(savePath);
      if (await file.exists() && await file.length() > 0) {
        return savePath;
      }

      return null;
    } on DioException catch (e) {
      print('[WifiDownloader] Download failed: ${e.message}');
      return null;
    }
  }

  /// Download multiple files sequentially
  Future<List<String>> downloadFiles({
    required List<String> fileIds,
    required List<String> fileNames,
    required String ip,
    required int port,
  }) async {
    final results = <String>[];
    for (int i = 0; i < fileIds.length; i++) {
      final path = await downloadFile(
        fileId: fileIds[i],
        fileName: fileNames[i],
        ip: ip,
        port: port,
      );
      if (path != null) results.add(path);
    }
    return results;
  }

  void dispose() {
    _dio.close();
  }
}
