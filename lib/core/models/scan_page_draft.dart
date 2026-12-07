enum DocumentFilter {
  original,
  contrast,
  bw;

  String get channelValue => name;
}

class ScanPageDraft {
  ScanPageDraft({
    required this.id,
    required this.originalPath,
    this.previewPath,
    this.filter = DocumentFilter.contrast,
    this.rotationQuarterTurns = 0,
  });

  final String id;
  final String originalPath;
  String? previewPath;
  DocumentFilter filter;
  int rotationQuarterTurns;

  String get displayPath => previewPath ?? originalPath;
}
