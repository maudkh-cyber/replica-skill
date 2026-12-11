package com.makerstars.maker_stars

import android.content.Context
import android.content.pm.ApplicationInfo
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Debug-only bridge; accepts job identifiers, never external paths.
 * Dart must independently validate the live account and stage immutable inputs.
 * No channel methods for network, publication or camera.
 */
internal class PrivateVideoChannel(context: Context, messenger: BinaryMessenger) {
    private val cache = context.cacheDir.canonicalFile
    private val enabled = context.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0
    private val channel = MethodChannel(messenger, "maker_stars/private_video")
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val uuid = Regex("^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$")
    private val jobId = Regex("^[a-f0-9]{32}$")
    private data class Job(val account: String, val id: String,
                           val cancelled: AtomicBoolean = AtomicBoolean(false))
    private var running: Job? = null
    private var closed = false

    init {
        channel.setMethodCallHandler { call, result ->
            if (!enabled || closed) {
                result.error("disabled", "Video beta unavailable", null)
                return@setMethodCallHandler
            }
            if (call.method != "export" && call.method != "decode" && call.method != "cancel") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val account = call.argument<String>("account")
            val id = call.argument<String>("job")
            if (account == null || id == null ||
                !uuid.matches(account) || !jobId.matches(id)) {
                result.error("invalid_job", "Invalid job", null)
                return@setMethodCallHandler
            }
            if (call.method == "cancel") {
                val job = running
                val matched = job != null && job.account == account && job.id == id
                if (matched) job?.cancelled?.set(true)
                result.success(matched)
                return@setMethodCallHandler
            }
            if (running != null) {
                result.error("busy", "Another export is running", null)
                return@setMethodCallHandler
            }
            val job = Job(account, id)
            val decoding = call.method == "decode"
            running = job
            worker.execute {
                var outcome = "failed"
                try {
                    val relative = "maker_stars_video/$account/$id"
                    val root = File(cache, relative)
                    // Reject aliases and paths escaping the expected job directory.
                    require(root.canonicalFile == root.absoluteFile && root.isDirectory)
                    val video = File(root, "video.mp4")
                    val audio = File(root, "audio.m4a")
                    val wav = File(root, "audio.wav")
                    val output = File(root, "clip.mp4")
                    require(listOf(video, audio, wav, output).all {
                        it.canonicalFile == it.absoluteFile
                    })
                    if (decoding) {
                        val decoded = File(root, "decoded.wav")
                        require(decoded.canonicalFile == decoded.absoluteFile)
                        PrivateAacDecoder.decode(root, audio, decoded) { !job.cancelled.get() }
                    } else {
                    require(audio.isFile.xor(wav.isFile))
                    if (wav.isFile) {
                        PrivateAacEncoder.encode(root, wav, audio) { !job.cancelled.get() }
                    }
                    PrivateMp4Muxer.export(root, video, audio, output) {
                        !job.cancelled.get()
                    }
                    }
                    outcome = "ready"
                } catch (_: Exception) {
                    outcome = "failed"
                } finally {
                    main.post {
                        if (running === job) running = null
                        if (closed || job.cancelled.get()) {
                            result.error("cancelled", "Export cancelled", null)
                        } else if (outcome == "ready") {
                            result.success(if (decoding) "decoded.wav" else "clip.mp4")
                        } else {
                            result.error("export_failed", "Export failed", null)
                        }
                    }
                }
            }
        }
    }

    // Main-thread lifecycle hooks. Keep the worker until it stops.
    fun cancelActive() { running?.cancelled?.set(true) }
    fun close() {
        closed = true
        cancelActive()
        channel.setMethodCallHandler(null)
        worker.shutdown()
    }
}
