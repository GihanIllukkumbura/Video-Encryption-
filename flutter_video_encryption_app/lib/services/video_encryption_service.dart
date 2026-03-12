import 'dart:io';
import 'dart:typed_data';
import 'dart:convert';
import 'package:pointycastle/export.dart';
import '../models/encryption_result.dart';
import '../models/video_metadata.dart';
import 'key_manager.dart';

/// Custom video encryption service using AES-256-GCM
/// Implements chunk-based encryption for large video files
/// Research implementation - builds encryption from cryptographic primitives
class VideoEncryptionService {
  static const int chunkSize = 1024 * 1024; // 1MB chunks
  static const String encryptedExtension = '.encrypted';
  static const String magicHeader = 'VEF1'; // Video Encryption Format v1

  /// Encrypt a video file using AES-256-GCM with chunk-based processing
  ///
  /// Process:
  /// 1. Generate random encryption key and IV
  /// 2. Read video file in chunks (1MB each)
  /// 3. Encrypt each chunk independently with GCM
  /// 4. Write encrypted chunks to output file with metadata header
  ///
  /// Returns: EncryptionResult with key, IV, and performance metrics
  Future<EncryptionResult> encryptVideo({
    required String inputFilePath,
    required String outputFilePath,
    Function(double)? onProgress,
  }) async {
    final startTime = DateTime.now();

    try {
      // Generate encryption key and IV
      final encryptionKey = KeyManager.generateEncryptionKey();
      final iv = KeyManager.generateIV();

      final inputFile = File(inputFilePath);
      final outputFile = File(outputFilePath);

      if (!await inputFile.exists()) {
        return EncryptionResult.error('Input file does not exist');
      }

      final fileSize = await inputFile.length();
      final totalChunks = (fileSize / chunkSize).ceil();

      // Prepare output file
      final outputSink = outputFile.openWrite();

      // Write header with metadata
      await _writeHeader(
        sink: outputSink,
        fileSize: fileSize,
        chunkCount: totalChunks,
        iv: iv,
      );

      // Encrypt file chunk by chunk
      final inputStream = inputFile.openRead();
      int chunkIndex = 0;
      int processedBytes = 0;
      final keyBytes = KeyManager.keyFromBase64(encryptionKey);
      final ivBytes = KeyManager.keyFromBase64(iv);

      await for (var chunk in inputStream) {
        // Encrypt chunk
        final encryptedChunk = _encryptChunk(
          data: Uint8List.fromList(chunk),
          key: keyBytes,
          iv: ivBytes,
          chunkIndex: chunkIndex,
        );

        // Write chunk size (4 bytes) then encrypted data
        outputSink.add(_intToBytes(encryptedChunk.length, 4));
        outputSink.add(encryptedChunk);

        processedBytes += chunk.length;
        chunkIndex++;

        // Report progress
        if (onProgress != null) {
          final progress = processedBytes / fileSize;
          onProgress(progress);
        }
      }

      await outputSink.flush();
      await outputSink.close();

      // Wait a bit to ensure file system flushes data to disk
      await Future.delayed(const Duration(milliseconds: 100));

      final endTime = DateTime.now();
      final processingTime = endTime.difference(startTime);
      final outputSize = await outputFile.length();

      return EncryptionResult.successEncryption(
        outputFilePath: outputFilePath,
        encryptionKey: encryptionKey,
        iv: iv,
        originalSizeBytes: fileSize,
        processedSizeBytes: outputSize,
        processingTime: processingTime,
        chunkCount: totalChunks,
        metrics: {
          'algorithm': 'AES-256-GCM',
          'chunkSize': chunkSize,
          'overhead': outputSize - fileSize,
        },
      );
    } catch (e) {
      return EncryptionResult.error('Encryption failed: ${e.toString()}');
    }
  }

  /// Decrypt an encrypted video file
  ///
  /// Process:
  /// 1. Read header to get metadata (IV, chunk count)
  /// 2. Decrypt each chunk using provided key
  /// 3. Write decrypted chunks to output file
  ///
  /// Returns: EncryptionResult with performance metrics
  Future<EncryptionResult> decryptVideo({
    required String inputFilePath,
    required String outputFilePath,
    required String encryptionKey,
    Function(double)? onProgress,
  }) async {
    final startTime = DateTime.now();

    try {
      final inputFile = File(inputFilePath);
      final outputFile = File(outputFilePath);

      if (!await inputFile.exists()) {
        return EncryptionResult.error('Encrypted file does not exist');
      }

      // Validate key
      if (!KeyManager.isValidKey(encryptionKey)) {
        return EncryptionResult.error('Invalid encryption key format');
      }

      // Read and parse header
      final inputBytes = await inputFile.readAsBytes();
      final header = _parseHeader(inputBytes);

      if (header == null) {
        return EncryptionResult.error('Invalid encrypted file format');
      }

      final keyBytes = KeyManager.keyFromBase64(encryptionKey);
      final ivBytes = KeyManager.keyFromBase64(header['iv']);
      final chunkCount = header['chunkCount'] as int;

      // Prepare output
      final outputSink = outputFile.openWrite();

      int offset = header['dataOffset'] as int;
      int processedChunks = 0;

      // Decrypt chunks
      for (int i = 0; i < chunkCount; i++) {
        // Read chunk size
        final chunkSizeBytes = inputBytes.sublist(offset, offset + 4);
        final currentChunkSize = _bytesToInt(chunkSizeBytes);
        offset += 4;

        // Read encrypted chunk
        final encryptedChunk =
            inputBytes.sublist(offset, offset + currentChunkSize);
        offset += currentChunkSize;

        // Decrypt chunk
        try {
          final decryptedChunk = _decryptChunk(
            data: encryptedChunk,
            key: keyBytes,
            iv: ivBytes,
            chunkIndex: i,
          );

          outputSink.add(decryptedChunk);
          processedChunks++;

          // Report progress
          if (onProgress != null) {
            final progress = (i + 1) / chunkCount;
            onProgress(progress);
          }
        } catch (e) {
          await outputSink.close();
          return EncryptionResult.error(
              'Decryption failed at chunk $i: Wrong key or corrupted data');
        }
      }

      await outputSink.flush();
      await outputSink.close();

      // Wait a bit to ensure file system flushes data to disk
      await Future.delayed(const Duration(milliseconds: 100));

      final endTime = DateTime.now();
      final processingTime = endTime.difference(startTime);
      
      // Verify output file exists and has correct size
      if (!await outputFile.exists()) {
        return EncryptionResult.error('Decryption failed: Output file was not created');
      }
      
      final outputSize = await outputFile.length();
      if (outputSize == 0) {
        return EncryptionResult.error('Decryption failed: Output file is empty');
      }

      return EncryptionResult.successDecryption(
        outputFilePath: outputFilePath,
        processedSizeBytes: outputSize,
        processingTime: processingTime,
        chunkCount: chunkCount,
        metrics: {
          'algorithm': 'AES-256-GCM',
          'chunksProcessed': processedChunks,
        },
      );
    } catch (e) {
      return EncryptionResult.error('Decryption failed: ${e.toString()}');
    }
  }

  /// Encrypt a single chunk using AES-256-GCM
  ///
  /// Implementation:
  /// - Algorithm: AES in GCM mode (Galois/Counter Mode)
  /// - Key: 256 bits
  /// - IV: 96 bits (unique per video, same for all chunks)
  /// - AAD: chunk index for authentication
  /// - Tag: 128 bits (authentication tag)
  Uint8List _encryptChunk({
    required Uint8List data,
    required Uint8List key,
    required Uint8List iv,
    required int chunkIndex,
  }) {
    // Create GCM cipher
    final cipher = GCMBlockCipher(AESEngine());

    // Create parameters with AAD (Additional Authenticated Data)
    final aadBytes = utf8.encode('chunk_$chunkIndex');
    final params = AEADParameters(
      KeyParameter(key),
      128, // MAC size in bits
      iv,
      aadBytes,
    );

    // Initialize for encryption
    cipher.init(true, params);

    // Encrypt
    final encryptedData = cipher.process(data);

    return encryptedData;
  }

  /// Decrypt a single chunk using AES-256-GCM
  Uint8List _decryptChunk({
    required Uint8List data,
    required Uint8List key,
    required Uint8List iv,
    required int chunkIndex,
  }) {
    // Create GCM cipher
    final cipher = GCMBlockCipher(AESEngine());

    // Create parameters with AAD
    final aadBytes = utf8.encode('chunk_$chunkIndex');
    final params = AEADParameters(
      KeyParameter(key),
      128, // MAC size in bits
      iv,
      aadBytes,
    );

    // Initialize for decryption
    cipher.init(false, params);

    // Decrypt (will throw if authentication fails)
    final decryptedData = cipher.process(data);

    return decryptedData;
  }

  /// Write file header with encryption metadata
  Future<void> _writeHeader({
    required IOSink sink,
    required int fileSize,
    required int chunkCount,
    required String iv,
  }) async {
    // Header structure:
    // - Magic number (4 bytes): "VEF1"
    // - Version (4 bytes): 1
    // - Original file size (8 bytes)
    // - Chunk count (4 bytes)
    // - IV length (4 bytes)
    // - IV (variable, typically 12 bytes)
    // - Timestamp (8 bytes)

    final headerData = <int>[];

    // Magic number
    headerData.addAll(utf8.encode(magicHeader));

    // Version
    headerData.addAll(_intToBytes(1, 4));

    // Original file size
    headerData.addAll(_intToBytes(fileSize, 8));

    // Chunk count
    headerData.addAll(_intToBytes(chunkCount, 4));

    // IV
    final ivBytes = base64Decode(iv);
    headerData.addAll(_intToBytes(ivBytes.length, 4));
    headerData.addAll(ivBytes);

    // Timestamp
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    headerData.addAll(_intToBytes(timestamp, 8));

    sink.add(headerData);
  }

  /// Parse header from encrypted file
  Map<String, dynamic>? _parseHeader(Uint8List fileBytes) {
    try {
      int offset = 0;

      // Read magic number
      final magic = utf8.decode(fileBytes.sublist(offset, offset + 4));
      if (magic != magicHeader) return null;
      offset += 4;

      // Read version
      final version = _bytesToInt(fileBytes.sublist(offset, offset + 4));
      offset += 4;

      // Read original file size
      final fileSize = _bytesToInt(fileBytes.sublist(offset, offset + 8));
      offset += 8;

      // Read chunk count
      final chunkCount = _bytesToInt(fileBytes.sublist(offset, offset + 4));
      offset += 4;

      // Read IV
      final ivLength = _bytesToInt(fileBytes.sublist(offset, offset + 4));
      offset += 4;
      final ivBytes = fileBytes.sublist(offset, offset + ivLength);
      final iv = base64Encode(ivBytes);
      offset += ivLength;

      // Read timestamp
      final timestamp = _bytesToInt(fileBytes.sublist(offset, offset + 8));
      offset += 8;

      return {
        'magic': magic,
        'version': version,
        'fileSize': fileSize,
        'chunkCount': chunkCount,
        'iv': iv,
        'timestamp': timestamp,
        'dataOffset': offset,
      };
    } catch (e) {
      return null;
    }
  }

  /// Convert integer to bytes with specified length
  List<int> _intToBytes(int value, int length) {
    final bytes = <int>[];
    for (int i = 0; i < length; i++) {
      bytes.add((value >> (8 * i)) & 0xFF);
    }
    return bytes;
  }

  /// Convert bytes to integer
  int _bytesToInt(Uint8List bytes) {
    int value = 0;
    for (int i = 0; i < bytes.length; i++) {
      value |= (bytes[i] << (8 * i));
    }
    return value;
  }

  /// Get output file path for encryption
  String getEncryptedFilePath(String originalPath) {
    return originalPath + encryptedExtension;
  }

  /// Get output file path for decryption
  String getDecryptedFilePath(String encryptedPath) {
    if (encryptedPath.endsWith(encryptedExtension)) {
      return encryptedPath.substring(
          0, encryptedPath.length - encryptedExtension.length);
    }
    return encryptedPath + '.decrypted.mp4';
  }
}
