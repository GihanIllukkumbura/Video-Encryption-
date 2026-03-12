import 'dart:io';
import 'package:path_provider/path_provider.dart';

/// Service for managing file storage operations
class StorageService {
  /// Get the app's documents directory
  Future<Directory> getAppDirectory() async {
    return await getApplicationDocumentsDirectory();
  }

  /// Get directory for storing videos
  Future<Directory> getVideosDirectory() async {
    final appDir = await getAppDirectory();
    final videosDir = Directory('${appDir.path}/videos');

    if (!await videosDir.exists()) {
      await videosDir.create(recursive: true);
    }

    return videosDir;
  }

  /// Get directory for storing encrypted videos
  Future<Directory> getEncryptedVideosDirectory() async {
    final appDir = await getAppDirectory();
    final encryptedDir = Directory('${appDir.path}/encrypted');

    if (!await encryptedDir.exists()) {
      await encryptedDir.create(recursive: true);
    }

    return encryptedDir;
  }

  /// Save a file to the videos directory
  Future<String> saveVideoFile(File sourceFile, String fileName) async {
    final videosDir = await getVideosDirectory();
    final targetPath = '${videosDir.path}/$fileName';

    await sourceFile.copy(targetPath);

    return targetPath;
  }

  /// Delete a file
  Future<bool> deleteFile(String filePath) async {
    try {
      final file = File(filePath);
      if (await file.exists()) {
        await file.delete();
        return true;
      }
      return false;
    } catch (e) {
      return false;
    }
  }

  /// Check if file exists
  Future<bool> fileExists(String filePath) async {
    return await File(filePath).exists();
  }

  /// Get file size in bytes
  Future<int> getFileSize(String filePath) async {
    final file = File(filePath);
    if (await file.exists()) {
      return await file.length();
    }
    return 0;
  }

  /// Clear all encrypted videos
  Future<void> clearEncryptedVideos() async {
    final encryptedDir = await getEncryptedVideosDirectory();
    if (await encryptedDir.exists()) {
      await for (var entity in encryptedDir.list()) {
        if (entity is File) {
          await entity.delete();
        }
      }
    }
  }
}
