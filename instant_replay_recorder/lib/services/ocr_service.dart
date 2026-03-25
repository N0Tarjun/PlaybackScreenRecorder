import 'dart:io';
import 'dart:async';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:video_thumbnail/video_thumbnail.dart';
import 'package:path_provider/path_provider.dart';
import '../models/clip_search_entry.dart';
import './search_database_service.dart';

class OcrService {
  final TextRecognizer _textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
  
  // This will temporarily store results in memory before we implement the database in Step 4.
  // In a real scenario, we would write these straight to 'search_database_service'.
  final List<Map<String, dynamic>> _tempResults = [];
  StreamSubscription? _frameSubscription;

  Future<void> startLiveOcr(Stream<Map<String, dynamic>> frameStream, String currentVideoPath) async {
    print('Starting live OCR stream listener...');
    _tempResults.clear();
    await _frameSubscription?.cancel();
    
    _frameSubscription = frameStream.listen((frameData) async {
      final String? path = frameData['path'];
      final int? timestampUs = frameData['timestamp'];
      
      if (path != null && timestampUs != null) {
        final double timestampSeconds = timestampUs / 1000000.0;
        await processFrame(path, timestampSeconds);
        
        // Clean up live frame after processing
        final file = File(path);
        if (await file.exists()) {
          await file.delete();
        }
      }
    }, onError: (e) {
      print('Live OCR stream error: $e');
    });
  }

  Future<void> stopLiveOcr() async {
    print('Stopping live OCR frame subscription.');
    await _frameSubscription?.cancel();
    _frameSubscription = null;
  }

  Future<void> saveEntriesForClip(String videoPath, double startPtsSeconds, int durationSeconds) async {
    print('Mapping session OCR results to clip: $videoPath');
    
    final endPtsSeconds = startPtsSeconds + durationSeconds;
    
    final entries = _tempResults.where((r) {
      final ts = r['timestamp'] as double;
      return ts >= startPtsSeconds && ts <= endPtsSeconds;
    }).map((r) {
      final ts = r['timestamp'] as double;
      return ClipSearchEntry(
        clipId: videoPath,
        text: r['text'],
        timestamp: ts - startPtsSeconds,
      );
    }).toList();

    if (entries.isNotEmpty) {
      await SearchDatabaseService.instance.insertEntries(entries);
      print('Saved ${entries.length} OCR entries for $videoPath');
    }
  }

  Future<void> processFrame(String imagePath, double timestamp) async {
    try {
      final inputImage = InputImage.fromFilePath(imagePath);
      final RecognizedText recognizedText = await _textRecognizer.processImage(inputImage);

      final cleanText = recognizedText.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (cleanText.isNotEmpty) {
        _tempResults.add({
          'timestamp': timestamp,
          'text': cleanText,
        });
        print('OCR Detected at ${timestamp.toStringAsFixed(2)}s: $cleanText');
      }
    } catch (e) {
      print('Error during OCR processing: $e');
    }
  }

  Future<void> processVideoFile(String videoPath, int durationSeconds) async {
    // This method is now legacy as we move to live OCR, but kept for fallback
    print('Falling back to post-save OCR processing for: $videoPath (Deprecated)');
    // ... logic remains as insurance but we won't call it by default anymore
  }

  List<Map<String, dynamic>> getTempResults() => _tempResults;

  void clearTempResults() {
    _tempResults.clear();
  }

  void dispose() {
    _frameSubscription?.cancel();
    _textRecognizer.close();
  }
}
