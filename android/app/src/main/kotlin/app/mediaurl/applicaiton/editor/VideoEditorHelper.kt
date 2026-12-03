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
}
