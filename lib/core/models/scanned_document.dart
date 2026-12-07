class ScannedDocument {
  const ScannedDocument({
    required this.id,
    required this.title,
    required this.pdfPath,
    required this.thumbnailPath,
    required this.pageCount,
    required this.sizeBytes,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String pdfPath;
  final String thumbnailPath;
  final int pageCount;
  final int sizeBytes;
  final DateTime createdAt;
  final DateTime updatedAt;

  ScannedDocument copyWith({
    String? title,
    String? pdfPath,
    String? thumbnailPath,
    int? pageCount,
    int? sizeBytes,
    DateTime? updatedAt,
  }) {
    return ScannedDocument(
      id: id,
      title: title ?? this.title,
      pdfPath: pdfPath ?? this.pdfPath,
      thumbnailPath: thumbnailPath ?? this.thumbnailPath,
      pageCount: pageCount ?? this.pageCount,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'title': title,
        'pdf_path': pdfPath,
        'thumbnail_path': thumbnailPath,
        'page_count': pageCount,
        'size_bytes': sizeBytes,
        'created_at': createdAt.millisecondsSinceEpoch,
        'updated_at': updatedAt.millisecondsSinceEpoch,
      };

  factory ScannedDocument.fromMap(Map<String, Object?> map) {
    return ScannedDocument(
      id: map['id'] as String,
      title: map['title'] as String,
      pdfPath: map['pdf_path'] as String,
      thumbnailPath: map['thumbnail_path'] as String,
      pageCount: map['page_count'] as int,
      sizeBytes: map['size_bytes'] as int,
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(map['updated_at'] as int),
    );
  }

  String get formattedSize {
    if (sizeBytes < 1024) return '$sizeBytes B';
    final kb = sizeBytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(0)} KB';
    final mb = kb / 1024;
    return '${mb.toStringAsFixed(2)} MB';
  }
}
