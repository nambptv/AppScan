package com.docscan.docsnap

import android.content.ContentValues
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ColorMatrix
import android.graphics.ColorMatrixColorFilter
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.pdf.PdfRenderer
import android.media.ExifInterface
import android.os.Build
import android.os.Environment
import android.os.ParcelFileDescriptor
import android.provider.MediaStore
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import kotlin.math.max
import kotlin.math.min

object NativeImageProcessor {

    /**
     * Applies one of the 3 unified document filters (original, contrast, bw),
     * rotates by quarterTurns * 90°, downscales safely to maxDimension, and writes JPEG.
     */
    fun processImage(
        inputPath: String,
        outputPath: String,
        filter: String,
        rotationQuarterTurns: Int,
        maxDimension: Int,
        jpegQuality: Int
    ): Map<String, Any> {
        val raw = decodeSampledBitmap(inputPath, maxDimension)
            ?: throw IllegalArgumentException("Failed to decode image: $inputPath")

        val exifTurns = readExifQuarterTurns(inputPath)
        val totalTurns = ((rotationQuarterTurns + exifTurns) % 4 + 4) % 4

        val rotated = if (totalTurns != 0) {
            val matrix = Matrix().apply { postRotate(totalTurns * 90f) }
            val result = Bitmap.createBitmap(raw, 0, 0, raw.width, raw.height, matrix, true)
            if (result != raw) raw.recycle()
            result
        } else {
            raw
        }

        val scaled = scaleToMaxDimension(rotated, maxDimension)
        if (scaled != rotated) rotated.recycle()

        val filtered = when (filter) {
            "contrast" -> applyHighContrastFilter(scaled)
            "bw" -> applyBlackAndWhiteFilter(scaled)
            else -> scaled
        }
        if (filtered != scaled) scaled.recycle()

        val outFile = File(outputPath)
        outFile.parentFile?.mkdirs()
        FileOutputStream(outFile).use { fos ->
            filtered.compress(Bitmap.CompressFormat.JPEG, jpegQuality.coerceIn(40, 100), fos)
        }

        val width = filtered.width
        val height = filtered.height
        filtered.recycle()

        return mapOf(
            "path" to outFile.absolutePath,
            "width" to width,
            "height" to height,
            "sizeBytes" to outFile.length()
        )
    }

    fun createThumbnail(inputPath: String, outputPath: String, maxDimension: Int = 360): String {
        val raw = decodeSampledBitmap(inputPath, maxDimension)
            ?: throw IllegalArgumentException("Failed to decode image for thumbnail: $inputPath")
        val scaled = scaleToMaxDimension(raw, maxDimension)
        if (scaled != raw) raw.recycle()

        val outFile = File(outputPath)
        outFile.parentFile?.mkdirs()
        FileOutputStream(outFile).use { fos ->
            scaled.compress(Bitmap.CompressFormat.JPEG, 78, fos)
        }
        scaled.recycle()
        return outFile.absolutePath
    }

    fun getPdfPageCount(pdfPath: String): Int {
        val file = File(pdfPath)
        if (!file.exists()) return 0
        ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY).use { fd ->
            PdfRenderer(fd).use { renderer ->
                return renderer.pageCount
            }
        }
    }

    fun renderPdfPage(pdfPath: String, pageIndex: Int, targetWidth: Int): ByteArray {
        val file = File(pdfPath)
        ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY).use { fd ->
            PdfRenderer(fd).use { renderer ->
                if (pageIndex < 0 || pageIndex >= renderer.pageCount) {
                    throw IndexOutOfBoundsException("Page $pageIndex out of bounds (${renderer.pageCount})")
                }
                renderer.openPage(pageIndex).use { page ->
                    val width = targetWidth.coerceIn(240, 2200)
                    val scale = width.toFloat() / page.width.toFloat()
                    val height = max(1, (page.height * scale).toInt())
                    val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                    val canvas = Canvas(bitmap)
                    canvas.drawColor(Color.WHITE)
                    page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)

                    val baos = ByteArrayOutputStream()
                    bitmap.compress(Bitmap.CompressFormat.JPEG, 88, baos)
                    bitmap.recycle()
                    return baos.toByteArray()
                }
            }
        }
    }

    fun saveToDownloads(context: Context, pdfPath: String, displayName: String): String {
        val srcFile = File(pdfPath)
        if (!srcFile.exists()) {
            throw IllegalArgumentException("PDF file does not exist: $pdfPath")
        }
        val cleanName = if (displayName.endsWith(".pdf", ignoreCase = true)) {
            displayName
        } else {
            "$displayName.pdf"
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, cleanName)
                put(MediaStore.Downloads.MIME_TYPE, "application/pdf")
                put(MediaStore.Downloads.RELATIVE_PATH, "${Environment.DIRECTORY_DOWNLOADS}/DocSnap")
                put(MediaStore.Downloads.IS_PENDING, 1)
            }
            val resolver = context.contentResolver
            val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: throw IllegalStateException("Unable to create Downloads entry")
            resolver.openOutputStream(uri)?.use { out ->
                FileInputStream(srcFile).use { input -> input.copyTo(out) }
            } ?: throw IllegalStateException("Unable to open output stream for Downloads")
            values.clear()
            values.put(MediaStore.Downloads.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
            return "${Environment.DIRECTORY_DOWNLOADS}/DocSnap/$cleanName"
        } else {
            @Suppress("DEPRECATION")
            val downloadsDir = File(
                Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
                "DocSnap"
            )
            downloadsDir.mkdirs()
            val dst = File(downloadsDir, cleanName)
            srcFile.copyTo(dst, overwrite = true)
            return dst.absolutePath
        }
    }

    private fun decodeSampledBitmap(path: String, reqMaxDim: Int): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null

        var inSampleSize = 1
        val maxOrig = max(bounds.outWidth, bounds.outHeight)
        while ((maxOrig / (inSampleSize * 2)) >= reqMaxDim) {
            inSampleSize *= 2
        }

        val decodeOpts = BitmapFactory.Options().apply {
            this.inSampleSize = inSampleSize
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }
        return BitmapFactory.decodeFile(path, decodeOpts)
    }

    private fun readExifQuarterTurns(path: String): Int {
        return try {
            val exif = ExifInterface(path)
            when (exif.getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)) {
                ExifInterface.ORIENTATION_ROTATE_90 -> 1
                ExifInterface.ORIENTATION_ROTATE_180 -> 2
                ExifInterface.ORIENTATION_ROTATE_270 -> 3
                else -> 0
            }
        } catch (_: Exception) {
            0
        }
    }

    private fun scaleToMaxDimension(bitmap: Bitmap, maxDim: Int): Bitmap {
        val maxSide = max(bitmap.width, bitmap.height)
        if (maxSide <= maxDim) return bitmap
        val ratio = maxDim.toFloat() / maxSide.toFloat()
        val w = max(1, (bitmap.width * ratio).toInt())
        val h = max(1, (bitmap.height * ratio).toInt())
        return Bitmap.createScaledBitmap(bitmap, w, h, true)
    }

    private fun applyHighContrastFilter(src: Bitmap): Bitmap {
        val out = Bitmap.createBitmap(src.width, src.height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(out)
        val contrast = 1.38f
        val brightness = -26f
        val matrix = ColorMatrix(
            floatArrayOf(
                contrast, 0f, 0f, 0f, brightness,
                0f, contrast, 0f, 0f, brightness,
                0f, 0f, contrast, 0f, brightness,
                0f, 0f, 0f, 1f, 0f
            )
        )
        val sat = ColorMatrix().apply { setSaturation(1.12f) }
        matrix.postConcat(sat)

        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            colorFilter = ColorMatrixColorFilter(matrix)
        }
        canvas.drawBitmap(src, 0f, 0f, paint)
        return out
    }

    private fun applyBlackAndWhiteFilter(src: Bitmap): Bitmap {
        val width = src.width
        val height = src.height
        val pixels = IntArray(width * height)
        src.getPixels(pixels, 0, width, 0, 0, width, height)

        // Compute fast histogram to estimate paper background brightness
        val hist = IntArray(256)
        val lum = IntArray(pixels.size)
        for (i in pixels.indices) {
            val c = pixels[i]
            val r = (c shr 16) and 0xFF
            val g = (c shr 8) and 0xFF
            val b = c and 0xFF
            val y = (r * 77 + g * 150 + b * 29) shr 8
            lum[i] = y
            hist[y]++
        }

        // White point at ~85th percentile (cleans gray paper shadows to crisp white)
        val whiteTargetCount = (pixels.size * 0.85).toInt()
        var acc = 0
        var whitePoint = 225
        for (v in 0..255) {
            acc += hist[v]
            if (acc >= whiteTargetCount) {
                whitePoint = v.coerceIn(150, 245)
                break
            }
        }
        // Black point scaled below white point for crisp ink contrast
        val blackPoint = min(whitePoint - 60, (whitePoint * 0.42).toInt()).coerceAtLeast(25)
        val range = max(1, whitePoint - blackPoint)

        for (i in pixels.indices) {
            val y = lum[i]
            val stretched = when {
                y >= whitePoint -> 255
                y <= blackPoint -> 0
                else -> ((y - blackPoint) * 255) / range
            }
            // Slight S-curve punch for crisp text
            val finalVal = if (stretched > 175) {
                min(255, stretched + ((255 - stretched) / 2))
            } else if (stretched < 85) {
                max(0, stretched - (stretched / 3))
            } else {
                stretched
            }
            pixels[i] = Color.rgb(finalVal, finalVal, finalVal)
        }

        val out = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        out.setPixels(pixels, 0, width, 0, 0, width, height)
        return out
    }
}
