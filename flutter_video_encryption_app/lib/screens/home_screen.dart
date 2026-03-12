import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:video_player/video_player.dart';
import 'package:path_provider/path_provider.dart';
import '../models/video_metadata.dart';
import '../models/encryption_result.dart';
import '../services/video_encryption_service.dart';
import '../services/storage_service.dart';
import '../services/key_manager.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final VideoEncryptionService _encryptionService = VideoEncryptionService();
  final StorageService _storageService = StorageService();

  VideoPlayerController? _videoController;
  VideoMetadata? _currentVideo;
  EncryptionResult? _lastResult;

  bool _isProcessing = false;
  double _processingProgress = 0.0;
  String _statusMessage = 'Select a video to begin';

  final TextEditingController _keyController = TextEditingController();
  String? _generatedKey;
  String? _generatedIV;

  @override
  void dispose() {
    _videoController?.dispose();
    _keyController.dispose();
    super.dispose();
  }

  /// Pick video from device storage
  Future<void> _pickVideo() async {
    try {
      if (kIsWeb) {
        _showError('Web Platform Limitation:\n\n'
            'Video encryption on web browsers is not fully supported due to browser security restrictions.\n\n'
            'For best experience, please use:\n'
            '• Android device (flutter run on connected phone)\n'
            '• Android emulator\n'
            '• Windows desktop app (flutter run -d windows)\n\n'
            'The encryption algorithm works on all platforms, but web browsers restrict direct file system access needed for video processing.');
        return;
      }

      final result = await FilePicker.platform.pickFiles(
        type: FileType.video,
        allowMultiple: false,
      );

      if (result != null && result.files.single.path != null) {
        final originalPath = result.files.single.path!;
        final originalFile = File(originalPath);
        
        // Copy video to app's storage directory for reliable access
        setState(() {
          _statusMessage = 'Copying video to app storage...';
        });
        
        final copiedFilePath = await _storageService.saveVideoFile(
          originalFile,
          result.files.single.name,
        );
        
        final fileSize = await File(copiedFilePath).length();

        setState(() {
          _currentVideo = VideoMetadata(
            filePath: copiedFilePath,
            fileName: result.files.single.name,
            fileSizeBytes: fileSize,
          );
          _statusMessage = 'Video loaded: ${_currentVideo!.fileName}';
          _lastResult = null;
          _generatedKey = null;
          _generatedIV = null;
        });

        await _loadVideo(copiedFilePath);
      }
    } catch (e) {
      _showError('Failed to pick video: $e');
    }
  }

  /// Load video into player
  Future<void> _loadVideo(String filePath) async {
    try {
      print('🎬 Loading video from: $filePath');
      
      // Verify file exists before loading
      final file = File(filePath);
      if (!await file.exists()) {
        final error = 'Video file not found at: $filePath';
        print('❌ $error');
        _showError(error);
        throw Exception(error);
      }
      
      final fileSize = await file.length();
      print('📦 File size: ${(fileSize / 1024 / 1024).toStringAsFixed(2)} MB');
      
      if (fileSize == 0) {
        final error = 'Video file is empty';
        print('❌ $error');
        _showError(error);
        throw Exception(error);
      }
      
      // Try to read first few bytes to verify file is readable
      try {
        final bytes = await file.openRead(0, 100).first;
        print('✓ File is readable (first ${bytes.length} bytes)');
      } catch (e) {
        final error = 'File exists but cannot be read: $e';
        print('❌ $error');
        _showError(error);
        throw Exception(error);
      }
      
      // Dispose previous controller
      final oldController = _videoController;
      
      print('🎥 Creating VideoPlayerController with file: ${file.path}');
      
      // Create new controller with absolute path
      final controller = VideoPlayerController.file(file);
      
      print('⚙️ Initializing video player...');
      try {
        await controller.initialize();
        print('✅ Video player initialized successfully');
      } catch (e) {
        print('❌ Video player initialization failed: $e');
        await controller.dispose();
        throw Exception('Video player initialization failed: $e');
      }

      // Update state first, then dispose old controller
      setState(() {
        _videoController = controller;
      });
      
      // Dispose old controller after state update to prevent "used after dispose" error
      await oldController?.dispose();
      
      print('🎉 Video loaded successfully');
    } catch (e) {
      print('❌ Error loading video: $e');
      _showError('Failed to load video: $e');
      rethrow; // Rethrow so outer catch can handle it
    }
  }

  /// Encrypt the current video
  Future<void> _encryptVideo() async {
    if (_currentVideo == null) {
      _showError('Please select a video first');
      return;
    }

    setState(() {
      _isProcessing = true;
      _processingProgress = 0.0;
      _statusMessage = 'Encrypting video...';
    });

    try {
      // Pause video if playing
      await _videoController?.pause();

      // Generate output path in app's storage
      final encryptedDir = await _storageService.getEncryptedVideosDirectory();
      final fileName = _currentVideo!.fileName.replaceAll('.mp4', '');
      final outputPath = '${encryptedDir.path}/$fileName.encrypted';
      
      print('🔒 Encrypting video...');
      print('📥 Input: ${_currentVideo!.filePath}');
      print('📤 Output: $outputPath');

      // Encrypt video
      final result = await _encryptionService.encryptVideo(
        inputFilePath: _currentVideo!.filePath,
        outputFilePath: outputPath,
        onProgress: (progress) {
          setState(() {
            _processingProgress = progress;
          });
        },
      );

      if (result.success) {
        print('✅ Encryption completed successfully');
        print('📁 Encrypted file: ${result.outputFilePath}');
        
        // Dispose video player since encrypted videos can't be played
        await _videoController?.dispose();
        
        setState(() {
          _lastResult = result;
          _generatedKey = result.encryptionKey;
          _generatedIV = result.iv;
          _currentVideo = _currentVideo!.copyWith(
            isEncrypted: true,
            encryptedFilePath: result.outputFilePath,
            encryptionKey: result.encryptionKey,
            iv: result.iv,
            filePath: result.outputFilePath, // Update current file path to encrypted file
          );
          _videoController = null; // Clear controller since encrypted video can't be played
          _statusMessage = '✅ Encryption successful!\n'
              'Time: ${result.formattedTime}\n'
              'Throughput: ${result.formattedThroughput}\n'
              'Chunks: ${result.chunkCount}\n\n'
              '⚠️ Encrypted video cannot be played.\n'
              'Use the decryption feature with the key to view it.';
        });

        _showSuccess(
            'Video encrypted successfully!\nKey: ${result.encryptionKey}');
      } else {
        _showError(result.errorMessage ?? 'Encryption failed');
      }
    } catch (e) {
      _showError('Encryption error: $e');
    } finally {
      setState(() {
        _isProcessing = false;
        _processingProgress = 0.0;
      });
    }
  }

  /// Decrypt the encrypted video
  Future<void> _decryptVideo() async {
    if (_currentVideo == null || !_currentVideo!.isEncrypted) {
      _showError('No encrypted video to decrypt');
      return;
    }

    if (_currentVideo!.encryptedFilePath == null || _currentVideo!.encryptedFilePath!.isEmpty) {
      _showError('Encrypted file path is missing');
      return;
    }

    final key = _keyController.text.trim();
    if (key.isEmpty) {
      _showError('Please enter the decryption key');
      return;
    }

    setState(() {
      _isProcessing = true;
      _processingProgress = 0.0;
      _statusMessage = 'Decrypting video...';
    });

    try {
      // Pause video if playing
      await _videoController?.pause();

      // Verify encrypted file exists
      final encryptedFile = File(_currentVideo!.encryptedFilePath!);
      if (!await encryptedFile.exists()) {
        _showError('Encrypted file not found at: ${_currentVideo!.encryptedFilePath}');
        return;
      }

      // Generate output path in app's storage
      final videosDir = await _storageService.getVideosDirectory();
      final fileName = _currentVideo!.fileName.replaceAll('.encrypted', '').replaceAll('.mp4', '');
      final outputPath = '${videosDir.path}/${fileName}_decrypted.mp4';
      
      print('🔓 Decrypting video...');
      print('📥 Input: ${_currentVideo!.encryptedFilePath}');
      print('📤 Output: $outputPath');
      print('🔑 Key: ${key.substring(0, 10)}...');

      // Decrypt video
      final result = await _encryptionService.decryptVideo(
        inputFilePath: _currentVideo!.encryptedFilePath!,
        outputFilePath: outputPath,
        encryptionKey: key,
        onProgress: (progress) {
          setState(() {
            _processingProgress = progress;
          });
        },
      );

      if (result.success) {
        print('✅ Decryption completed successfully');
        print('📁 Decrypted file: ${result.outputFilePath}');
        
        // Verify the decrypted file exists and is valid
        final decryptedFile = File(outputPath);
        if (!await decryptedFile.exists()) {
          _showError('Decrypted file not found at: $outputPath');
          return;
        }
        
        final fileSize = await decryptedFile.length();
        print('📦 Decrypted file size: ${(fileSize / 1024 / 1024).toStringAsFixed(2)} MB');
        
        if (fileSize == 0) {
          _showError('Decrypted file is empty. Decryption may have failed.');
          return;
        }
        
        // Check if file has valid video header (MP4 starts with ftyp or similar)
        try {
          final headerBytes = await decryptedFile.openRead(0, 12).first;
          print('📝 File header (first 12 bytes): ${headerBytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ')}');
          
          // MP4 files typically have 'ftyp' at bytes 4-7
          final headerStr = String.fromCharCodes(headerBytes.skip(4).take(4));
          print('📝 Header signature: $headerStr');
          
          if (!headerStr.contains('ftyp') && !headerStr.contains('mdat')) {
            print('⚠️ Warning: File may not be a valid MP4 video');
          }
        } catch (e) {
          print('⚠️ Could not read file header: $e');
        }
        
        setState(() {
          _lastResult = result;
          _currentVideo = _currentVideo!.copyWith(
            isEncrypted: false,
            filePath: result.outputFilePath!,
          );
          _statusMessage = '✅ Decryption successful!\n'
              'Time: ${result.formattedTime}\n'
              'Throughput: ${result.formattedThroughput}';
        });

        // Longer delay to ensure file system fully commits the changes
        print('⏳ Waiting for file system to sync...');
        await Future.delayed(const Duration(milliseconds: 500));
        
        print('🎬 Attempting to load decrypted video...');
        
        // Load decrypted video with error handling
        try {
          await _loadVideo(outputPath);
          _showSuccess('Video decrypted and loaded successfully!');
        } catch (videoError) {
          print('⚠️ Video loaded but player initialization failed: $videoError');
          _showSuccess('Video decrypted successfully!\nNote: Player initialization had issues, but file is ready at:\n$outputPath');
        }
      } else {
        print('❌ Decryption failed: ${result.errorMessage}');
        _showError(result.errorMessage ?? 'Decryption failed');
      }
    } catch (e, stackTrace) {
      print('❌ Decryption error: $e');
      print('Stack trace: $stackTrace');
      _showError('Decryption error: $e');
    } finally {
      setState(() {
        _isProcessing = false;
        _processingProgress = 0.0;
      });
    }
  }

  /// Copy key to clipboard
  void _copyKeyToClipboard() {
    if (_generatedKey != null) {
      Clipboard.setData(ClipboardData(text: _generatedKey!));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Key copied to clipboard')),
      );
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
      ),
    );
    setState(() {
      _statusMessage = '❌ $message';
    });
  }

  void _showSuccess(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.green,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Video Encryption Research'),
        elevation: 2,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Video Player Section
              _buildVideoPlayer(),

              const SizedBox(height: 20),

              // Video Info Card
              if (_currentVideo != null) _buildVideoInfoCard(),

              const SizedBox(height: 20),

              // Control Buttons
              _buildControlButtons(),

              const SizedBox(height: 20),

              // Encryption Key Section
              if (_generatedKey != null || _currentVideo?.isEncrypted == true)
                _buildKeySection(),

              const SizedBox(height: 20),

              // Status Section
              _buildStatusSection(),

              const SizedBox(height: 20),

              // Performance Metrics
              if (_lastResult != null) _buildMetricsCard(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVideoPlayer() {
    final controller = _videoController;
    final isEncrypted = _currentVideo?.isEncrypted ?? false;
    
    return Card(
      child: Container(
        height: 250,
        color: Colors.black,
        child: controller != null && controller.value.isInitialized
            ? Stack(
                alignment: Alignment.center,
                children: [
                  AspectRatio(
                    aspectRatio: controller.value.aspectRatio,
                    child: VideoPlayer(controller),
                  ),
                  // Play/Pause Button
                  IconButton(
                    icon: Icon(
                      controller.value.isPlaying
                          ? Icons.pause_circle_filled
                          : Icons.play_circle_filled,
                      size: 64,
                      color: Colors.white.withOpacity(0.8),
                    ),
                    onPressed: () {
                      if (controller.value.isPlaying) {
                        controller.pause();
                      } else {
                        controller.play();
                      }
                      setState(() {});
                    },
                  ),
                ],
              )
            : Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      isEncrypted ? Icons.lock : Icons.video_library_outlined,
                      size: 64,
                      color: Colors.white38,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      isEncrypted 
                          ? '🔒 Video is Encrypted\n\nEnter decryption key below\nto view the video'
                          : 'No video loaded',
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 14,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildVideoInfoCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Video Information',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 12),
            _buildInfoRow('File', _currentVideo!.fileName),
            _buildInfoRow(
                'Size', '${_currentVideo!.fileSizeMB.toStringAsFixed(2)} MB'),
            _buildInfoRow(
              'Status',
              _currentVideo!.isEncrypted ? '🔒 Encrypted' : '🔓 Decrypted',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 80,
            child: Text(
              '$label:',
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(color: Colors.black87),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildControlButtons() {
    return Column(
      children: [
        // Select Video Button
        ElevatedButton.icon(
          onPressed: _isProcessing ? null : _pickVideo,
          icon: const Icon(Icons.video_library),
          label: const Text('Select Video'),
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(double.infinity, 50),
          ),
        ),

        const SizedBox(height: 12),

        // Encrypt/Decrypt Buttons
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: (_isProcessing ||
                        _currentVideo == null ||
                        _currentVideo!.isEncrypted)
                    ? null
                    : _encryptVideo,
                icon: const Icon(Icons.lock),
                label: const Text('Encrypt'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 50),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: (_isProcessing ||
                        _currentVideo == null ||
                        !_currentVideo!.isEncrypted)
                    ? null
                    : _decryptVideo,
                icon: const Icon(Icons.lock_open),
                label: const Text('Decrypt'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 50),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildKeySection() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Encryption Key',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 12),

            // Show generated key after encryption
            if (_generatedKey != null) ...[
              const Text(
                'Generated Key (save this!):',
                style:
                    TextStyle(fontWeight: FontWeight.w500, color: Colors.red),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey[300]!),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: SelectableText(
                        _generatedKey!,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.copy),
                      onPressed: _copyKeyToClipboard,
                      tooltip: 'Copy key',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            // Key input for decryption
            if (_currentVideo?.isEncrypted == true) ...[
              const Text(
                'Enter Decryption Key:',
                style: TextStyle(fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _keyController,
                decoration: InputDecoration(
                  hintText: 'Paste encryption key here',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.paste),
                    onPressed: () async {
                      final data = await Clipboard.getData('text/plain');
                      if (data?.text != null) {
                        _keyController.text = data!.text!;
                      }
                    },
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStatusSection() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Status',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 12),
            Text(_statusMessage),
            if (_isProcessing) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: _processingProgress,
              ),
              const SizedBox(height: 8),
              Text(
                '${(_processingProgress * 100).toStringAsFixed(1)}% complete',
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMetricsCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Performance Metrics',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 12),
            _buildInfoRow('Processing Time', _lastResult!.formattedTime),
            _buildInfoRow('Throughput', _lastResult!.formattedThroughput),
            _buildInfoRow('Chunks Processed', '${_lastResult!.chunkCount}'),
            if (_lastResult!.performanceMetrics != null) ...[
              _buildInfoRow(
                'Algorithm',
                _lastResult!.performanceMetrics!['algorithm'] ?? 'N/A',
              ),
            ],
          ],
        ),
      ),
    );
  }
}
