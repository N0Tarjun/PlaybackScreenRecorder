import 'package:flutter/material.dart';
import '../models/clip_search_entry.dart';
import '../services/search_database_service.dart';
import 'clip_player_screen.dart';

class GlobalSearchScreen extends StatefulWidget {
  const GlobalSearchScreen({super.key});

  @override
  State<GlobalSearchScreen> createState() => _GlobalSearchScreenState();
}

class _GlobalSearchScreenState extends State<GlobalSearchScreen> {
  final TextEditingController _searchController = TextEditingController();
  List<ClipSearchEntry> _searchResults = [];
  bool _isSearching = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _performGlobalSearch(String query) async {
    if (query.trim().isEmpty) {
      setState(() {
        _searchResults = [];
        _isSearching = false;
      });
      return;
    }
    
    setState(() => _isSearching = true);
    
    // We update search method dynamically here if needed or just fetch all
    // Since we don't have a specific global search method in the DB, let's add logic
    final tokens = query.trim().split(RegExp(r'\s+'));
    final whereClause = tokens.map((_) => 'text LIKE ?').join(' AND ');
    final whereArgs = tokens.map((token) => '%$token%').toList();

    final db = await SearchDatabaseService.instance.database;
    final List<Map<String, dynamic>> maps = await db.query(
      SearchDatabaseService.tableName,
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'clipId ASC, timestamp ASC',
    );
    
    final results = List.generate(maps.length, (i) => ClipSearchEntry.fromMap(maps[i]));
    
    setState(() {
      _searchResults = results;
      _isSearching = false;
    });
  }

  String _formatTimestamp(double seconds) {
    int mins = (seconds / 60).floor();
    int secs = (seconds % 60).floor();
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Global Search'),
        centerTitle: true,
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16.0),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.2),
                  blurRadius: 10,
                  offset: const Offset(0, 5),
                )
              ],
            ),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search across all saved clips...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    _searchController.clear();
                    _performGlobalSearch('');
                  },
                ),
                filled: true,
                fillColor: Colors.grey.shade200,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
              onSubmitted: (value) {
                 _performGlobalSearch(value);
              },
            ),
          ),
          Expanded(
            child: _isSearching
                ? const Center(child: CircularProgressIndicator())
                : _searchResults.isEmpty && _searchController.text.isNotEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.search_off, size: 80, color: Colors.grey.shade400),
                            const SizedBox(height: 16),
                            Text('No matches found.', style: TextStyle(fontSize: 18, color: Colors.grey.shade600)),
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(0, 8, 0, 120),
                        itemCount: _searchResults.length,
                        itemBuilder: (context, index) {
                          final entry = _searchResults[index];
                          final fileName = entry.clipId.split('/').last;
                          
                          // Optional: Add headers between different clips
                          bool showHeader = index == 0 || _searchResults[index - 1].clipId != entry.clipId;
                          
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (showHeader)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
                                  child: Text(
                                    fileName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Colors.blueAccent,
                                      fontSize: 14,
                                    ),
                                  ),
                                ),
                              ListTile(
                                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                                leading: const Icon(Icons.timelapse, color: Colors.black54),
                                title: Text(
                                  entry.text,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 16, color: Colors.black87),
                                ),
                                trailing: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: Theme.of(context).colorScheme.primaryContainer,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    _formatTimestamp(entry.timestamp),
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                                    ),
                                  ),
                                ),
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => ClipPlayerScreen(videoPath: entry.clipId),
                                    ),
                                  );
                                },
                              ),
                              const Divider(indent: 72, endIndent: 24, height: 1),
                            ],
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
