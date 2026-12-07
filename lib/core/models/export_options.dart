enum PdfQuality {
  low(maxDimension: 1240, jpegQuality: 68),
  medium(maxDimension: 1754, jpegQuality: 82),
  high(maxDimension: 2480, jpegQuality: 92);

  const PdfQuality({
    required this.maxDimension,
    required this.jpegQuality,
  });

  final int maxDimension;
  final int jpegQuality;
}

enum PaperSizeOption {
  a4,
  auto,
}

class ExportOptions {
  const ExportOptions({
    required this.title,
    this.quality = PdfQuality.medium,
    this.paperSize = PaperSizeOption.a4,
  });

  final String title;
  final PdfQuality quality;
  final PaperSizeOption paperSize;
}
