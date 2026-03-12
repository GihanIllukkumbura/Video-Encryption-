/// Model representing video file metadata and encryption state
class VideoMetadata {
  final String filePath;
  final String fileName;
  final int fileSizeBytes;
  final bool isEncrypted;
  final String? encryptedFilePath;
  final DateTime createdAt;
  final String? encryptionKey;
  final int? chunkCount;
  final String? iv; // Initialization Vector (Base64 encoded)

  VideoMetadata({
    required this.filePath,
    required this.fileName,
    required this.fileSizeBytes,
    this.isEncrypted = false,
    this.encryptedFilePath,
    DateTime? createdAt,
    this.encryptionKey,
    this.chunkCount,
    this.iv,
  }) : createdAt = createdAt ?? DateTime.now();

  /// File size in MB
  double get fileSizeMB => fileSizeBytes / (1024 * 1024);

  /// Create a copy with updated fields
  VideoMetadata copyWith({
    String? filePath,
    String? fileName,
    int? fileSizeBytes,
    bool? isEncrypted,
    String? encryptedFilePath,
    DateTime? createdAt,
    String? encryptionKey,
    int? chunkCount,
    String? iv,
  }) {
    return VideoMetadata(
      filePath: filePath ?? this.filePath,
      fileName: fileName ?? this.fileName,
      fileSizeBytes: fileSizeBytes ?? this.fileSizeBytes,
      isEncrypted: isEncrypted ?? this.isEncrypted,
      encryptedFilePath: encryptedFilePath ?? this.encryptedFilePath,
      createdAt: createdAt ?? this.createdAt,
      encryptionKey: encryptionKey ?? this.encryptionKey,
      chunkCount: chunkCount ?? this.chunkCount,
      iv: iv ?? this.iv,
    );
  }

  /// Convert to JSON
  Map<String, dynamic> toJson() {
    return {
      'filePath': filePath,
      'fileName': fileName,
      'fileSizeBytes': fileSizeBytes,
      'isEncrypted': isEncrypted,
      'encryptedFilePath': encryptedFilePath,
      'createdAt': createdAt.toIso8601String(),
      'encryptionKey': encryptionKey,
      'chunkCount': chunkCount,
      'iv': iv,
    };
  }

  /// Create from JSON
  factory VideoMetadata.fromJson(Map<String, dynamic> json) {
    return VideoMetadata(
      filePath: json['filePath'],
      fileName: json['fileName'],
      fileSizeBytes: json['fileSizeBytes'],
      isEncrypted: json['isEncrypted'] ?? false,
      encryptedFilePath: json['encryptedFilePath'],
      createdAt: DateTime.parse(json['createdAt']),
      encryptionKey: json['encryptionKey'],
      chunkCount: json['chunkCount'],
      iv: json['iv'],
    );
  }
}
