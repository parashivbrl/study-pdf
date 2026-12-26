class LibraryDocument {
  const LibraryDocument({
    required this.id,
    required this.title,
    required this.fileName,
    required this.byteLength,
    required this.importedAt,
    required this.lastOpenedAt,
    this.pageCount = 0,
    this.lastPage = 1,
  });

  final String id;
  final String title;
  final String fileName;
  final int byteLength;
  final DateTime importedAt;
  final DateTime lastOpenedAt;
  final int pageCount;
  final int lastPage;

  double get progress {
    if (pageCount <= 0) return 0;
    return (lastPage / pageCount).clamp(0, 1);
  }

  LibraryDocument copyWith({
    String? title,
    DateTime? lastOpenedAt,
    int? pageCount,
    int? lastPage,
  }) {
    return LibraryDocument(
      id: id,
      title: title ?? this.title,
      fileName: fileName,
      byteLength: byteLength,
      importedAt: importedAt,
      lastOpenedAt: lastOpenedAt ?? this.lastOpenedAt,
      pageCount: pageCount ?? this.pageCount,
      lastPage: lastPage ?? this.lastPage,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'fileName': fileName,
    'byteLength': byteLength,
    'importedAt': importedAt.toIso8601String(),
    'lastOpenedAt': lastOpenedAt.toIso8601String(),
    'pageCount': pageCount,
    'lastPage': lastPage,
  };

  factory LibraryDocument.fromJson(Map<String, dynamic> json) {
    return LibraryDocument(
      id: json['id'] as String,
      title: json['title'] as String,
      fileName: json['fileName'] as String,
      byteLength: json['byteLength'] as int? ?? 0,
      importedAt: DateTime.parse(json['importedAt'] as String),
      lastOpenedAt: DateTime.parse(json['lastOpenedAt'] as String),
      pageCount: json['pageCount'] as int? ?? 0,
      lastPage: json['lastPage'] as int? ?? 1,
    );
  }
}
