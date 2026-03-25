import 'dart:async';
import 'package:flutter/services.dart';

class ScreenRecordingService {
  static const MethodChannel _channel = MethodChannel('com.instant_replay.recording');
  static const EventChannel _eventChannel = EventChannel('com.instant_replay.frames');

  Stream<Map<String, dynamic>> get frameStream {
    return _eventChannel.receiveBroadcastStream().map((event) {
      if (event is Map) {
        return Map<String, dynamic>.from(event);
      }
      return {};
    });
  }

  Future<bool> startRecording(int durationSeconds) async {
    try {
      final bool? result = await _channel.invokeMethod('startRecording', {
        'duration': durationSeconds,
      });
      return result ?? false;
    } catch (e) {
      print('Error starting native recording: $e');
      return false;
    }
  }

  Future<String?> stopRecording() async {
    try {
      await _channel.invokeMethod('stopRecording');
      return 'stopped';
    } catch (e) {
      print('Error stopping native recording: $e');
      return null;
    }
  }

  Future<void> updateDuration(int durationSeconds) async {
    try {
      await _channel.invokeMethod('updateDuration', {
        'duration': durationSeconds,
      });
    } catch (e) {
      print('Error updating buffer duration: $e');
    }
  }

  Future<double?> saveClip(String path) async {
    try {
      final int result = await _channel.invokeMethod('saveClip', {
        'path': path,
      });
      // The result is in microseconds, convert to seconds
      if (result == -1) return null;
      return result / 1000000.0;
    } on PlatformException catch (e) {
      print("Failed to save clip: '${e.message}'.");
      return null;
    }
  }
}
