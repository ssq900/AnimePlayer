import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:file_saver/file_saver.dart';
import 'package:permission_handler/permission_handler.dart';

class GalleryExportService {
  Future<bool> saveVideo({
    required String filePath,
    required String name,
    required String extension,
    String album = 'AnimePlayer',
  }) async {
    final file = File(filePath);
    if (!await file.exists() || await file.length() == 0) return false;

    if (Platform.isAndroid) {
      final android = await DeviceInfoPlugin().androidInfo;
      if (android.version.sdkInt <= 28) {
        final permission = await Permission.storage.request();
        if (!permission.isGranted) return false;
      }
    }

    final ext = extension.toLowerCase();
    const mimeTypes = {
      'mkv': 'video/x-matroska',
      'webm': 'video/webm',
      'mov': 'video/quicktime',
      'avi': 'video/x-msvideo',
      '3gp': 'video/3gpp',
      'm4v': 'video/x-m4v',
    };
    final customMime = mimeTypes[ext];
    if (ext != 'mp4' && customMime == null) return false;

    await FileSaver.instance.saveToGallery(
      name: name,
      filePath: filePath,
      fileExtension: ext,
      mimeType: ext == 'mp4' ? MimeType.mp4Video : MimeType.custom,
      customMimeType: customMime,
      album: album,
    );
    return true;
  }
}
