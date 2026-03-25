import 'dart:io';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:share_plus/share_plus.dart';
import '../services/search_database_service.dart';
import '../models/clip_search_entry.dart';
import '../widgets/search_drawer.dart';

class ClipPlayerScreen extends StatefulWidget {
  final String videoPath;

  const ClipPlayerScreen({super.key, required this.videoPath});

  @override
  State<ClipPlayerScreen> createState() => _ClipPlayerScreenState();
}

class _ClipPlayerScreenState extends State<ClipPlayerScreen> {
  late VideoPlayerController _controller;
  bool _initialized = false;
  bool _showControls = true;
  bool _isMuted = false;
  bool _isVerticalFullscreen = false;
  
  Map<String, dynamic>? _fileInfo;
  List<ClipSearchEntry> _highlights = [];

  @override
  void initState() {
    super.initState();
    _loadFileInfo();
    _loadHighlights();
    _controller = VideoPlayerController.file(File(widget.videoPath))
      ..initialize().then((_) {
        setState(() {
          _initialized = true;
          _controller.play();
        });
      }).catchError((error) {
        debugPrint("Video initialization error: $error");
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error loading video: $error')),
          );
        }
      });
    
    _controller.addListener(() {
      if (mounted) setState(() {});
    });
  }

  Future<void> _loadFileInfo() async {
    final file = File(widget.videoPath);
    final stat = await file.stat();
    final sizeMb = stat.size / (1024 * 1024);
    final fileName = widget.videoPath.split(Platform.pathSeparator).last;
    
    setState(() {
      _fileInfo = {
        'name': fileName,
        'size': '${sizeMb.toStringAsFixed(1)} MB',
        'date': '${stat.modified.day} ${_getMonth(stat.modified.month)}, ${stat.modified.year}',
      };
    });
  }

  String _getMonth(int month) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return months[month - 1];
  }

  Future<void> _loadHighlights() async {
    // Load all OCR entries for this clip as "highlights"
    final results = await SearchDatabaseService.instance.search(widget.videoPath, "");
    setState(() => _highlights = results);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, "0");
    String twoDigitMinutes = twoDigits(duration.inMinutes.remainder(60));
    String twoDigitSeconds = twoDigits(duration.inSeconds.remainder(60));
    return "$twoDigitMinutes:$twoDigitSeconds";
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Clip Player'),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_outlined),
            onPressed: () => Share.shareXFiles([XFile(widget.videoPath)]),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // YouTube Style Player Section
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeInOut,
              height: _isVerticalFullscreen 
                  ? MediaQuery.of(context).size.height * 0.7 
                  : MediaQuery.of(context).size.width * 9/11,
              width: double.infinity,
              margin: EdgeInsets.symmetric(horizontal: _isVerticalFullscreen ? 0 : 12),
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(_isVerticalFullscreen ? 0 : 24),
                boxShadow: _isVerticalFullscreen ? [] : [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.2),
                    blurRadius: 20,
                    offset: const Offset(0, 10),
                  )
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: _initialized
                  ? Stack(
                      alignment: Alignment.center,
                      children: [
                        GestureDetector(
                          onTap: () => setState(() => _showControls = !_showControls),
                          child: Center(
                            child: AspectRatio(
                              aspectRatio: _controller.value.aspectRatio,
                              child: VideoPlayer(_controller),
                            ),
                          ),
                        ),
                        _buildOverlayControls(),
                      ],
                    )
                  : const Center(child: CircularProgressIndicator(color: Colors.white)),
            ),
            
            _buildVideoInfo(),
            _buildActionSection(),
            const SizedBox(height: 24),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openSearchDrawer(context),
        icon: const Icon(Icons.auto_awesome),
        label: const Text('AI Search'),
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Colors.white,
      ),
    );
  }

  Widget _buildOverlayControls() {
    return AnimatedOpacity(
      opacity: _showControls ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 300),
      child: GestureDetector(
        onTap: () => setState(() => _showControls = !_showControls),
        child: Container(
          color: Colors.black38,
          child: Column(
            children: [
              // Center Controls
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _circleButton(Icons.replay_10, () => _seekRelative(-10)),
                    _playPauseButton(),
                    _circleButton(Icons.forward_10, () => _seekRelative(10)),
                  ],
                ),
              ),
              // Bottom Progress & Timeline
              _buildBottomControls(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _playPauseButton() {
    return GestureDetector(
      onTap: () {
        setState(() {
          _controller.value.isPlaying ? _controller.pause() : _controller.play();
        });
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.2),
          shape: BoxShape.circle,
        ),
        child: Icon(
          _controller.value.isPlaying ? Icons.pause : Icons.play_arrow,
          color: Colors.white,
          size: 48,
        ),
      ),
    );
  }

  Widget _circleButton(IconData icon, VoidCallback onTap) {
    return IconButton(
      icon: Icon(icon, color: Colors.white, size: 32),
      onPressed: onTap,
    );
  }

  Widget _buildBottomControls() {
    final current = _controller.value.position;
    final total = _controller.value.duration;
    
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Timeline with Highlights
          _buildTimeline(current, total),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${_formatDuration(current)} / ${_formatDuration(total)}',
                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
              ),
              Row(
                children: [
                  IconButton(
                    icon: Icon(_isMuted ? Icons.volume_off : Icons.volume_up, color: Colors.white, size: 20),
                    onPressed: () {
                      setState(() {
                        _isMuted = !_isMuted;
                        _controller.setVolume(_isMuted ? 0 : 1);
                      });
                    },
                  ),
                  IconButton(
                    icon: Icon(
                      _isVerticalFullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
                      color: Colors.white,
                      size: 20,
                    ),
                    onPressed: () {
                      setState(() {
                        _isVerticalFullscreen = !_isVerticalFullscreen;
                      });
                    },
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTimeline(Duration current, Duration total) {
    return Stack(
      alignment: Alignment.centerLeft,
      children: [
        VideoProgressIndicator(
          _controller,
          allowScrubbing: true,
          colors: VideoProgressColors(
            playedColor: Theme.of(context).colorScheme.primary,
            bufferedColor: Colors.white24,
            backgroundColor: Colors.white10,
          ),
          padding: const EdgeInsets.symmetric(vertical: 12),
        ),
        // Highlight Markers
        if (total.inMilliseconds > 0)
          ..._highlights.map((h) {
            final position = h.timestamp * 1000 / total.inMilliseconds;
            return Positioned(
              left: (MediaQuery.of(context).size.width - 56) * position.clamp(0.0, 1.0),
              child: GestureDetector(
                onTap: () => _controller.seekTo(Duration(milliseconds: (h.timestamp * 1000).toInt())),
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    color: Colors.orangeAccent,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildVideoInfo() {
    if (_fileInfo == null) return const SizedBox();
    
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _fileInfo!['name'],
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _infoItem(Icons.timer_outlined, 'Duration', _formatDuration(_controller.value.duration)),
                _infoItem(Icons.sd_storage_outlined, 'Size', _fileInfo!['size']),
                _infoItem(Icons.calendar_today_outlined, 'Recorded', _fileInfo!['date']),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoItem(IconData icon, String label, String value) {
    return Column(
      children: [
        Icon(icon, size: 20, color: Colors.grey.shade600),
        const SizedBox(height: 8),
        Text(label, style: TextStyle(fontSize: 12, color: Colors.grey.shade500)),
        const SizedBox(height: 4),
        Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
      ],
    );
  }

  Widget _buildActionSection() {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Smart Replay Features',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 12),
          Text(
            'Tap "AI Search" to find specific moments, or use the timeline markers to jump between highlights.',
            style: TextStyle(color: Colors.grey),
          ),
        ],
      ),
    );
  }

  void _seekRelative(int seconds) {
    final current = _controller.value.position;
    final target = current + Duration(seconds: seconds);
    _controller.seekTo(target);
  }

  void _openSearchDrawer(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => SearchDrawer(
        videoPath: widget.videoPath,
        onResultTap: (path, timestamp) {
          _controller.seekTo(Duration(milliseconds: (timestamp * 1000).toInt()));
          _controller.play();
          Navigator.pop(context);
        },
      ),
    );
  }
}
