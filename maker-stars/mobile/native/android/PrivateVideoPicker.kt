package com.makerstars.maker_stars

import android.app.Activity
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/** Development-only system picker; reads only the document selected by the user. */
internal class PrivateVideoPicker(
    private val activity: Activity, messenger: BinaryMessenger
) {
    companion object {
        const val REQUEST = 19421
        private const val MAX_BYTES = 256L * 1024 * 1024
    }
    private val channel = MethodChannel(messenger, "maker_stars/private_video_picker")
    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()
    private val enabled = activity.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0
    private val uuid = Regex("^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$")
    private val nonce = Regex("^[a-f0-9]{32}$")
    private data class Job(val account: String, val id: String,
        val result: MethodChannel.Result, val cancelled: AtomicBoolean = AtomicBoolean(false))
    private var pending: Job? = null
    private var closed = false

    init {
        channel.setMethodCallHandler { call, result ->
            if (!enabled || closed) {
                result.error("disabled", "Video beta unavailable", null)
                return@setMethodCallHandler
            }
            if (call.method != "pick" && call.method != "cancel") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val account = call.argument<String>("account")
            val id = call.argument<String>("job")
            if (account == null || id == null || !uuid.matches(account) || !nonce.matches(id)) {
                result.error("invalid_job", "Invalid job", null)
                return@setMethodCallHandler
            }
            if (call.method == "cancel") {
                val job = pending
                val matched = job != null && job.account == account && job.id == id
                if (matched) job?.cancelled?.set(true)
                result.success(matched)
                return@setMethodCallHandler
            }
            if (pending != null) {
                result.error("busy", "Picker already open", null)
                return@setMethodCallHandler
            }
            pending = Job(account, id, result)
            try {
                val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "video/mp4"
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
                activity.startActivityForResult(intent, REQUEST)
            } catch (_: Exception) {
                pending = null
                result.error("picker_failed", "Picker unavailable", null)
            }
        }
    }

    fun onResult(resultCode: Int, data: Intent?) {
        val job = pending ?: return
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null || job.cancelled.get() || closed) {
            pending = null
            job.result.success(null)
            return
        }
        worker.execute {
            var directory: File? = null
            var ready = false
            try {
                require(uri.scheme == "content")
                check(!job.cancelled.get())
                val cache = activity.cacheDir.canonicalFile
                val target = File(cache, "maker_stars_video_import/" + job.account + "/" + job.id)
                require(target.canonicalFile == target.absoluteFile && !target.exists())
                check(target.mkdirs())
                directory = target
                val part = File(target, "video.part")
                val output = File(target, "video.mp4")
                activity.contentResolver.openInputStream(uri).use { input ->
                    requireNotNull(input)
                    part.outputStream().use { out ->
                        val buffer = ByteArray(64 * 1024)
                        var total = 0L
                        while (true) {
                            check(!job.cancelled.get())
                            val n = input.read(buffer)
                            if (n < 0) break
                            if (n == 0) continue
                            total += n
                            require(total <= MAX_BYTES)
                            out.write(buffer, 0, n)
                        }
                        require(total > 0)
                    }
                }
                check(!job.cancelled.get())
                check(part.renameTo(output))
                ready = true
            } catch (_: Exception) {
                ready = false
            } finally {
                val folder = directory
                val success = ready
                main.post {
                    if (pending === job) pending = null
                    if (!success || job.cancelled.get() || closed) {
                        folder?.deleteRecursively()
                        if (job.cancelled.get() || closed) job.result.success(null)
                        else job.result.error("import_failed", "Video import failed", null)
                    } else {
                        job.result.success("video.mp4")
                    }
                }
            }
        }
    }

    fun close() {
        closed = true
        pending?.cancelled?.set(true)
        channel.setMethodCallHandler(null)
        worker.shutdown()
    }
}
