package app.mediaurl.applicaiton.editor

import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.media.MediaMuxer
import java.io.File
import java.nio.ByteBuffer

object VideoEditorHelper {

    /**
     * Losslessly trims [inputPath] between [startMs] and [endMs] into [outputPath]
     * using Android's MediaExtractor and MediaMuxer.
     */
    fun trimVideo(
        inputPath: String,
        outputPath: String,
        startMs: Long,
        endMs: Long,
    ): String {
        require(startMs >= 0) { "startMs must be >= 0" }
        require(endMs > startMs) { "endMs must be greater than startMs" }

        val outFile = File(outputPath)
        outFile.parentFile?.mkdirs()
        if (outFile.exists()) {
            outFile.delete()
        }

        val extractor = MediaExtractor()
        extractor.setDataSource(inputPath)

        val trackCount = extractor.trackCount
        val muxer = MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)

        // Preserve video rotation metadata if present
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(inputPath)
            val rotation = retriever.extractMetadata(
                MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION
            )?.toIntOrNull()
            if (rotation != null) {
                muxer.setOrientationHint(rotation)
            }
        } catch (_: Exception) {
            // Ignore metadata errors
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
            }
        }

        val indexMap = HashMap<Int, Int>(trackCount)
        var maxBufferSize = 1024 * 1024 // 1 MB default

        for (i in 0 until trackCount) {
            val format = extractor.getTrackFormat(i)
            val mime = format.getString(MediaFormat.KEY_MIME) ?: continue
            if (mime.startsWith("video/") || mime.startsWith("audio/")) {
                extractor.selectTrack(i)
                val dstIndex = muxer.addTrack(format)
                indexMap[i] = dstIndex
                if (format.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)) {
                    val size = format.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE)
                    if (size > maxBufferSize) {
                        maxBufferSize = size
                    }
                }
            }
        }

        if (indexMap.isEmpty()) {
            extractor.release()
            muxer.release()
            throw IllegalStateException("No video or audio tracks found in $inputPath")
        }

        val startUs = startMs * 1000L
        val endUs = endMs * 1000L
        val buffer = ByteBuffer.allocate(maxBufferSize)
        val bufferInfo = MediaCodec.BufferInfo()

        muxer.start()
        try {
            extractor.seekTo(startUs, MediaExtractor.SEEK_TO_CLOSEST_SYNC)

            while (true) {
                bufferInfo.offset = 0
                bufferInfo.size = extractor.readSampleData(buffer, 0)
                if (bufferInfo.size < 0) {
                    bufferInfo.size = 0
                    break
                }

                val sampleTimeUs = extractor.sampleTime
                if (sampleTimeUs > endUs) {
                    break
                }

                if (sampleTimeUs >= startUs) {
                    val trackIndex = extractor.sampleTrackIndex
                    val dstTrack = indexMap[trackIndex]
                    if (dstTrack != null) {
                        bufferInfo.presentationTimeUs = sampleTimeUs - startUs
                        bufferInfo.flags = extractor.sampleFlags
                        muxer.writeSampleData(dstTrack, buffer, bufferInfo)
                    }
                }
                extractor.advance()
            }
            muxer.stop()
        } finally {
            extractor.release()
            muxer.release()
        }

        return outputPath
    }

    /**
     * Losslessly extracts the audio track from [inputPath] into [outputPath] (.m4a).
     */
    fun extractAudio(
        inputPath: String,
        outputPath: String,
    ): String {
        val outFile = File(outputPath)
        outFile.parentFile?.mkdirs()
        if (outFile.exists()) {
            outFile.delete()
        }

        val extractor = MediaExtractor()
        extractor.setDataSource(inputPath)

        var audioTrackIndex = -1
        var maxBufferSize = 512 * 1024

        for (i in 0 until extractor.trackCount) {
            val format = extractor.getTrackFormat(i)
            val mime = format.getString(MediaFormat.KEY_MIME) ?: continue
            if (mime.startsWith("audio/")) {
                audioTrackIndex = i
                if (format.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)) {
                    val size = format.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE)
                    if (size > maxBufferSize) maxBufferSize = size
                }
                break
            }
        }

        if (audioTrackIndex == -1) {
            extractor.release()
            throw IllegalStateException("No audio track found in $inputPath")
        }

        extractor.selectTrack(audioTrackIndex)
        val audioFormat = extractor.getTrackFormat(audioTrackIndex)
        val muxer = MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        val dstTrack = muxer.addTrack(audioFormat)

        val buffer = ByteBuffer.allocate(maxBufferSize)
        val bufferInfo = MediaCodec.BufferInfo()

        muxer.start()
        try {
            while (true) {
                bufferInfo.offset = 0
                bufferInfo.size = extractor.readSampleData(buffer, 0)
                if (bufferInfo.size < 0) {
                    bufferInfo.size = 0
                    break
                }
                bufferInfo.presentationTimeUs = extractor.sampleTime
                bufferInfo.flags = extractor.sampleFlags
                muxer.writeSampleData(dstTrack, buffer, bufferInfo)
                extractor.advance()
            }
            muxer.stop()
        } finally {
            extractor.release()
            muxer.release()
        }

        return outputPath
    }

    /**
     * Merges multiple MP4 files in [inputPaths] sequentially into [outputPath].
     */
    fun mergeVideos(
        inputPaths: List<String>,
        outputPath: String,
    ): String {
        require(inputPaths.size >= 2) { "At least 2 videos are required to merge" }

        val outFile = File(outputPath)
        outFile.parentFile?.mkdirs()
        if (outFile.exists()) {
            outFile.delete()
        }

        val firstExtractor = MediaExtractor()
        firstExtractor.setDataSource(inputPaths.first())

        val muxer = MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        var videoDstTrack = -1
        var audioDstTrack = -1
        var maxBufferSize = 1024 * 1024

        for (i in 0 until firstExtractor.trackCount) {
            val format = firstExtractor.getTrackFormat(i)
            val mime = format.getString(MediaFormat.KEY_MIME) ?: continue
            if (mime.startsWith("video/") && videoDstTrack == -1) {
                videoDstTrack = muxer.addTrack(format)
            } else if (mime.startsWith("audio/") && audioDstTrack == -1) {
                audioDstTrack = muxer.addTrack(format)
            }
            if (format.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)) {
                val size = format.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE)
                if (size > maxBufferSize) maxBufferSize = size
            }
        }
        firstExtractor.release()

        if (videoDstTrack == -1 && audioDstTrack == -1) {
            muxer.release()
            throw IllegalStateException("No video or audio tracks found")
        }

        val buffer = ByteBuffer.allocate(maxBufferSize)
        val bufferInfo = MediaCodec.BufferInfo()
        var currentOffsetUs = 0L

        muxer.start()
        try {
            for (path in inputPaths) {
                val extractor = MediaExtractor()
                extractor.setDataSource(path)

                var srcVideoTrack = -1
                var srcAudioTrack = -1
                for (i in 0 until extractor.trackCount) {
                    val mime = extractor.getTrackFormat(i).getString(MediaFormat.KEY_MIME) ?: continue
                    if (mime.startsWith("video/") && srcVideoTrack == -1 && videoDstTrack != -1) {
                        srcVideoTrack = i
                        extractor.selectTrack(i)
                    } else if (mime.startsWith("audio/") && srcAudioTrack == -1 && audioDstTrack != -1) {
                        srcAudioTrack = i
                        extractor.selectTrack(i)
                    }
                }

                var maxSampleTimeUs = 0L
                while (true) {
                    bufferInfo.offset = 0
                    bufferInfo.size = extractor.readSampleData(buffer, 0)
                    if (bufferInfo.size < 0) {
                        bufferInfo.size = 0
                        break
                    }
                    val sampleTimeUs = extractor.sampleTime
                    if (sampleTimeUs > maxSampleTimeUs) {
                        maxSampleTimeUs = sampleTimeUs
                    }
                    val trackIdx = extractor.sampleTrackIndex
                    val dstTrack = when (trackIdx) {
                        srcVideoTrack -> videoDstTrack
                        srcAudioTrack -> audioDstTrack
                        else -> -1
                    }
                    if (dstTrack != -1) {
                        bufferInfo.presentationTimeUs = currentOffsetUs + sampleTimeUs
                        bufferInfo.flags = extractor.sampleFlags
                        muxer.writeSampleData(dstTrack, buffer, bufferInfo)
                    }
                    extractor.advance()
                }
                extractor.release()
                currentOffsetUs += maxSampleTimeUs + 1000L
            }
            muxer.stop()
        } finally {
            muxer.release()
        }

        return outputPath
    }

    /**
     * Adjusts playback speed of [inputPath] by [speed] (e.g. 0.5 for slow-mo, 2.0 for 2x)
     * by scaling presentation timestamps in MediaMuxer.
     */
    fun changeSpeed(
        inputPath: String,
        outputPath: String,
        speed: Double,
    ): String {
        require(speed > 0.0) { "speed must be > 0" }

        val outFile = File(outputPath)
        outFile.parentFile?.mkdirs()
        if (outFile.exists()) {
            outFile.delete()
        }

        val extractor = MediaExtractor()
        extractor.setDataSource(inputPath)
        val muxer = MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)

        val indexMap = HashMap<Int, Int>()
        var maxBufferSize = 1024 * 1024

        for (i in 0 until extractor.trackCount) {
            val format = extractor.getTrackFormat(i)
            val mime = format.getString(MediaFormat.KEY_MIME) ?: continue
            if (mime.startsWith("video/")) {
                extractor.selectTrack(i)
                indexMap[i] = muxer.addTrack(format)
                if (format.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)) {
                    val size = format.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE)
                    if (size > maxBufferSize) maxBufferSize = size
                }
            }
        }

        if (indexMap.isEmpty()) {
            extractor.release()
            muxer.release()
            throw IllegalStateException("No video track found in $inputPath")
        }

        val buffer = ByteBuffer.allocate(maxBufferSize)
        val bufferInfo = MediaCodec.BufferInfo()

        muxer.start()
        try {
            while (true) {
                bufferInfo.offset = 0
                bufferInfo.size = extractor.readSampleData(buffer, 0)
                if (bufferInfo.size < 0) {
                    bufferInfo.size = 0
                    break
                }
                val dstTrack = indexMap[extractor.sampleTrackIndex]
                if (dstTrack != null) {
                    bufferInfo.presentationTimeUs = (extractor.sampleTime / speed).toLong()
                    bufferInfo.flags = extractor.sampleFlags
                    muxer.writeSampleData(dstTrack, buffer, bufferInfo)
                }
                extractor.advance()
            }
            muxer.stop()
        } finally {
            extractor.release()
            muxer.release()
        }

        return outputPath
    }
}
