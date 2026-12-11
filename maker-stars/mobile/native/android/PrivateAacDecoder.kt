package com.makerstars.maker_stars

import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.os.SystemClock
import java.io.File
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.ByteOrder

/** Bounded offline decoding of a private AAC recording to mono PCM16 WAV. */
internal object PrivateAacDecoder {
    fun decode(root: File, source: File, output: File, active: () -> Boolean) {
        val base = root.canonicalFile
        require(source.canonicalFile == File(base, "audio.m4a") &&
            output.canonicalFile == File(base, "decoded.wav"))
        require(source.isFile && source.length() in 1L..(50L * 1024 * 1024) && !output.exists())
        val temp = File.createTempFile("ms-decode-", ".part", base)
        val extractor = MediaExtractor()
        var codec: MediaCodec? = null
        try {
            check(active())
            extractor.setDataSource(source.path)
            val tracks = (0 until extractor.trackCount).filter {
                extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME) == "audio/mp4a-latm"
            }
            require(tracks.size == 1 && extractor.trackCount == 1)
            val format = extractor.getTrackFormat(tracks.single())
            require(format.getLong(MediaFormat.KEY_DURATION) in 1L..300_000_000L)
            extractor.selectTrack(tracks.single())
            val decoder = MediaCodec.createDecoderByType("audio/mp4a-latm")
            codec = decoder
            decoder.configure(format, null, null, 0)
            decoder.start()
            RandomAccessFile(temp, "rw").use { wav ->
                wav.write(ByteArray(44))
                var rate = 0
                var channels = 0
                var frames = 0L
                var inputDone = false
                var outputDone = false
                val info = MediaCodec.BufferInfo()
                val started = SystemClock.elapsedRealtime()
                var progress = started
                val mono = ByteArray(16384)
                while (!outputDone) {
                    check(active())
                    val now = SystemClock.elapsedRealtime()
                    check(now - started < 180_000 && now - progress < 15_000)
                    if (!inputDone) {
                        val index = decoder.dequeueInputBuffer(5000)
                        if (index >= 0) {
                            val buffer = requireNotNull(decoder.getInputBuffer(index))
                            buffer.clear()
                            if (extractor.sampleTime < 0) {
                                decoder.queueInputBuffer(index, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                                inputDone = true
                            } else {
                                require(extractor.sampleFlags and MediaExtractor.SAMPLE_FLAG_ENCRYPTED == 0)
                                val n = extractor.readSampleData(buffer, 0)
                                require(n > 0 && n <= buffer.capacity())
                                decoder.queueInputBuffer(index, 0, n, extractor.sampleTime, 0)
                                extractor.advance()
                            }
                            progress = SystemClock.elapsedRealtime()
                        }
                    }
                    val index = decoder.dequeueOutputBuffer(info, 5000)
                    if (index == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        check(frames == 0L)
                        val decoded = decoder.outputFormat
                        rate = decoded.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                        channels = decoded.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                        require(rate in 8000..48000 && channels in 1..2)
                        if (decoded.containsKey(MediaFormat.KEY_PCM_ENCODING)) {
                            require(decoded.getInteger(MediaFormat.KEY_PCM_ENCODING) == AudioFormat.ENCODING_PCM_16BIT)
                        }
                        progress = SystemClock.elapsedRealtime()
                    } else if (index >= 0) {
                        try {
                            if (info.size > 0 && info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0) {
                                check(rate > 0 && channels > 0)
                                require(info.size % (channels * 2) == 0)
                                val count = info.size / (channels * 2)
                                // AAC padding beyond the strict five-minute bound is rejected.
                                require(frames + count <= rate.toLong() * 300)
                                val buffer = requireNotNull(decoder.getOutputBuffer(index))
                                buffer.order(ByteOrder.LITTLE_ENDIAN)
                                buffer.position(info.offset)
                                buffer.limit(info.offset + info.size)
                                var offset = 0
                                repeat(count) {
                                    val left = buffer.short.toInt()
                                    val value = if (channels == 2) (left + buffer.short.toInt()) / 2 else left
                                    mono[offset++] = (value and 255).toByte()
                                    mono[offset++] = ((value shr 8) and 255).toByte()
                                    if (offset == mono.size) {
                                        wav.write(mono)
                                        offset = 0
                                    }
                                }
                                if (offset > 0) wav.write(mono, 0, offset)
                                frames += count
                            }
                            outputDone = info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
                        } finally { decoder.releaseOutputBuffer(index, false) }
                        progress = SystemClock.elapsedRealtime()
                    }
                }
                check(inputDone && frames > 0 && active())
                val bytes = (frames * 2).toInt()
                val header = ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN)
                header.put("RIFF".toByteArray(Charsets.US_ASCII)).putInt(36 + bytes)
                header.put("WAVEfmt ".toByteArray(Charsets.US_ASCII)).putInt(16)
                header.putShort(1.toShort()).putShort(1.toShort()).putInt(rate)
                header.putInt(rate * 2).putShort(2.toShort()).putShort(16.toShort())
                header.put("data".toByteArray(Charsets.US_ASCII)).putInt(bytes)
                wav.seek(0)
                wav.write(header.array())
                wav.fd.sync()
            }
            decoder.stop()
            decoder.release()
            codec = null
            check(active() && !output.exists())
            check(temp.renameTo(output))
        } finally {
            try { codec?.release() } finally {
                try { extractor.release() } finally { temp.delete() }
            }
        }
    }
}
