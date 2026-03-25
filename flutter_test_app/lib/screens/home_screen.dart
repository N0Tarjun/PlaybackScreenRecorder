import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import '../services/screen_recording_service.dart';
import '../widgets/search_drawer.dart'; // Added
import '../services/ocr_service.dart';
import '../services/search_database_service.dart';
import '../models/clip_search_entry.dart';
import 'dart:io';
import 'dart:async';
import 'package:video_thumbnail/video_thumbnail.dart';
import '../models/clip_search_entry.dart';
import 'clip_player_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedDuration = 30;
  final List<int> _durations = [15, 30, 60, 120];
  final ScreenRecordingService _recordingService = ScreenRecordingService();
  final OcrService _ocrService = OcrService();
  bool _isRecording = false;
  List<FileSystemEntity> _recentClips = [];
  StreamSubscription? _overlaySubscription;

  @override
  void initState() {
    super.initState();
    try {
      _overlaySubscription = FlutterOverlayWindow.overlayListener.listen((event) {
        if (event == "SAVE_CLIP" && _isRecording) {
          _saveCurrentClip();
        }
      });
    } catch (e) {
      debugPrint("Listener error: $e");
    }
    _loadRecentClips();
  }

  Future<void> _loadRecentClips() async {
    final dir = await getExternalStorageDirectory();
    if (dir == null) return;
    
    final files = dir.listSync();
    final mp4Files = files.where((f) => f.path.endsWith('.mp4')).toList();
    mp4Files.sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
    
    if (mounted) {
      setState(() {
        _recentClips = mp4Files.take(3).toList();
      });
    }
  }

  @override
  void dispose() {
    _overlaySubscription?.cancel();
    _ocrService.dispose();
    super.dispose();
  }

  Future<void> _saveCurrentClip() async {
    final dateStr = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '_')
        .replaceAll('-', '_')
        .replaceAll('T', '_')
        .split('.')
        .first;
    // Removing the seconds from the timestamp to match example: Clip_2026_03_10_22_45
    final formattedDate = dateStr.substring(0, dateStr.lastIndexOf('_'));
    final defaultName = 'Clip_$formattedDate';
    final TextEditingController nameController = TextEditingController(text: defaultName);

    final String? result = await showDialog<String>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Save Clip', style: TextStyle(fontWeight: FontWeight.bold)),
          content: TextField(
            controller: nameController,
            autofocus: true,
            decoration: InputDecoration(
              hintText: 'Enter clip name',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              filled: true,
            ),
          ),
          actionsPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final name = nameController.text.trim();
                Navigator.pop(context, name.isEmpty ? defaultName : name);
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    );

    if (result != null && result.isNotEmpty) {
      final fileName = result.endsWith('.mp4') ? result : '$result.mp4';
      await _performSaveClip(fileName);
    }
  }

  Future<void> _performSaveClip(String fileName) async {
    final dir = await getExternalStorageDirectory();
    if (dir == null) return;
    final path = '${dir.path}/$fileName';
    
    final startPtsSeconds = await _recordingService.saveClip(path);
    if (mounted) {
      if (startPtsSeconds != null) {
        // Trigger post-save OCR processing
        // We run this in the background but provide snackbar feedback when done
        // We no longer call processVideoFile here because indexing is now done LIVE during recording
        _ocrService.saveEntriesForClip(path, startPtsSeconds, _selectedDuration);
        
        _loadRecentClips();
        
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Clip saved and indexed!')),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to save clip')),
        );
      }
    }
  }

  String _timeAgo(DateTime dateTime) {
    final difference = DateTime.now().difference(dateTime);
    if (difference.inDays > 0) return '${difference.inDays} days ago';
    if (difference.inHours > 0) return '${difference.inHours} hours ago';
    if (difference.inMinutes > 0) return '${difference.inMinutes} mins ago';
    return 'Just now';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('SnapReplay', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 24)),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const SettingsScreen()),
              );
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Status Section (Center Card)
            Card(
              elevation: 4,
              shadowColor: Colors.black12,
              color: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: ShapeDecoration(
                        color: _isRecording ? Colors.red.withOpacity(0.1) : Colors.green.withOpacity(0.1),
                        shape: const StadiumBorder(),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.circle, size: 10, color: _isRecording ? Colors.red : Colors.green),
                          const SizedBox(width: 6),
                          Text(
                            _isRecording ? 'RECORDING' : 'STATUS',
                            style: TextStyle(
                              color: _isRecording ? Colors.red : Colors.green,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _isRecording ? 'Buffering Background' : 'Ready to Record',
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.black87),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _isRecording ? 'Capturing frames & indexing...' : 'Tap start to begin background buffering',
                      style: const TextStyle(fontSize: 14, color: Colors.black54),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 32),

            // Buffer Duration Selector
            const Text(
              'BUFFER DURATION',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.black54, letterSpacing: 1.2),
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final itemWidth = constraints.maxWidth / _durations.length;
                return GestureDetector(
                  onPanUpdate: (details) {
                    final dx = details.localPosition.dx;
                    final index = (dx / itemWidth).floor().clamp(0, _durations.length - 1);
                    if (_durations[index] != _selectedDuration) {
                      setState(() => _selectedDuration = _durations[index]);
                      _recordingService.updateDuration(_durations[index]);
                    }
                  },
                  child: Container(
                    height: 54,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade200,
                      borderRadius: BorderRadius.circular(27),
                    ),
                    child: Stack(
                      children: [
                        AnimatedPositioned(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeOutCubic,
                          left: _durations.indexOf(_selectedDuration) * itemWidth,
                          width: itemWidth,
                          top: 0,
                          bottom: 0,
                          child: Container(
                            margin: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(23),
                              boxShadow: const [
                                BoxShadow(color: Colors.black12, blurRadius: 4, offset: Offset(0, 2)),
                              ],
                            ),
                          ),
                        ),
                        Row(
                          children: _durations.map((d) {
                            final isSelected = d == _selectedDuration;
                            return Expanded(
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  setState(() => _selectedDuration = d);
                                  _recordingService.updateDuration(d);
                                },
                                child: Center(
                                  child: AnimatedDefaultTextStyle(
                                    duration: const Duration(milliseconds: 300),
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                      color: isSelected ? const Color(0xFFFF5A00) : Colors.grey.shade500,
                                      fontFamily: 'Roboto',
                                    ),
                                    child: Text('${d}s'),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 32),

            // Primary Action Button
            ElevatedButton.icon(
              onPressed: () async {
                if (_isRecording) {
                  try {
                    await FlutterOverlayWindow.closeOverlay();
                  } catch (e) {
                    debugPrint('Overlay already closed or error: $e');
                  }
                  await _recordingService.stopRecording();
                  await _ocrService.stopLiveOcr();
                  setState(() => _isRecording = false);
                } else {
                  // Permission Handling for Android 13+ (SDK 33) and below
                  bool hasStoragePermission = false;
                  
                  // In Android 13+, Permission.storage will always return denied.
                  // We need to request photos, videos for media access.
                  if (Platform.isAndroid) {
                    // We check if we are on Android 13 or higher (SDK 33)
                    // Note: permission_handler handles SDK version checks internally if we request specific permissions
                    
                    final statusPhotos = await Permission.photos.request();
                    final statusVideos = await Permission.videos.request();
                    final statusAudio = await Permission.audio.request();
                    final statusMic = await Permission.microphone.request();
                    final statusNotification = await Permission.notification.request();
                    
                    // Also request legacy storage for older devices
                    final statusStorage = await Permission.storage.request();
                    
                    hasStoragePermission = ((statusPhotos.isGranted && statusVideos.isGranted) || statusStorage.isGranted) && statusMic.isGranted;
                    
                    // Notification is not strictly required for storage but good for foreground service transparency
                  }

                  if (hasStoragePermission) {
                    bool overlayGranted = await FlutterOverlayWindow.isPermissionGranted();
                    if (!overlayGranted) {
                      await FlutterOverlayWindow.requestPermission();
                      overlayGranted = await FlutterOverlayWindow.isPermissionGranted();
                    }
                    if (overlayGranted) {
                        bool started = await _recordingService.startRecording(_selectedDuration);
                        if (started) {
                          _ocrService.clearTempResults();
                          _ocrService.startLiveOcr(_recordingService.frameStream, "");
                          
                          await FlutterOverlayWindow.showOverlay(
                            height: 150,
                            width: 150,
                            alignment: OverlayAlignment.centerRight,
                          );
                          setState(() => _isRecording = true);
                        }
                    } else {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Overlay permission needed to show save button.')),
                        );
                      }
                    }
                  } else {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Storage/Media permissions are required to save clips.')),
                      );
                    }
                  }
                }
              },
              icon: Icon(_isRecording ? Icons.stop_circle : Icons.play_arrow, size: 28),
              label: Text(
                _isRecording ? 'Stop Recording' : 'Start Background Recording',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 20),
                backgroundColor: _isRecording ? Colors.red.shade600 : const Color(0xFFFF5A00),
                foregroundColor: Colors.white,
                elevation: 4,
                shadowColor: const Color(0xFFFF5A00).withOpacity(0.5),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              ),
            ),
            const SizedBox(height: 16),

            // Secondary Button
            OutlinedButton.icon(
              onPressed: () async {
                if (!_isRecording) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Not recording! Start recording first.')),
                  );
                  return;
                }
                await _saveCurrentClip();
              },
              icon: const Icon(Icons.bookmark_outline, color: Colors.black87),
              label: const Text(
                'Save Last Clip',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87),
              ),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 18),
                backgroundColor: Colors.white,
                side: BorderSide(color: Colors.grey.shade300, width: 2),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              ),
            ),
            const SizedBox(height: 32),

            // Recent Clips Section
            if (_recentClips.isNotEmpty) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Recent Clips',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87),
                  ),
                  TextButton(
                    onPressed: () {
                      // Handled by the bottom nav, we can't easily push the index from here without callbacks
                      // A proper implementation would use a PageController or similar, but for now it's just visual
                    },
                    child: const Text('See All', style: TextStyle(color: Color(0xFFFF5A00))),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 120,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: _recentClips.length,
                  itemBuilder: (context, index) {
                    final clip = _recentClips[index];
                    final stat = clip.statSync();
                    final modified = stat.modified;
                    
                    return GestureDetector(
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => ClipPlayerScreen(videoPath: clip.path),
                          ),
                        ).then((_) => _loadRecentClips());
                      },
                      child: Container(
                        width: 160,
                        margin: const EdgeInsets.only(right: 16),
                        decoration: BoxDecoration(
                          color: Colors.black87,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: const [
                            BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 3)),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              FutureBuilder<String?>(
                                future: VideoThumbnail.thumbnailFile(
                                  video: clip.path,
                                  thumbnailPath: (tempDir).path,
                                  imageFormat: ImageFormat.JPEG,
                                  maxWidth: 160,
                                  quality: 25,
                                ),
                                builder: (context, snapshot) {
                                  if (snapshot.hasData && snapshot.data != null) {
                                    return Image.file(File(snapshot.data!), fit: BoxFit.cover, opacity: const AlwaysStoppedAnimation(0.8));
                                  }
                                  return const Center(child: Icon(Icons.video_camera_back, color: Colors.white38, size: 40));
                                },
                              ),
                              const Center(
                                child: Icon(Icons.play_circle_fill, color: Colors.white, size: 36),
                              ),
                              Positioned(
                                bottom: 8,
                                left: 8,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.black54,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text('${_selectedDuration}s', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                                ),
                              ),
                              Positioned(
                                bottom: 8,
                                right: 8,
                                child: Text(
                                  _timeAgo(modified),
                                  style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold, shadows: [Shadow(blurRadius: 2, color: Colors.black)]),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 120), // Extra padding for the floating bottom navigation bar
            ],
          ],
        ),
      ),
    );
  }

  void _openSearchDrawer(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => SearchDrawer(
        onResultTap: (path, timestamp) {
          Navigator.pop(context);
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => ClipPlayerScreen(videoPath: path),
            ),
          );
        },
      ),
    );
  }
  late final Directory tempDir;
  
  @override
  void didChangeDependencies() async {
    super.didChangeDependencies();
    tempDir = await getTemporaryDirectory();
  }
}
