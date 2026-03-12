/// Model representing the result of an encryption/decryption operation
class EncryptionResult {
  final bool success;
  final String? outputFilePath;
  final String? encryptionKey;
  final String? iv;
  final int? originalSizeBytes;
  final int? processedSizeBytes;
  final Duration processingTime;
  final double throughputMBps;
  final int chunkCount;
  final String? errorMessage;
  final Map<String, dynamic>? performanceMetrics;

  EncryptionResult({
    required this.success,
    this.outputFilePath,
    this.encryptionKey,
    this.iv,
    this.originalSizeBytes,
    this.processedSizeBytes,
    required this.processingTime,
    required this.throughputMBps,
    required this.chunkCount,
    this.errorMessage,
    this.performanceMetrics,
  });

  /// Create error result
  factory EncryptionResult.error(String message) {
    return EncryptionResult(
      success: false,
      processingTime: Duration.zero,
      throughputMBps: 0.0,
      chunkCount: 0,
      errorMessage: message,
    );
  }

  /// Create success result
  factory EncryptionResult.successEncryption({
    required String outputFilePath,
    required String encryptionKey,
    required String iv,
    required int originalSizeBytes,
    required int processedSizeBytes,
    required Duration processingTime,
    required int chunkCount,
    Map<String, dynamic>? metrics,
  }) {
    final sizeMB = processedSizeBytes / (1024 * 1024);
    final timeSeconds = processingTime.inMilliseconds / 1000.0;
    final throughput = timeSeconds > 0 ? sizeMB / timeSeconds : 0.0;

    return EncryptionResult(
      success: true,
      outputFilePath: outputFilePath,
      encryptionKey: encryptionKey,
      iv: iv,
      originalSizeBytes: originalSizeBytes,
      processedSizeBytes: processedSizeBytes,
      processingTime: processingTime,
      throughputMBps: throughput,
      chunkCount: chunkCount,
      performanceMetrics: metrics,
    );
  }

  /// Create success result for decryption
  factory EncryptionResult.successDecryption({
    required String outputFilePath,
    required int processedSizeBytes,
    required Duration processingTime,
    required int chunkCount,
    Map<String, dynamic>? metrics,
  }) {
    final sizeMB = processedSizeBytes / (1024 * 1024);
    final timeSeconds = processingTime.inMilliseconds / 1000.0;
    final throughput = timeSeconds > 0 ? sizeMB / timeSeconds : 0.0;

    return EncryptionResult(
      success: true,
      outputFilePath: outputFilePath,
      processedSizeBytes: processedSizeBytes,
      processingTime: processingTime,
      throughputMBps: throughput,
      chunkCount: chunkCount,
      performanceMetrics: metrics,
    );
  }

  /// Format processing time as human-readable string
  String get formattedTime {
    if (processingTime.inSeconds < 1) {
      return '${processingTime.inMilliseconds}ms';
    } else {
      return '${processingTime.inSeconds}.${(processingTime.inMilliseconds % 1000) ~/ 100}s';
    }
  }

  /// Format throughput with unit
  String get formattedThroughput {
    return '${throughputMBps.toStringAsFixed(2)} MB/s';
  }

  @override
  String toString() {
    if (!success) {
      return 'EncryptionResult(error: $errorMessage)';
    }
    return 'EncryptionResult(time: $formattedTime, throughput: $formattedThroughput, chunks: $chunkCount)';
  }
}
