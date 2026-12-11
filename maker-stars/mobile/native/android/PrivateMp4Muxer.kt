package com.makerstars.maker_stars

import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import java.io.File
import java.nio.ByteBuffer
import kotlin.math.abs

/**
 * VIDEO-01 prototype: replace a video's audio with an already synchronized
 * AAC track. Does not encode WAV, mix audio, capture camera or publish.
 * Call on a worker thread with app-private, immutable input snapshots.
 * Caller owns an exclusive temporary export directory.
 */
internal object PrivateMp4Muxer {
    private const val MAX_BYTES = 256L * 1024 * 1024
    private const val MAX_DURATION_US = 300_000_000L
    private const val MAX_SAMPLE = 8 * 1024 * 1024

    fun export(root: File, video: File, audio: File, output: File,
               active: () -> Boolean) {
        val base = root.canonicalFile
        fun inside(file: File): Boolean =
            file.canonicalFile.path.startsWith(base.path + File.separator)
        require(base.isDirectory && listOf(video, audio, output).all(::inside))
        require(video.isFile && audio.isFile && video.canonicalFile != audio.canonicalFile)
        require(video.length() in 1..MAX_BYTES && audio.length() in 1..MAX_BYTES)
        require(output.parentFile?.canonicalFile == base)
        require(output.name.endsWith(".mp4") && !output.exists())
        check(active())
        val tmp = File.createTempFile("ms-video-", ".part", base)
        val v = MediaExtractor()
        val a = MediaExtractor()
        var muxer: MediaMuxer? = null
        try {
            v.setDataSource(video.canonicalPath)
            a.setDataSource(audio.canonicalPath)
            val vi = select(v, "video/avc")
            val ai = select(a, "audio/mp4a-latm")
            val vf = v.getTrackFormat(vi)
            val af = a.getTrackFormat(ai)
            val vd = vf.getLong(MediaFormat.KEY_DURATION)
            val ad = af.getLong(MediaFormat.KEY_DURATION)
            require(vd in 1..MAX_DURATION_US && ad in 1..MAX_DURATION_US)
            // Inputs must already be aligned. No silent stretch or truncation.
            require(abs(vd - ad) <= 100_000L)
            val writer = MediaMuxer(tmp.path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            muxer = writer
            val vt = writer.addTrack(vf)
            val at = writer.addTrack(af)
            if (vf.containsKey(MediaFormat.KEY_ROTATION)) {
                writer.setOrientationHint(vf.getInteger(MediaFormat.KEY_ROTATION))
            }
            writer.start()
            copy(v, writer, vt, true, active)
            copy(a, writer, at, false, active)
            check(active())
            writer.stop()
            muxer = null
            writer.release()
            check(active())
            check(tmp.length() > 0 && !output.exists())
            check(tmp.renameTo(output))
        } finally {
            try { muxer?.release() } finally {
                try { v.release() } finally {
                    try { a.release() } finally { tmp.delete() }
                }
            }
        }
    }

    private fun select(extractor: MediaExtractor, mime: String): Int {
        val matches = (0 until extractor.trackCount).filter {
            extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME) == mime
        }
        require(matches.size == 1)
        return matches.single().also { extractor.selectTrack(it) }
    }

    private fun copy(source: MediaExtractor, writer: MediaMuxer, track: Int,
                     video: Boolean, active: () -> Boolean) {
        val buffer = ByteBuffer.allocateDirect(MAX_SAMPLE)
        val info = MediaCodec.BufferInfo()
        var first = -1L
        var last = -1L
        var count = 0
        while (source.sampleTime >= 0) {
            check(active())
            val timestamp = source.sampleTime
            if (first < 0) first = timestamp
            val pts = timestamp - first
            // Conservative first version: reject reordered timestamps,
            // encryption, partial samples and oversized access units.
            require(pts > last && pts <= MAX_DURATION_US)
            val flags = source.sampleFlags
            require(flags and MediaExtractor.SAMPLE_FLAG_ENCRYPTED == 0)
            require(flags and MediaExtractor.SAMPLE_FLAG_PARTIAL_FRAME == 0)
            if (video && count == 0) {
                require(flags and MediaExtractor.SAMPLE_FLAG_SYNC != 0)
            }
            buffer.clear()
            val size = source.readSampleData(buffer, 0)
            require(size in 1..MAX_SAMPLE)
            buffer.position(0)
            buffer.limit(size)
            info.set(0, size, pts,
                if (flags and MediaExtractor.SAMPLE_FLAG_SYNC != 0)
                    MediaCodec.BUFFER_FLAG_KEY_FRAME else 0)
            writer.writeSampleData(track, buffer, info)
            last = pts
            count++
            if (!source.advance()) break
        }
        require(count > 0)
    }
}
