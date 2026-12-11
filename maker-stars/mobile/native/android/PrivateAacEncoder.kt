package com.makerstars.maker_stars

import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaMuxer
import android.os.SystemClock
import java.io.File
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.ByteOrder

/** Convert the canonical mono PCM16 WAV emitted by Maker Stars to AAC-LC/M4A.
 *  Work only on private immutable snapshots, off the UI thread.
 */
internal object PrivateAacEncoder {
    private const val MIME = "audio/mp4a-latm"
    private const val MAX_BYTES = 32L * 1024 * 1024
    private const val MAX_SECONDS = 300
    private const val STALL_MS = 15_000L
    private const val DEADLINE_MS = 180_000L

    private data class Wav(val rate: Int, val bytes: Int)

    private fun header(input: RandomAccessFile): Wav {
        require(input.length() in 46L..MAX_BYTES)
        val raw = ByteArray(44)
        input.readFully(raw)
        val h = ByteBuffer.wrap(raw).order(ByteOrder.LITTLE_ENDIAN)
        fun tag(offset: Int) = String(raw, offset, 4, Charsets.US_ASCII)
        require(tag(0) == "RIFF" && tag(8) == "WAVE" &&
            tag(12) == "fmt " && tag(36) == "data")
        require(h.getInt(4).toLong() + 8 == input.length())
        require(h.getInt(16) == 16 && h.getShort(20).toInt() == 1 &&
            h.getShort(22).toInt() == 1 && h.getShort(32).toInt() == 2 &&
            h.getShort(34).toInt() == 16)
        val rate = h.getInt(24)
        // Standard AAC sample rates within the existing WAV mixer limits.
        require(rate in setOf(8000, 11025, 12000, 16000, 22050, 24000, 32000, 44100, 48000))
        require(h.getInt(28) == rate * 2)
        val bytes = h.getInt(40)
        require(bytes > 0 && bytes % 2 == 0 &&
            bytes.toLong() + 44 == input.length() && bytes / 2 <= rate * MAX_SECONDS)
        return Wav(rate, bytes)
    }

    fun encode(root: File, source: File, output: File, active: () -> Boolean) {
        val base = root.canonicalFile
        require(base.isDirectory && source.canonicalFile == File(base, "audio.wav") &&
            output.canonicalFile == File(base, "audio.m4a"))
        require(source.isFile && !output.exists())
        check(active())
        val temporary = File.createTempFile("ms-aac-", ".part", base)
        var codec: MediaCodec? = null
        var muxer: MediaMuxer? = null
        try {
            RandomAccessFile(source, "r").use { input ->
                val wav = header(input)
                val format = MediaFormat.createAudioFormat(MIME, wav.rate, 1)
                format.setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
                format.setInteger(MediaFormat.KEY_BIT_RATE, 96000)
                format.setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 8192)
                val encoder = MediaCodec.createEncoderByType(MIME)
                codec = encoder
                encoder.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
                encoder.start()
                val writer = MediaMuxer(temporary.path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
                muxer = writer
                val info = MediaCodec.BufferInfo()
                val chunk = ByteArray(8192)
                var consumed = 0
                var inputDone = false
                var outputDone = false
                var track = -1
                var packets = 0
                var lastPts = -1L
                val started = SystemClock.elapsedRealtime()
                var progress = started
                while (!outputDone) {
                    check(active())
                    val now = SystemClock.elapsedRealtime()
                    check(now - started < DEADLINE_MS && now - progress < STALL_MS)
                    if (!inputDone) {
                        val index = encoder.dequeueInputBuffer(5000)
                        if (index >= 0) {
                            val buffer = requireNotNull(encoder.getInputBuffer(index))
                            buffer.clear()
                            val pts = (consumed / 2).toLong() * 1_000_000L / wav.rate
                            if (consumed == wav.bytes) {
                                encoder.queueInputBuffer(index, 0, 0, pts, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                                inputDone = true
                            } else {
                                val size = minOf(chunk.size, buffer.remaining(), wav.bytes - consumed) and -2
                                require(size > 0)
                                input.readFully(chunk, 0, size)
                                buffer.put(chunk, 0, size)
                                encoder.queueInputBuffer(index, 0, size, pts, 0)
                                consumed += size
                            }
                            progress = SystemClock.elapsedRealtime()
                        }
                    }
                    val index = encoder.dequeueOutputBuffer(info, 5000)
                    if (index == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        check(track < 0)
                        track = writer.addTrack(encoder.outputFormat)
                        writer.start()
                        progress = SystemClock.elapsedRealtime()
                    } else if (index >= 0) {
                        try {
                            if (info.size > 0 && info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0) {
                                check(track >= 0 && info.presentationTimeUs >= 0 &&
                                    info.presentationTimeUs > lastPts)
                                val buffer = requireNotNull(encoder.getOutputBuffer(index))
                                buffer.position(info.offset)
                                buffer.limit(info.offset + info.size)
                                writer.writeSampleData(track, buffer, info)
                                lastPts = info.presentationTimeUs
                                packets++
                            }
                            outputDone = info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
                        } finally {
                            encoder.releaseOutputBuffer(index, false)
                        }
                        progress = SystemClock.elapsedRealtime()
                    }
                }
                check(inputDone && consumed == wav.bytes && packets > 0 && track >= 0 && active())
                writer.stop()
                writer.release()
                muxer = null
                encoder.stop()
                encoder.release()
                codec = null
            }
            check(active() && temporary.length() > 0 && !output.exists())
            check(temporary.renameTo(output))
        } finally {
            try { codec?.release() } finally {
                try { muxer?.release() } finally { temporary.delete() }
            }
        }
    }
}
