package app.finly.mobile

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import jade.core.NameTagger
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.security.MessageDigest
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.tensorflow.lite.Interpreter

/**
 * The on-device name model: downloaded once, checked against a fixed checksum, then run here. Ask waits for it (Karan, 2026-11-01). Only plain GETs of two public files, with nothing of the user's in them.
 * shortcut: BEFORE RELEASE swap this third-party conversion for our own build of Davlan's model, on our own host; the URLs and checksums below are the one switch. See HANDOFF.
 */
class NameModel(context: Context, private val scope: CoroutineScope) {
    enum class State { missing, downloading, ready, failed }
    private class Asset(val name: String, val url: String, val sha256: String, val size: Long)
    private val assets = listOf(
        Asset("ner.tflite", "https://huggingface.co/CorpiXo/on-device-models/resolve/9065b5d924bfd1412a9380182482961210510166/name-suggest-android-ner.tflite", "3d0d3ddc36fdca8e714adad661d288ee5a5aaa069c8e7933d8281a5f9be4caaf", 135_489_904),
        Asset("vocab.txt", "https://huggingface.co/Davlan/distilbert-base-multilingual-cased-ner-hrl/resolve/d421f57d5b1d36b375408588669e9340f9b11a89/vocab.txt", "fe0fda7c425b48c516fc8f160d594c8022a0808447475c1a7c6d6479763f310c", 995_526),
    )
    private val dir = File(context.noBackupFilesDir, "ner").apply { mkdirs() }
    private fun file(a: Asset) = File(dir, a.name)

    var state by mutableStateOf(if (assets.all { file(it).length() == it.size }) State.ready else State.missing)
        private set
    var progress by mutableFloatStateOf(0f)
        private set
    private var job: Job? = null
    private val lock = Mutex()
    private var loaded: NameTagger? = null

    fun download() {
        if (state == State.downloading || state == State.ready) return
        state = State.downloading
        job = scope.launch(Dispatchers.IO) {
            state = try {
                val total = assets.sumOf { it.size }.toFloat(); var done = 0L
                for (a in assets) { fetch(a) { progress = (done + it) / total }; done += a.size }
                State.ready
            } catch (e: kotlinx.coroutines.CancellationException) { throw e } catch (_: Exception) { State.failed }
        }
    }
    fun cancel() { job?.cancel(); job = null; state = State.missing }

    private suspend fun fetch(a: Asset, onBytes: (Long) -> Unit) {
        val f = file(a)
        if (f.length() == a.size) return
        val part = File(dir, a.name + ".part")
        val c = URL(a.url).openConnection() as HttpURLConnection
        try {
            c.connectTimeout = 15_000; c.readTimeout = 30_000; c.useCaches = false
            if (part.length() > 0) c.setRequestProperty("Range", "bytes=${part.length()}-")
            val code = c.responseCode
            if (code != 200 && code != 206) throw java.io.IOException("HTTP $code")
            FileOutputStream(part, code == 206).use { out -> c.inputStream.use { inp ->
                val buf = ByteArray(64 * 1024); var have = if (code == 206) part.length() else 0L
                while (true) { kotlin.coroutines.coroutineContext.ensureActive(); val n = inp.read(buf); if (n < 0) break; out.write(buf, 0, n); have += n; onBytes(have) }
                out.fd.sync()   // the rename below must never promise bytes the disk does not have: a hard stop truncated this file on the emulator
            } }
        } finally { c.disconnect() }
        if (sha(part) != a.sha256) { part.delete(); throw java.io.IOException("checksum") }
        if (!part.renameTo(f)) throw java.io.IOException("rename")
    }

    private fun sha(f: File): String {
        val d = MessageDigest.getInstance("SHA-256"); val buf = ByteArray(1 shl 16)
        f.inputStream().use { while (true) { val n = it.read(buf); if (n < 0) break; d.update(buf, 0, n) } }
        return d.digest().joinToString("") { "%02x".format(it) }
    }

    /** Opens the model once a run. A file that fails its checksum or will not load is deleted and the state goes back: Ask then waits again rather than sending on the weaker list. */
    suspend fun tagger(): NameTagger = lock.withLock {
        loaded ?: withContext(Dispatchers.IO) {
            try {
                assets.forEach { if (sha(file(it)) != it.sha256) throw java.io.IOException("checksum") }
                val vocab = file(assets[1]).readLines().withIndex().associate { it.value to it.index }
                val it = Interpreter(file(assets[0]), Interpreter.Options().setNumThreads(4))
                val w = NameTagger.WINDOW
                val ids = ByteBuffer.allocateDirect(w * 8).order(ByteOrder.nativeOrder()); val mask = ByteBuffer.allocateDirect(w * 8).order(ByteOrder.nativeOrder())
                val o = it.getOutputTensor(0).shape()
                NameTagger(vocab) { a, b ->
                    synchronized(it) {
                        ids.clear(); mask.clear(); a.forEach(ids::putLong); b.forEach(mask::putLong); ids.rewind(); mask.rewind()
                        val out = Array(1) { Array(o[1]) { FloatArray(o[2]) } }
                        it.runForMultipleInputsOutputs(arrayOf<Any>(ids, mask), mapOf(0 to out)); out[0]
                    }
                }.also { t -> loaded = t }
            } catch (e: Exception) { remove(); throw e }
        }
    }

    fun remove() { loaded = null; dir.listFiles()?.forEach { it.delete() }; state = State.missing; progress = 0f }
}
