import CoreImage
import Flutter
import PDFKit
import UIKit
import Vision
import VisionKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var nativeBridge: DocSnapNativeBridge?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let bridge = DocSnapNativeBridge(messenger: engineBridge.applicationRegistrar.messenger())
    self.nativeBridge = bridge
  }
}

/// Native iOS bridge using Apple VisionKit (camera scanning), Vision + CoreImage
/// (4-corner crop on Gallery images & high-speed document filters), and PDFKit (offline PDF viewer).
final class DocSnapNativeBridge: NSObject, VNDocumentCameraViewControllerDelegate {
  private let channelName = "com.docscan.docsnap/native_scanner"
  private let ciContext = CIContext(options: [.useSoftwareRenderer: false])
  private let processingQueue = DispatchQueue(label: "com.docscan.docsnap.processing", qos: .userInitiated)
  private var pendingScanResult: FlutterResult?

  init(messenger: FlutterBinaryMessenger) {
    super.init()
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call: call, result: result)
    }
  }

  private func handle(call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]

    switch call.method {
    case "scanDocument":
      startVisionKitScan(result: result)

    case "detectAndCropGalleryImage":
      guard let inputPath = args["inputPath"] as? String else {
        result(FlutterError(code: "INVALID_ARGS", message: "inputPath is required", details: nil))
        return
      }
      processingQueue.async { [weak self] in
        let outputPath = self?.detectAndCropDocument(inputPath: inputPath) ?? inputPath
        DispatchQueue.main.async { result(outputPath) }
      }

    case "processImage":
      guard let inputPath = args["inputPath"] as? String,
            let outputPath = args["outputPath"] as? String else {
        result(FlutterError(code: "INVALID_ARGS", message: "inputPath and outputPath are required", details: nil))
        return
      }
      let filter = args["filter"] as? String ?? "original"
      let rotationQuarterTurns = args["rotationQuarterTurns"] as? Int ?? 0
      let maxDimension = args["maxDimension"] as? Int ?? 2048
      let jpegQuality = args["jpegQuality"] as? Int ?? 85

      processingQueue.async { [weak self] in
        guard let self = self else { return }
        do {
          let processed = try self.processImage(
            inputPath: inputPath,
            outputPath: outputPath,
            filter: filter,
            rotationQuarterTurns: rotationQuarterTurns,
            maxDimension: maxDimension,
            jpegQuality: jpegQuality
          )
          DispatchQueue.main.async { result(processed) }
        } catch {
          DispatchQueue.main.async {
            result(FlutterError(code: "PROCESS_ERROR", message: error.localizedDescription, details: nil))
          }
        }
      }

    case "createThumbnail":
      guard let inputPath = args["inputPath"] as? String,
            let outputPath = args["outputPath"] as? String else {
        result(FlutterError(code: "INVALID_ARGS", message: "inputPath and outputPath are required", details: nil))
        return
      }
      let maxDimension = args["maxDimension"] as? Int ?? 360
      processingQueue.async { [weak self] in
        guard let self = self else { return }
        do {
          let path = try self.createThumbnail(inputPath: inputPath, outputPath: outputPath, maxDimension: maxDimension)
          DispatchQueue.main.async { result(path) }
        } catch {
          DispatchQueue.main.async {
            result(FlutterError(code: "THUMBNAIL_ERROR", message: error.localizedDescription, details: nil))
          }
        }
      }

    case "getPdfPageCount":
      guard let pdfPath = args["pdfPath"] as? String else {
        result(FlutterError(code: "INVALID_ARGS", message: "pdfPath is required", details: nil))
        return
      }
      processingQueue.async {
        let count = PDFDocument(url: URL(fileURLWithPath: pdfPath))?.pageCount ?? 0
        DispatchQueue.main.async { result(count) }
      }

    case "renderPdfPage":
      guard let pdfPath = args["pdfPath"] as? String else {
        result(FlutterError(code: "INVALID_ARGS", message: "pdfPath is required", details: nil))
        return
      }
      let pageIndex = args["pageIndex"] as? Int ?? 0
      let targetWidth = args["targetWidth"] as? Int ?? 1200
      processingQueue.async { [weak self] in
        guard let self = self else { return }
        if let data = self.renderPdfPage(pdfPath: pdfPath, pageIndex: pageIndex, targetWidth: targetWidth) {
          DispatchQueue.main.async { result(FlutterStandardTypedData(bytes: data)) }
        } else {
          DispatchQueue.main.async {
            result(FlutterError(code: "PDF_RENDER_ERROR", message: "Failed to render PDF page", details: nil))
          }
        }
      }

    case "saveToDownloads":
      guard let pdfPath = args["pdfPath"] as? String else {
        result(FlutterError(code: "INVALID_ARGS", message: "pdfPath is required", details: nil))
        return
      }
      let displayName = args["displayName"] as? String ?? "DocSnap.pdf"
      processingQueue.async { [weak self] in
        guard let self = self else { return }
        do {
          let saved = try self.saveToFilesDocuments(pdfPath: pdfPath, displayName: displayName)
          DispatchQueue.main.async { result(saved) }
        } catch {
          DispatchQueue.main.async {
            result(FlutterError(code: "SAVE_FILES_ERROR", message: error.localizedDescription, details: nil))
          }
        }
      }

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - VisionKit Camera Scanner

  private func startVisionKitScan(result: @escaping FlutterResult) {
    guard VNDocumentCameraViewController.isSupported else {
      result(FlutterError(code: "VISIONKIT_UNSUPPORTED", message: "Document camera is not supported on this device.", details: nil))
      return
    }
    guard pendingScanResult == nil else {
      result(FlutterError(code: "SCAN_IN_PROGRESS", message: "A scan session is already active.", details: nil))
      return
    }
    guard let presenter = topViewController() else {
      result(FlutterError(code: "NO_PRESENTER", message: "Unable to locate root view controller.", details: nil))
      return
    }

    pendingScanResult = result
    let scanner = VNDocumentCameraViewController()
    scanner.delegate = self
    presenter.present(scanner, animated: true)
  }

  func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
    controller.dismiss(animated: true) { [weak self] in
      self?.pendingScanResult?([])
      self?.pendingScanResult = nil
    }
  }

  func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
    controller.dismiss(animated: true) { [weak self] in
      self?.pendingScanResult?(FlutterError(code: "VISIONKIT_ERROR", message: error.localizedDescription, details: nil))
      self?.pendingScanResult = nil
    }
  }

  func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
    let pageCount = scan.pageCount
    let images = (0..<pageCount).map { scan.imageOfPage(at: $0) }
    controller.dismiss(animated: true) { [weak self] in
      guard let self = self else { return }
      self.processingQueue.async {
        let sessionDir = FileManager.default.temporaryDirectory
          .appendingPathComponent("scan_sessions", isDirectory: true)
          .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: sessionDir, withIntermediateDirectories: true)

        var paths: [String] = []
        for (idx, image) in images.enumerated() {
          let fileUrl = sessionDir.appendingPathComponent("page_\(idx).jpg")
          if let data = image.jpegData(compressionQuality: 0.94) {
            try? data.write(to: fileUrl)
            paths.append(fileUrl.path)
          }
        }
        DispatchQueue.main.async {
          self.pendingScanResult?(paths)
          self.pendingScanResult = nil
        }
      }
    }
  }

  // MARK: - Vision 4-Corner Detection & Perspective Correction for Gallery Images

  private func detectAndCropDocument(inputPath: String) -> String {
    guard let uiImage = UIImage(contentsOfFile: inputPath),
          let normalized = normalizeOrientation(uiImage),
          let cgImage = normalized.cgImage else {
      return inputPath
    }

    let request = VNDetectRectanglesRequest()
    request.maximumObservations = 1
    request.minimumConfidence = 0.6
    request.minimumAspectRatio = 0.25
    request.quadratureTolerance = 35.0

    let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
    try? handler.perform([request])

    guard let rect = request.results?.first else {
      return inputPath
    }

    let ciImage = CIImage(cgImage: cgImage)
    let w = ciImage.extent.width
    let h = ciImage.extent.height
    guard let perspective = CIFilter(name: "CIPerspectiveCorrection") else {
      return inputPath
    }
    perspective.setValue(ciImage, forKey: kCIInputImageKey)
    perspective.setValue(CIVector(x: rect.topLeft.x * w, y: rect.topLeft.y * h), forKey: "inputTopLeft")
    perspective.setValue(CIVector(x: rect.topRight.x * w, y: rect.topRight.y * h), forKey: "inputTopRight")
    perspective.setValue(CIVector(x: rect.bottomLeft.x * w, y: rect.bottomLeft.y * h), forKey: "inputBottomLeft")
    perspective.setValue(CIVector(x: rect.bottomRight.x * w, y: rect.bottomRight.y * h), forKey: "inputBottomRight")

    guard let outputCI = perspective.outputImage,
          let outCG = ciContext.createCGImage(outputCI, from: outputCI.extent),
          let data = UIImage(cgImage: outCG).jpegData(compressionQuality: 0.94) else {
      return inputPath
    }

    let outDir = FileManager.default.temporaryDirectory
      .appendingPathComponent("scan_sessions", isDirectory: true)
    try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
    let outUrl = outDir.appendingPathComponent("gallery_crop_\(UUID().uuidString).jpg")
    do {
      try data.write(to: outUrl)
      return outUrl.path
    } catch {
      return inputPath
    }
  }

  // MARK: - CoreImage Fast Document Filters & Resize

  private func processImage(
    inputPath: String,
    outputPath: String,
    filter: String,
    rotationQuarterTurns: Int,
    maxDimension: Int,
    jpegQuality: Int
  ) throws -> [String: Any] {
    guard let uiImage = UIImage(contentsOfFile: inputPath),
          let upright = normalizeOrientation(uiImage),
          let cgImage = upright.cgImage else {
      throw NSError(domain: "DocSnap", code: 100, userInfo: [NSLocalizedDescriptionKey: "Failed to load image"])
    }

    var ci = CIImage(cgImage: cgImage)

    // Rotate clockwise by quarterTurns * 90°
    let turns = ((rotationQuarterTurns % 4) + 4) % 4
    if turns != 0 {
      let radians = -CGFloat(turns) * .pi / 2.0
      ci = ci.transformed(by: CGAffineTransform(rotationAngle: radians))
      ci = ci.transformed(by: CGAffineTransform(translationX: -ci.extent.origin.x, y: -ci.extent.origin.y))
    }

    // Scale down to maxDimension preserving aspect ratio
    let maxSide = max(ci.extent.width, ci.extent.height)
    if maxSide > CGFloat(maxDimension) {
      let scale = CGFloat(maxDimension) / maxSide
      ci = ci.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
      ci = ci.transformed(by: CGAffineTransform(translationX: -ci.extent.origin.x, y: -ci.extent.origin.y))
    }

    // Apply document filter
    switch filter {
    case "contrast":
      if let colorControls = CIFilter(name: "CIColorControls") {
        colorControls.setValue(ci, forKey: kCIInputImageKey)
        colorControls.setValue(1.32, forKey: kCIInputContrastKey)
        colorControls.setValue(0.02, forKey: kCIInputBrightnessKey)
        colorControls.setValue(1.12, forKey: kCIInputSaturationKey)
        if let out = colorControls.outputImage { ci = out }
      }
      if let sharpen = CIFilter(name: "CISharpenLuminance") {
        sharpen.setValue(ci, forKey: kCIInputImageKey)
        sharpen.setValue(0.45, forKey: kCIInputSharpnessKey)
        if let out = sharpen.outputImage { ci = out }
      }

    case "bw":
      if let mono = CIFilter(name: "CIColorControls") {
        mono.setValue(ci, forKey: kCIInputImageKey)
        mono.setValue(0.0, forKey: kCIInputSaturationKey)
        mono.setValue(1.85, forKey: kCIInputContrastKey)
        mono.setValue(0.14, forKey: kCIInputBrightnessKey)
        if let out = mono.outputImage { ci = out }
      }
      if let sharpen = CIFilter(name: "CISharpenLuminance") {
        sharpen.setValue(ci, forKey: kCIInputImageKey)
        sharpen.setValue(0.6, forKey: kCIInputSharpnessKey)
        if let out = sharpen.outputImage { ci = out }
      }

    default:
      break
    }

    guard let renderedCG = ciContext.createCGImage(ci, from: ci.extent),
          let jpegData = UIImage(cgImage: renderedCG).jpegData(
            compressionQuality: CGFloat(max(40, min(100, jpegQuality))) / 100.0
          ) else {
      throw NSError(domain: "DocSnap", code: 101, userInfo: [NSLocalizedDescriptionKey: "Failed to encode JPEG"])
    }

    let outUrl = URL(fileURLWithPath: outputPath)
    try FileManager.default.createDirectory(at: outUrl.deletingLastPathComponent(), withIntermediateDirectories: true)
    try jpegData.write(to: outUrl)

    return [
      "path": outUrl.path,
      "width": renderedCG.width,
      "height": renderedCG.height,
      "sizeBytes": jpegData.count
    ]
  }

  private func createThumbnail(inputPath: String, outputPath: String, maxDimension: Int) throws -> String {
    let result = try processImage(
      inputPath: inputPath,
      outputPath: outputPath,
      filter: "original",
      rotationQuarterTurns: 0,
      maxDimension: maxDimension,
      jpegQuality: 78
    )
    return result["path"] as? String ?? outputPath
  }

  // MARK: - PDFKit Offline Page Rendering & Files App Export

  private func renderPdfPage(pdfPath: String, pageIndex: Int, targetWidth: Int) -> Data? {
    guard let doc = PDFDocument(url: URL(fileURLWithPath: pdfPath)),
          let page = doc.page(at: pageIndex) else {
      return nil
    }
    let bounds = page.bounds(for: .mediaBox)
    guard bounds.width > 0, bounds.height > 0 else { return nil }
    let width = CGFloat(max(240, min(2200, targetWidth)))
    let scale = width / bounds.width
    let size = CGSize(width: width, height: max(1, bounds.height * scale))

    let renderer = UIGraphicsImageRenderer(size: size)
    let image = renderer.image { ctx in
      UIColor.white.set()
      ctx.fill(CGRect(origin: .zero, size: size))
      ctx.cgContext.translateBy(x: 0, y: size.height)
      ctx.cgContext.scaleBy(x: scale, y: -scale)
      page.draw(with: .mediaBox, to: ctx.cgContext)
    }
    return image.jpegData(compressionQuality: 0.88)
  }

  private func saveToFilesDocuments(pdfPath: String, displayName: String) throws -> String {
    let srcUrl = URL(fileURLWithPath: pdfPath)
    let docsDir = try FileManager.default.url(
      for: .documentDirectory,
      in: .userDomainMask,
      appropriateFor: nil,
      create: true
    )
    let exportDir = docsDir.appendingPathComponent("Exported", isDirectory: true)
    try FileManager.default.createDirectory(at: exportDir, withIntermediateDirectories: true)
    let cleanName = displayName.lowercased().hasSuffix(".pdf") ? displayName : "\(displayName).pdf"
    let dstUrl = exportDir.appendingPathComponent(cleanName)
    if FileManager.default.fileExists(atPath: dstUrl.path) {
      try FileManager.default.removeItem(at: dstUrl)
    }
    try FileManager.default.copyItem(at: srcUrl, to: dstUrl)
    return "Files/DocSnap/Exported/\(cleanName)"
  }

  // MARK: - Helpers

  private func normalizeOrientation(_ image: UIImage) -> UIImage? {
    if image.imageOrientation == .up { return image }
    UIGraphicsBeginImageContextWithOptions(image.size, false, image.scale)
    image.draw(in: CGRect(origin: .zero, size: image.size))
    let normalized = UIGraphicsGetImageFromCurrentImageContext()
    UIGraphicsEndImageContext()
    return normalized
  }

  private func topViewController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let keyWindow = scenes.flatMap { $0.windows }.first { $0.isKeyWindow } ?? scenes.first?.windows.first
    var top = keyWindow?.rootViewController
    while let presented = top?.presentedViewController {
      top = presented
    }
    return top
  }
}
