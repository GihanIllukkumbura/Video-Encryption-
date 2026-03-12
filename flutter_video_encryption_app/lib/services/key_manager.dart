import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';

/// Manages cryptographic key generation and derivation
/// Custom implementation for research purposes
class KeyManager {
  static const int keyLengthBytes = 32; // 256 bits for AES-256
  static const int ivLengthBytes = 12; // 96 bits for GCM mode

  /// Generate a random 256-bit encryption key
  /// Uses secure random number generator
  static String generateEncryptionKey() {
    final random = Random.secure();
    final keyBytes = Uint8List(keyLengthBytes);

    for (int i = 0; i < keyLengthBytes; i++) {
      keyBytes[i] = random.nextInt(256);
    }

    // Return as Base64 for easy storage/transmission
    return base64Encode(keyBytes);
  }

  /// Generate a random Initialization Vector (IV)
  /// Must be unique for each encryption operation
  static String generateIV() {
    final random = Random.secure();
    final ivBytes = Uint8List(ivLengthBytes);

    for (int i = 0; i < ivLengthBytes; i++) {
      ivBytes[i] = random.nextInt(256);
    }

    return base64Encode(ivBytes);
  }

  /// Derive a key from a password using PBKDF2
  /// NOT recommended for production - included for research
  static Uint8List deriveKeyFromPassword(
    String password,
    String salt, {
    int iterations = 10000,
  }) {
    final saltBytes = utf8.encode(salt);
    final passwordBytes = utf8.encode(password);

    // Simple PBKDF2 implementation
    var derivedKey = Uint8List(keyLengthBytes);
    var currentBlock = Uint8List.fromList([...saltBytes, 0, 0, 0, 1]);

    for (int i = 0; i < iterations; i++) {
      var hmac = Hmac(sha256, passwordBytes);
      currentBlock = Uint8List.fromList(hmac.convert(currentBlock).bytes);

      for (int j = 0; j < derivedKey.length && j < currentBlock.length; j++) {
        derivedKey[j] ^= currentBlock[j];
      }
    }

    return derivedKey;
  }

  /// Convert Base64 key to bytes
  static Uint8List keyFromBase64(String base64Key) {
    return base64Decode(base64Key);
  }

  /// Convert bytes to Base64 key
  static String keyToBase64(Uint8List keyBytes) {
    return base64Encode(keyBytes);
  }

  /// Validate key format and length
  static bool isValidKey(String base64Key) {
    try {
      final keyBytes = base64Decode(base64Key);
      return keyBytes.length == keyLengthBytes;
    } catch (e) {
      return false;
    }
  }

  /// Generate a checksum for integrity verification
  static String generateChecksum(Uint8List data) {
    final digest = sha256.convert(data);
    return base64Encode(digest.bytes);
  }

  /// Verify data integrity using checksum
  static bool verifyChecksum(Uint8List data, String expectedChecksum) {
    final actualChecksum = generateChecksum(data);
    return actualChecksum == expectedChecksum;
  }

  /// Create a unique identifier for a video file
  static String generateVideoId(String fileName) {
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final combined = '$fileName-$timestamp';
    final digest = sha256.convert(utf8.encode(combined));
    return base64Encode(digest.bytes).substring(0, 16);
  }
}
