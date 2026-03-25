class ClipSearchEntry {
  final int? id;
  final String clipId;
  final String text;
  final double timestamp;

  ClipSearchEntry({this.id, required this.clipId, required this.text, required this.timestamp});

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'clipId': clipId,
      'text': text,
      'timestamp': timestamp,
    };
  }

  factory ClipSearchEntry.fromMap(Map<String, dynamic> map) {
    return ClipSearchEntry(
      id: map['id'] as int?,
      clipId: map['clipId'] as String,
      text: map['text'] as String,
      timestamp: map['timestamp'] as double,
    );
  }
}
