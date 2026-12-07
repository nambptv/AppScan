import 'package:flutter/services.dart';
import '../models/scan_page_draft.dart';

class ProcessedImageResult {
  const ProcessedImageResult({
    required this.path,
    required this.width,
    required this.height,
    required this.sizeBytes,
  });

  final String path;
  final int width;
  final int height;
  final int sizeBytes;
}

class NativeScannerService {
  static const _channel = MethodChannel('com.docscan.docsnap/native_scanner');

  /// Launches Google ML Kit Document Scanner (Android) or Apple VisionKit (iOS).
  /// Returns local file paths of perspective-corrected JPEG pages.
  Future<List<String>> scanDocument({
    int pageLimit = 50,
    bool allowGalleryImport = true,
  }) async {
    final result = await _channel.invokeListMethod<String>('scanDocument', {
      'pageLimit': pageLimit,
      'allowGalleryImport': allowGalleryImport,
    });
    return result ?? const [];
  }

  /// Auto-detects 4 corners & perspective-corrects a Gallery image on iOS using Apple Vision.
  /// On Android, passes through (ML Kit Document Scanner handles gallery import natively).
  Future<String> detectAndCropGalleryImage(String inputPath) async {
    final result = await _channel.invokeMethod<String>(
      'detectAndCropGalleryImage',
      {'inputPath': inputPath},
    );
    return result ?? inputPath;
  }

  /// Fast native image filtering (Original / High Contrast / Black & White),
  /// rotation, downscaling, and JPEG compression.
  Future<ProcessedImageResult> processImage({
    required String inputPath,
    required String outputPath,
    required DocumentFilter filter,
    int rotationQuarterTurns = 0,
    int maxDimension = 1754,
    int jpegQuality = 82,
  }) async {
    final map = await _channel.invokeMapMethod<String, dynamic>('processImage', {
      'inputPath': inputPath,
      'outputPath': outputPath,
      'filter': filter.channelValue,
      'rotationQuarterTurns': rotationQuarterTurns,
      'maxDimension': maxDimension,
      'jpegQuality': jpegQuality,
    });
    if (map == null) {
      throw PlatformException(code: 'NULL_RESULT', message: 'Native image processing returned null');
    }
    return ProcessedImageResult(
      path: map['path'] as String,
      width: (map['width'] as num).toInt(),
      height: (map['height'] as num).toInt(),
      sizeBytes: (map['sizeBytes'] as num).toInt(),
    );
  }

  Future<String> createThumbnail({
    required String inputPath,
    required String outputPath,
    int maxDimension = 360,
  }) async {
    final path = await _channel.invokeMethod<String>('createThumbnail', {
      'inputPath': inputPath,
      'outputPath': outputPath,
      'maxDimension': maxDimension,
    });
    return path ?? outputPath;
  }

  Future<int> getPdfPageCount(String pdfPath) async {
    final count = await _channel.invokeMethod<int>('getPdfPageCount', {
      'pdfPath': pdfPath,
    });
    return count ?? 0;
  }

  Future<Uint8List?> renderPdfPage({
    required String pdfPath,
    required int pageIndex,
    int targetWidth = 1200,
  }) async {
    return _channel.invokeMethod<Uint8List>('renderPdfPage', {
      'pdfPath': pdfPath,
      'pageIndex': pageIndex,
      'targetWidth': targetWidth,
    });
  }

  Future<String> saveToDownloads({
    required String pdfPath,
    required String displayName,
  }) async {
    final saved = await _channel.invokeMethod<String>('saveToDownloads', {
      'pdfPath': pdfPath,
      'displayName': displayName,
    });
    return saved ?? displayName;
  }
}
