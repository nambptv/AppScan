package com.docscan.docsnap

import android.app.Activity
import android.content.Intent
import android.net.Uri
import com.google.mlkit.vision.documentscanner.GmsDocumentScannerOptions
import com.google.mlkit.vision.documentscanner.GmsDocumentScanning
import com.google.mlkit.vision.documentscanner.GmsDocumentScanningResult
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import java.io.FileOutputStream
import java.util.UUID

class MainActivity : FlutterActivity() {

    companion object {
        private const val CHANNEL = "com.docscan.docsnap/native_scanner"
        private const val REQUEST_CODE_DOCUMENT_SCAN = 4101
    }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var pendingScanResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                handleMethodCall(call, result)
            }
    }

    private fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "scanDocument" -> {
                val pageLimit = call.argument<Int>("pageLimit") ?: 50
                val allowGalleryImport = call.argument<Boolean>("allowGalleryImport") ?: true
                startMlKitScan(pageLimit, allowGalleryImport, result)
            }

            "processImage" -> {
                val inputPath = call.argument<String>("inputPath")
                val outputPath = call.argument<String>("outputPath")
                val filter = call.argument<String>("filter") ?: "original"
                val rotationQuarterTurns = call.argument<Int>("rotationQuarterTurns") ?: 0
                val maxDimension = call.argument<Int>("maxDimension") ?: 2048
                val jpegQuality = call.argument<Int>("jpegQuality") ?: 85

                if (inputPath == null || outputPath == null) {
                    result.error("INVALID_ARGS", "inputPath and outputPath are required", null)
                    return
                }

                scope.launch {
                    try {
                        val processed = withContext(Dispatchers.Default) {
                            NativeImageProcessor.processImage(
                                inputPath = inputPath,
                                outputPath = outputPath,
                                filter = filter,
                                rotationQuarterTurns = rotationQuarterTurns,
                                maxDimension = maxDimension,
                                jpegQuality = jpegQuality
                            )
                        }
                        result.success(processed)
                    } catch (e: Exception) {
                        result.error("PROCESS_ERROR", e.message, null)
                    }
                }
            }

            "createThumbnail" -> {
                val inputPath = call.argument<String>("inputPath")
                val outputPath = call.argument<String>("outputPath")
                val maxDimension = call.argument<Int>("maxDimension") ?: 360
                if (inputPath == null || outputPath == null) {
                    result.error("INVALID_ARGS", "inputPath and outputPath are required", null)
                    return
                }
                scope.launch {
                    try {
                        val path = withContext(Dispatchers.Default) {
                            NativeImageProcessor.createThumbnail(inputPath, outputPath, maxDimension)
                        }
                        result.success(path)
                    } catch (e: Exception) {
                        result.error("THUMBNAIL_ERROR", e.message, null)
                    }
                }
            }

            "detectAndCropGalleryImage" -> {
                // On Android, ML Kit Document Scanner supports Gallery import directly.
                // If user imports directly via image_picker, pass through intact.
                val inputPath = call.argument<String>("inputPath")
                result.success(inputPath)
            }

            "getPdfPageCount" -> {
                val pdfPath = call.argument<String>("pdfPath")
                if (pdfPath == null) {
                    result.error("INVALID_ARGS", "pdfPath is required", null)
                    return
                }
                scope.launch {
                    try {
                        val count = withContext(Dispatchers.IO) {
                            NativeImageProcessor.getPdfPageCount(pdfPath)
                        }
                        result.success(count)
                    } catch (e: Exception) {
                        result.error("PDF_ERROR", e.message, null)
                    }
                }
            }

            "renderPdfPage" -> {
                val pdfPath = call.argument<String>("pdfPath")
                val pageIndex = call.argument<Int>("pageIndex") ?: 0
                val targetWidth = call.argument<Int>("targetWidth") ?: 1200
                if (pdfPath == null) {
                    result.error("INVALID_ARGS", "pdfPath is required", null)
                    return
                }
                scope.launch {
                    try {
                        val bytes = withContext(Dispatchers.IO) {
                            NativeImageProcessor.renderPdfPage(pdfPath, pageIndex, targetWidth)
                        }
                        result.success(bytes)
                    } catch (e: Exception) {
                        result.error("PDF_RENDER_ERROR", e.message, null)
                    }
                }
            }

            "saveToDownloads" -> {
                val pdfPath = call.argument<String>("pdfPath")
                val displayName = call.argument<String>("displayName") ?: "DocSnap.pdf"
                if (pdfPath == null) {
                    result.error("INVALID_ARGS", "pdfPath is required", null)
                    return
                }
                scope.launch {
                    try {
                        val savedLocation = withContext(Dispatchers.IO) {
                            NativeImageProcessor.saveToDownloads(applicationContext, pdfPath, displayName)
                        }
                        result.success(savedLocation)
                    } catch (e: Exception) {
                        result.error("SAVE_DOWNLOADS_ERROR", e.message, null)
                    }
                }
            }

            else -> result.notImplemented()
        }
    }

    private fun startMlKitScan(
        pageLimit: Int,
        allowGalleryImport: Boolean,
        result: MethodChannel.Result
    ) {
        if (pendingScanResult != null) {
            result.error("SCAN_IN_PROGRESS", "A scan session is already active.", null)
            return
        }

        val options = GmsDocumentScannerOptions.Builder()
            .setGalleryImportAllowed(allowGalleryImport)
            .setPageLimit(pageLimit.coerceIn(1, 100))
            .setResultFormats(GmsDocumentScannerOptions.RESULT_FORMAT_JPEG)
            .setScannerMode(GmsDocumentScannerOptions.SCANNER_MODE_BASE)
            .build()

        val scanner = GmsDocumentScanning.getClient(options)
        pendingScanResult = result

        scanner.getStartScanIntent(this)
            .addOnSuccessListener { intentSender ->
                try {
                    startIntentSenderForResult(
                        intentSender,
                        REQUEST_CODE_DOCUMENT_SCAN,
                        null,
                        0,
                        0,
                        0
                    )
                } catch (e: Exception) {
                    pendingScanResult = null
                    result.error("LAUNCH_ERROR", "Failed to launch ML Kit scanner: ${e.message}", null)
                }
            }
            .addOnFailureListener { e ->
                pendingScanResult = null
                result.error(
                    "MLKIT_UNAVAILABLE",
                    "Google ML Kit Document Scanner unavailable (Play Services required): ${e.message}",
                    null
                )
            }
    }

    @Deprecated("Required for FlutterActivity startIntentSenderForResult bridge")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == REQUEST_CODE_DOCUMENT_SCAN) {
            val callback = pendingScanResult
            pendingScanResult = null
            if (callback == null) return

            if (resultCode != Activity.RESULT_OK || data == null) {
                callback.success(emptyList<String>())
                return
            }

            val scanResult = GmsDocumentScanningResult.fromActivityResultIntent(data)
            val pages = scanResult?.pages
            if (pages.isNullOrEmpty()) {
                callback.success(emptyList<String>())
                return
            }

            scope.launch {
                try {
                    val savedPaths = withContext(Dispatchers.IO) {
                        val sessionDir = File(cacheDir, "scan_sessions/${UUID.randomUUID()}")
                        sessionDir.mkdirs()
                        pages.mapIndexedNotNull { index, page ->
                            copyUriToFile(page.imageUri, File(sessionDir, "page_$index.jpg"))
                        }
                    }
                    callback.success(savedPaths)
                } catch (e: Exception) {
                    callback.error("COPY_ERROR", e.message, null)
                }
            }
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    private fun copyUriToFile(uri: Uri, targetFile: File): String? {
        contentResolver.openInputStream(uri)?.use { input ->
            FileOutputStream(targetFile).use { output ->
                input.copyTo(output)
            }
            return targetFile.absolutePath
        }
        return null
    }

    override fun onDestroy() {
        scope.cancel()
        super.onDestroy()
    }
}
