import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_thumbnail/video_thumbnail.dart';
import 'package:share_plus/share_plus.dart';
import 'clip_player_screen.dart';

class SavedClipsScreen extends StatefulWidget {
  const SavedClipsScreen({super.key});

  @override
  State<SavedClipsScreen> createState() => _SavedClipsScreenState();
}

class _SavedClipsScreenState extends State<SavedClipsScreen> {
  List<FileSystemEntity> _clips = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadClips();
  }

  Future<void> _loadClips() async {
    final dir = await getExternalStorageDirectory();
    if (dir != null) {
      final items = dir.listSync().where((item) => item.path.endsWith('.mp4')).toList();
      // Sort to show newest first
      items.sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
      setState(() {
        _clips = items;
        _isLoading = false;
      });
    } else {
      setState(() => _isLoading = false);
    }
  }

  Future<String?> _getThumbnail(String path) async {
    return await VideoThumbnail.thumbnailFile(
      video: path,
      thumbnailPath: (await getTemporaryDirectory()).path,
      imageFormat: ImageFormat.JPEG,
      maxWidth: 400,
      quality: 50,
    );
  }

  String _formatFileSize(int bytes) {
    if (bytes <= 0) return "0 B";
    const suffixes = ["B", "KB", "MB", "GB", "TB"];
    var i = (bytes > 0) ? (10 * (bytes.toString().length - 1) / 3).floor() : 0;
    i = i > 4 ? 4 : i; // cap at TB
    double d = bytes / (1 << (i * 10));
    return '${d.toStringAsFixed(1)} ${suffixes[i]}';
  }

  void _deleteClip(FileSystemEntity clip) async {
    try {
      if (await clip.exists()) {
        await clip.delete();
        _loadClips(); // Refresh the list
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Clip deleted successfully')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Error deleting clip')),
        );
      }
    }
  }

  void _shareClip(FileSystemEntity clip) {
    Share.shareXFiles([XFile(clip.path)], text: 'Check out this screen recording!');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Saved Clips Gallery'),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _clips.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.video_collection_outlined, size: 80, color: Colors.grey.shade400),
                      const SizedBox(height: 16),
                      Text('No clips saved yet.', style: TextStyle(fontSize: 18, color: Colors.grey.shade600)),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
                  itemCount: _clips.length,
                  itemBuilder: (context, index) {
                    final clip = _clips[index];
                    final stat = clip.statSync();
                    final fileName = clip.path.split('/').last;
                    final dateStr = '${stat.modified.year}-${stat.modified.month.toString().padLeft(2,'0')}-${stat.modified.day.toString().padLeft(2,'0')}';
                    
                    return Card(
                      elevation: 4,
                      shadowColor: Colors.black12,
                      margin: const EdgeInsets.only(bottom: 20),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      color: Colors.white,
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => ClipPlayerScreen(videoPath: clip.path),
                            ),
                          ).then((_) => _loadClips());
                        },
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Thumbnail Area
                            SizedBox(
                              height: 180,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  FutureBuilder<String?>(
                                    future: _getThumbnail(clip.path),
                                    builder: (context, snapshot) {
                                      if (snapshot.connectionState == ConnectionState.waiting) {
                                        return const Center(child: CircularProgressIndicator());
                                      }
                                      if (snapshot.hasData && snapshot.data != null) {
                                        return Image.file(
                                          File(snapshot.data!),
                                          fit: BoxFit.cover,
                                        );
                                      }
                                      return Container(
                                        color: Colors.black26,
                                        child: const Center(child: Icon(Icons.videocam_off, size: 50, color: Colors.white54)),
                                      );
                                    },
                                  ),
                                  // Play Button Overlay
                                  Container(
                                    color: Colors.black26,
                                    child: const Center(
                                      child: Icon(Icons.play_circle_fill, size: 64, color: Colors.white70),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            // Details Area
                            Padding(
                              padding: const EdgeInsets.all(16.0),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          fileName,
                                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 8),
                                        Row(
                                          children: [
                                            const Icon(Icons.calendar_today, size: 14, color: Colors.black54),
                                            const SizedBox(width: 4),
                                            Text(dateStr, style: const TextStyle(fontSize: 14, color: Colors.black54)),
                                            const SizedBox(width: 16),
                                            const Icon(Icons.sd_storage, size: 14, color: Colors.black54),
                                            const SizedBox(width: 4),
                                            Text(_formatFileSize(stat.size), style: const TextStyle(fontSize: 14, color: Colors.black54)),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  PopupMenuButton<String>(
                                    icon: const Icon(Icons.more_vert),
                                    onSelected: (value) {
                                      if (value == 'play') {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(builder: (context) => ClipPlayerScreen(videoPath: clip.path)),
                                        ).then((_) => _loadClips());
                                      } else if (value == 'share') {
                                        _shareClip(clip);
                                      } else if (value == 'delete') {
                                        _deleteClip(clip);
                                      }
                                    },
                                    itemBuilder: (BuildContext context) => [
                                      const PopupMenuItem(value: 'play', child: Row(children: [Icon(Icons.play_arrow), SizedBox(width: 8), Text('Play')])),
                                      const PopupMenuItem(value: 'share', child: Row(children: [Icon(Icons.share), SizedBox(width: 8), Text('Share')])),
                                      const PopupMenuItem(value: 'delete', child: Row(children: [Icon(Icons.delete, color: Colors.red), SizedBox(width: 8), Text('Delete')])),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
