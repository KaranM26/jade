package app.finly.mobile

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.pdf.PdfRenderer
import android.media.ExifInterface
import android.os.ParcelFileDescriptor
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import com.tom_roush.pdfbox.android.PDFBoxResourceLoader
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.text.PDFTextStripper
import jade.core.OcrLines
import java.io.ByteArrayInputStream
import java.io.File

/**
 * Text out of a PDF or an image, on the phone. A PDF's own text with PDFBox-Android (Android only has this from version 15); a scan or photo with ML Kit's bundled recogniser.
 * The page or photo and its text stay here. ML Kit does send Google device details, a per-install id and usage metrics, with no documented off switch: Karan accepted that on 2026-11-02, and the privacy policy must say so before release.
 */
object PdfText {
    sealed interface Result {
        data class Text(val text: String) : Result
        data object Empty : Result
        data object Locked : Result
        data object Unreadable : Result
    }
    private const val MAX_PAGES = 10
    private const val MAX_SIDE = 3000
    private const val MIN_TEXT = 80

    fun read(context: Context, bytes: ByteArray): Result {
        PDFBoxResourceLoader.init(context.applicationContext)
        return try {
            PDDocument.load(bytes).use { doc ->
                val text = PDFTextStripper().apply { sortByPosition = true }.getText(doc)   // keeps a statement row on one line
                if (text.count { !it.isWhitespace() } >= MIN_TEXT) Result.Text(text) else scan(context, bytes)
            }
        } catch (_: com.tom_roush.pdfbox.pdmodel.encryption.InvalidPasswordException) { Result.Locked } catch (_: Exception) { Result.Unreadable }
    }

    /** Pages drawn at twice their size, as on iOS. The temporary copy holds a statement, so it goes as soon as the renderer does. */
    internal fun scan(context: Context, bytes: ByteArray): Result {
        val tmp = File.createTempFile("statement", ".pdf", context.noBackupFilesDir)
        try {
            tmp.writeBytes(bytes)
            ParcelFileDescriptor.open(tmp, ParcelFileDescriptor.MODE_READ_ONLY).use { fd -> PdfRenderer(fd).use { r ->
                val out = StringBuilder()
                for (i in 0 until minOf(r.pageCount, MAX_PAGES)) r.openPage(i).use { p ->
                    val bmp = Bitmap.createBitmap(p.width * 2, p.height * 2, Bitmap.Config.ARGB_8888).apply { eraseColor(Color.WHITE) }
                    p.render(bmp, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                    out.append(ocr(bmp)).append('\n'); bmp.recycle()
                }
                return if (out.count { !it.isWhitespace() } >= 20) Result.Text(out.toString()) else Result.Empty
            } }
        } finally { tmp.delete() }
    }

    fun image(bytes: ByteArray): Result = try {
        val size = BitmapFactory.Options().apply { inJustDecodeBounds = true }; BitmapFactory.decodeByteArray(bytes, 0, bytes.size, size)
        var sample = 1; while (maxOf(size.outWidth, size.outHeight) / sample > MAX_SIDE) sample *= 2
        val raw = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = sample })
        val turn = when (ExifInterface(ByteArrayInputStream(bytes)).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)) { ExifInterface.ORIENTATION_ROTATE_90 -> 90; ExifInterface.ORIENTATION_ROTATE_180 -> 180; ExifInterface.ORIENTATION_ROTATE_270 -> 270; else -> 0 }   // a phone photo is usually stored sideways
        val bmp = if (turn == 0) raw else Bitmap.createBitmap(raw, 0, 0, raw.width, raw.height, Matrix().apply { postRotate(turn.toFloat()) }, true)
        val t = ocr(bmp)
        if (t.count { !it.isWhitespace() } >= 20) Result.Text(t) else Result.Empty
    } catch (_: Exception) { Result.Unreadable }

    /** Blocking: callers are on a background dispatcher. */
    private fun ocr(b: Bitmap): String {
        val rec = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        try {
            val r = Tasks.await(rec.process(InputImage.fromBitmap(b, 0)))
            return OcrLines.join(r.textBlocks.flatMap { it.lines }.mapNotNull { l -> l.boundingBox?.let { OcrLines.Box(l.text, it.left, it.top, it.bottom) } })
        } finally { rec.close() }
    }

    fun isPdf(b: ByteArray) = b.size > 4 && b[0] == '%'.code.toByte() && b[1] == 'P'.code.toByte() && b[2] == 'D'.code.toByte() && b[3] == 'F'.code.toByte()
    fun isImage(b: ByteArray, type: String?) = type?.startsWith("image/") == true || BitmapFactory.Options().apply { inJustDecodeBounds = true }.also { BitmapFactory.decodeByteArray(b, 0, b.size, it) }.outWidth > 0
}
