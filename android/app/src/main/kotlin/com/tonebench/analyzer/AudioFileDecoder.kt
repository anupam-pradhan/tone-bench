package com.tonebench.analyzer

import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import java.io.BufferedOutputStream
import java.io.FileOutputStream
import java.io.OutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder

/** Decodes a compressed audio file with Android's own codecs. */
object AudioFileDecoder {
    private const val TIMEOUT_US = 10_000L

    /** Writes mono 16-bit little-endian samples to [output] and returns the sample rate. */
    fun decode(source: String, output: String, maxSeconds: Int): Int {
        val extractor = MediaExtractor()
        try {
            extractor.setDataSource(source)
            val track = (0 until extractor.trackCount).firstOrNull {
                extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)
                    ?.startsWith("audio/") == true
            } ?: throw IllegalArgumentException("No audio track")
            extractor.selectTrack(track)
            val format = extractor.getTrackFormat(track)
            val codec = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME)!!)
            try {
                codec.configure(format, null, null, 0)
                codec.start()
                return BufferedOutputStream(FileOutputStream(output), 1 shl 16).use {
                    run(extractor, codec, format, it, maxSeconds)
                }
            } finally {
                codec.release()
            }
        } finally {
            extractor.release()
        }
    }

    private fun run(
        extractor: MediaExtractor,
        codec: MediaCodec,
        input: MediaFormat,
        out: OutputStream,
        maxSeconds: Int,
    ): Int {
        var rate = input.getInteger(MediaFormat.KEY_SAMPLE_RATE)
        var channels = input.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
        var isFloat = false
        var written = 0L
        var inputDone = false
        val info = MediaCodec.BufferInfo()

        while (written < rate.toLong() * maxSeconds) {
            if (!inputDone) {
                val index = codec.dequeueInputBuffer(TIMEOUT_US)
                if (index >= 0) {
                    val size = extractor.readSampleData(codec.getInputBuffer(index)!!, 0)
                    if (size < 0) {
                        codec.queueInputBuffer(
                            index, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM,
                        )
                        inputDone = true
                    } else {
                        codec.queueInputBuffer(index, 0, size, extractor.sampleTime, 0)
                        extractor.advance()
                    }
                }
            }

            val index = codec.dequeueOutputBuffer(info, TIMEOUT_US)
            if (index == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                val f = codec.outputFormat
                rate = f.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                channels = f.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                isFloat = f.containsKey(MediaFormat.KEY_PCM_ENCODING) &&
                    f.getInteger(MediaFormat.KEY_PCM_ENCODING) == AudioFormat.ENCODING_PCM_FLOAT
            } else if (index >= 0) {
                if (info.size > 0) {
                    val buffer = codec.getOutputBuffer(index)!!
                    buffer.position(info.offset)
                    buffer.limit(info.offset + info.size)
                    written += writeMono(buffer.slice(), channels, isFloat, out)
                }
                codec.releaseOutputBuffer(index, false)
                if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
            }
        }
        return rate
    }

    private fun writeMono(
        pcm: ByteBuffer,
        channels: Int,
        isFloat: Boolean,
        out: OutputStream,
    ): Int {
        pcm.order(ByteOrder.nativeOrder())
        val frames = pcm.remaining() / (channels * if (isFloat) 4 else 2)
        val bytes = ByteArray(frames * 2)
        for (frame in 0 until frames) {
            var sum = 0f
            repeat(channels) {
                sum += if (isFloat) pcm.float * 32767f else pcm.short.toFloat()
            }
            val value = (sum / channels).toInt().coerceIn(-32768, 32767)
            bytes[frame * 2] = value.toByte()
            bytes[frame * 2 + 1] = (value shr 8).toByte()
        }
        out.write(bytes)
        return frames
    }
}
