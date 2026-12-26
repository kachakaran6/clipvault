package app.mediaurl.applicaiton

import android.Manifest
import android.app.DownloadManager
import android.content.ContentUris
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.media.MediaMuxer
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.util.Log
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import androidx.documentfile.provider.DocumentFile
import app.mediaurl.applicaiton.download.DownloadForegroundService
import app.mediaurl.applicaiton.editor.VideoEditorHelper
import app.mediaurl.applicaiton.playcore.AppUpdateHelper
import app.mediaurl.applicaiton.playcore.InAppReviewHelper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugins.googlemobileads.GoogleMobileAdsPlugin
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.nio.ByteBuffer

class MainActivity : FlutterActivity() {
    private val MUXER_CHANNEL = "app.mediaurl.applicaiton/muxer"
    private val PLAYCORE_CHANNEL = "app.mediaurl.applicaiton/playcore"
    private val SHARE_CHANNEL = "app.mediaurl.applicaiton/share"
    private val DOWNLOAD_CHANNEL = "app.mediaurl.applicaiton/downloads"
    private val WHATSAPP_CHANNEL = "app.mediaurl.applicaiton/whatsapp"
    private val EDITOR_CHANNEL = "app.mediaurl.applicaiton/editor"

    private val PERMISSION_REQUEST_CODE = 8821
    private var permissionCallback: ((Boolean) -> Unit)? = null

    private val SAF_REQUEST_CODE_WA = 9912
    private val SAF_REQUEST_CODE_WB = 9913
    private var safResultCallback: ((Boolean) -> Unit)? = null

    private lateinit var appUpdateHelper: AppUpdateHelper
    private lateinit var inAppReviewHelper: InAppReviewHelper
    private var sharedText: String? = null
    private var shareChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        appUpdateHelper = AppUpdateHelper(this)
        inAppReviewHelper = InAppReviewHelper(this)

        // Automatically check for available flexible updates on cold launch
        appUpdateHelper.checkForUpdate()

        handleShareIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleShareIntent(intent)
    }

    private fun handleShareIntent(intent: Intent?) {
        if (intent == null) return
        val action = intent.action
        val type = intent.type

        if (Intent.ACTION_SEND == action && type != null) {
            val text = intent.getStringExtra(Intent.EXTRA_TEXT)
                ?: intent.clipData?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.text?.toString()
            if (!text.isNullOrBlank()) {
                sharedText = text
                shareChannel?.invokeMethod("onShareReceived", text)
            }
        } else if (Intent.ACTION_VIEW == action) {
            val data = intent.dataString
            if (!data.isNullOrBlank()) {
                sharedText = data
                shareChannel?.invokeMethod("onShareReceived", data)
            }
        }
    }

    override fun onStart() {
        super.onStart()
        if (::appUpdateHelper.isInitialized) {
            appUpdateHelper.onStart()
        }
    }

    override fun onResume() {
        super.onResume()
        if (::appUpdateHelper.isInitialized) {
            appUpdateHelper.onResume()
        }
    }

    override fun onPause() {
        super.onPause()
        if (::appUpdateHelper.isInitialized) {
            appUpdateHelper.onPause()
        }
    }

    override fun onStop() {
        super.onStop()
        if (::appUpdateHelper.isInitialized) {
            appUpdateHelper.unregisterListener()
        }
    }

    override fun onDestroy() {
        super.onDestroy()
        if (::appUpdateHelper.isInitialized) {
            appUpdateHelper.onDestroy()
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        try {
            GoogleMobileAdsPlugin.unregisterNativeAdFactory(flutterEngine, "clipvault_native_card")
        } catch (e: Throwable) {
            Log.e("MainActivity", "Failed to unregister native ad factory: ${e.message}")
        }
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, EDITOR_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "trimVideo" -> {
                    val inputPath = call.argument<String>("inputPath")
                    val outputPath = call.argument<String>("outputPath")
                    val startMs = call.argument<Number>("startMs")?.toLong()
                    val endMs = call.argument<Number>("endMs")?.toLong()
                    if (inputPath.isNullOrBlank() || outputPath.isNullOrBlank() || startMs == null || endMs == null) {
                        result.error("INVALID_ARGS", "Missing required arguments for trimVideo", null)
                        return@setMethodCallHandler
                    }
                    Thread {
                        try {
                            val out = VideoEditorHelper.trimVideo(inputPath, outputPath, startMs, endMs)
                            runOnUiThread { result.success(out) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("TRIM_FAILED", e.message ?: "Trim failed", null) }
                        }
                    }.start()
                }
                "extractAudio" -> {
                    val inputPath = call.argument<String>("inputPath")
                    val outputPath = call.argument<String>("outputPath")
                    if (inputPath.isNullOrBlank() || outputPath.isNullOrBlank()) {
                        result.error("INVALID_ARGS", "Missing required arguments for extractAudio", null)
                        return@setMethodCallHandler
                    }
                    Thread {
                        try {
                            val out = VideoEditorHelper.extractAudio(inputPath, outputPath)
                            runOnUiThread { result.success(out) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("EXTRACT_FAILED", e.message ?: "Extract audio failed", null) }
                        }
                    }.start()
                }
                "mergeVideos" -> {
                    val inputPaths = call.argument<List<String>>("inputPaths")
                    val outputPath = call.argument<String>("outputPath")
                    if (inputPaths.isNullOrEmpty() || inputPaths.size < 2 || outputPath.isNullOrBlank()) {
                        result.error("INVALID_ARGS", "At least 2 inputPaths and outputPath are required", null)
                        return@setMethodCallHandler
                    }
                    Thread {
                        try {
                            val out = VideoEditorHelper.mergeVideos(inputPaths, outputPath)
                            runOnUiThread { result.success(out) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("MERGE_FAILED", e.message ?: "Merge failed", null) }
                        }
                    }.start()
                }
                "changeSpeed" -> {
                    val inputPath = call.argument<String>("inputPath")
                    val outputPath = call.argument<String>("outputPath")
                    val speed = call.argument<Number>("speed")?.toDouble()
                    if (inputPath.isNullOrBlank() || outputPath.isNullOrBlank() || speed == null || speed <= 0) {
                        result.error("INVALID_ARGS", "Missing or invalid arguments for changeSpeed", null)
                        return@setMethodCallHandler
                    }
                    Thread {
                        try {
                            val out = VideoEditorHelper.changeSpeed(inputPath, outputPath, speed)
                            runOnUiThread { result.success(out) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("SPEED_FAILED", e.message ?: "Speed change failed", null) }
                        }
                    }.start()
                }
                else -> result.notImplemented()
            }
        }

        // Register Custom Native Ad Factory for Quiet Ads safely
        try {
            GoogleMobileAdsPlugin.registerNativeAdFactory(
                flutterEngine,
                "clipvault_native_card",
                NativeAdFactoryMedium(layoutInflater)
            )
            Log.d("MainActivity", "Registered NativeAdFactory clipvault_native_card")
        } catch (e: Throwable) {
            Log.e("MainActivity", "Failed to register NativeAdFactory: ${e.message}", e)
        }

        // Share Channel for receiving shared links from YouTube, Instagram, etc.
        val shareMethodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SHARE_CHANNEL)
        this.shareChannel = shareMethodChannel
        shareMethodChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialSharedText" -> {
                    val initial = sharedText
                    sharedText = null
                    result.success(initial)
                }
                "clearSharedText" -> {
                    sharedText = null
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
        val currentShared = sharedText
        if (!currentShared.isNullOrBlank()) {
            shareMethodChannel.invokeMethod("onShareReceived", currentShared)
        }

        // Play Core In-App Update and In-App Review Channel
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PLAYCORE_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "checkForUpdate" -> {
                    val immediate = call.argument<Boolean>("immediate") ?: false
                    if (::appUpdateHelper.isInitialized) {
                        appUpdateHelper.checkForUpdate(immediate) { isAvailable ->
                            result.success(isAvailable)
                        }
                    } else {
                        result.success(false)
                    }
                }
                "completeUpdate" -> {
                    if (::appUpdateHelper.isInitialized) {
                        appUpdateHelper.completeUpdate()
                        result.success(true)
                    } else {
                        result.success(false)
                    }
                }
                "recordSuccessfulAction" -> {
                    if (::inAppReviewHelper.isInitialized) {
                        inAppReviewHelper.recordSuccessfulAction()
                        result.success(true)
                    } else {
                        result.success(false)
                    }
                }
                "tryRequestReview" -> {
                    val force = call.argument<Boolean>("force") ?: false
                    if (::inAppReviewHelper.isInitialized) {
                        inAppReviewHelper.tryRequestReview(force) {
                            result.success(true)
                        }
                    } else {
                        result.success(false)
                    }
                }
                "getAppInfo" -> {
                    try {
                        val pm = packageManager
                        val pInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            pm.getPackageInfo(packageName, PackageManager.PackageInfoFlags.of(0))
                        } else {
                            pm.getPackageInfo(packageName, 0)
                        }
                        val appLabel = applicationInfo.loadLabel(pm).toString()
                        val verName = pInfo.versionName ?: "1.0.0"
                        val verCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                            pInfo.longVersionCode
                        } else {
                            pInfo.versionCode.toLong()
                        }
                        result.success(
                            mapOf(
                                "packageName" to packageName,
                                "appName" to appLabel,
                                "versionName" to verName,
                                "versionCode" to verCode
                            )
                        )
                    } catch (e: Exception) {
                        result.error("APP_INFO_ERROR", e.message, null)
                    }
                }
                "openPlayStoreListing" -> {
                    val targetPackage = call.argument<String>("packageName") ?: packageName
                    val marketUri = Uri.parse("market://details?id=$targetPackage")
                    val marketIntent = Intent(Intent.ACTION_VIEW, marketUri).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NO_HISTORY or Intent.FLAG_ACTIVITY_NEW_DOCUMENT or Intent.FLAG_ACTIVITY_MULTIPLE_TASK or Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    try {
                        startActivity(marketIntent)
                        result.success(true)
                    } catch (e: Exception) {
                        // Fallback to web browser
                        val webUri = Uri.parse("https://play.google.com/store/apps/details?id=$targetPackage")
                        val webIntent = Intent(Intent.ACTION_VIEW, webUri).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        try {
                            startActivity(webIntent)
                            result.success(true)
                        } catch (we: Exception) {
                            result.error("ACTIVITY_NOT_FOUND", we.message, null)
                        }
                    }
                }
                "openUrl" -> {
                    val url = call.argument<String>("url")
                    if (url != null) {
                        val uri = Uri.parse(url)
                        val intent = Intent(Intent.ACTION_VIEW, uri).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        try {
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("ACTIVITY_NOT_FOUND", e.message, null)
                        }
                    } else {
                        result.error("INVALID_URL", "URL cannot be null", null)
                    }
                }
                else -> result.notImplemented()
            }
        }

        // Muxer channel
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, MUXER_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "muxMedia" -> {
                    val videoPath = call.argument<String>("videoPath")
                    val audioPath = call.argument<String>("audioPath")
                    val outputPath = call.argument<String>("outputPath")

                    if (videoPath == null || audioPath == null || outputPath == null) {
                        result.error("INVALID_ARGS", "Missing paths for muxing", null)
                        return@setMethodCallHandler
                    }

                    Thread {
                        try {
                            val success = mux(videoPath, audioPath, outputPath)
                            runOnUiThread {
                                if (success) {
                                    result.success(outputPath)
                                } else {
                                    result.error("MUX_FAILED", "Native MediaMuxer failed to combine tracks", null)
                                }
                            }
                        } catch (e: Exception) {
                            runOnUiThread {
                                result.error("MUX_ERROR", e.localizedMessage ?: "Unknown error", null)
                            }
                        }
                    }.start()
                }
                "extractAudio" -> {
                    val sourcePath = call.argument<String>("sourcePath")
                    val outputPath = call.argument<String>("outputPath")

                    if (sourcePath == null || outputPath == null) {
                        result.error("INVALID_ARGS", "Missing paths for audio extraction", null)
                        return@setMethodCallHandler
                    }

                    Thread {
                        try {
                            val success = extractAudioTrack(sourcePath, outputPath)
                            runOnUiThread {
                                if (success) {
                                    result.success(outputPath)
                                } else {
                                    result.error("EXTRACT_FAILED", "Failed to extract audio track from media", null)
                                }
                            }
                        } catch (e: Exception) {
                            runOnUiThread {
                                result.error("EXTRACT_ERROR", e.localizedMessage ?: "Unknown error", null)
                            }
                        }
                    }.start()
                }
                "writeAudioMetadata" -> {
                    val filePath = call.argument<String>("filePath")
                    val title = call.argument<String>("title") ?: ""
                    val artist = call.argument<String>("artist") ?: ""
                    val album = call.argument<String>("album")
                    val thumbnailUrl = call.argument<String>("thumbnailUrl")
                    val trackNumber = call.argument<Int>("trackNumber")
                    val year = call.argument<Int>("year")

                    if (filePath == null) {
                        result.error("INVALID_ARGS", "Missing filePath", null)
                        return@setMethodCallHandler
                    }

                    Thread {
                        try {
                            val lower = filePath.lowercase()
                            val success = if (lower.endsWith(".m4a") || lower.endsWith(".mp4")) {
                                writeM4aMetadata(
                                    filePath = filePath,
                                    title = title,
                                    artist = artist,
                                    album = album,
                                    thumbnailUrl = thumbnailUrl,
                                    trackNumber = trackNumber,
                                    year = year
                                )
                            } else {
                                writeId3v2Tags(
                                    filePath = filePath,
                                    title = title,
                                    artist = artist,
                                    album = album,
                                    thumbnailUrl = thumbnailUrl,
                                    trackNumber = trackNumber,
                                    year = year
                                )
                            }
                            runOnUiThread {
                                result.success(success)
                            }
                        } catch (e: Exception) {
                            Log.e("MainActivity", "writeAudioMetadata error: ${e.message}", e)
                            runOnUiThread {
                                result.success(false)
                            }
                        }
                    }.start()
                }
                else -> result.notImplemented()
            }
        }

        // Downloads Channel for exporting media to public Downloads folder & MediaStore
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DOWNLOAD_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "exportToPublicDownloads" -> {
                    val sourcePath = call.argument<String>("sourcePath")
                    val fileName = call.argument<String>("fileName")
                    val mimeType = call.argument<String>("mimeType") ?: "video/mp4"

                    if (sourcePath == null || fileName == null) {
                        result.error("INVALID_ARGS", "Missing sourcePath or fileName", null)
                        return@setMethodCallHandler
                    }

                    Thread {
                        try {
                            val publicPath = exportToPublicDownloads(sourcePath, fileName, mimeType)
                            runOnUiThread {
                                result.success(publicPath)
                            }
                        } catch (e: Exception) {
                            runOnUiThread {
                                result.error("EXPORT_FAILED", e.localizedMessage ?: "Failed to export media", null)
                            }
                        }
                    }.start()
                }
                "scanFile" -> {
                    val filePath = call.argument<String>("filePath")
                    val mimeType = call.argument<String>("mimeType") ?: "*/*"
                    if (filePath != null) {
                        MediaScannerConnection.scanFile(
                            applicationContext,
                            arrayOf(filePath),
                            arrayOf(mimeType),
                            null
                        )
                    }
                    result.success(true)
                }
                "checkFileExists" -> {
                    val filePath = call.argument<String>("filePath") ?: ""
                    result.success(checkFileExists(filePath))
                }
                "openWithSystemPlayer" -> {
                    val filePath = call.argument<String>("filePath") ?: ""
                    val mimeType = call.argument<String>("mimeType") ?: "video/*"
                    result.success(openWithSystemPlayer(filePath, mimeType))
                }
                "shareMediaFile" -> {
                    val filePath = call.argument<String>("filePath") ?: ""
                    val mimeType = call.argument<String>("mimeType") ?: "*/*"
                    val title = call.argument<String>("title")
                    result.success(shareMediaFile(filePath, mimeType, title))
                }
                "deleteMediaFile" -> {
                    val filePath = call.argument<String>("filePath") ?: ""
                    result.success(deleteMediaFile(filePath))
                }
                "openInFileManager" -> {
                    val filePath = call.argument<String>("filePath")
                    result.success(openInFileManager(filePath))
                }
                "startDownloadForeground" -> {
                    val title = call.argument<String>("title") ?: "Downloading media..."
                    val subtitle = call.argument<String>("subtitle") ?: "Starting download..."
                    DownloadForegroundService.start(applicationContext, title, subtitle)
                    result.success(true)
                }
                "updateDownloadProgress" -> {
                    val title = call.argument<String>("title") ?: "Downloading media..."
                    val progress = call.argument<Int>("progress") ?: 0
                    val statusText = call.argument<String>("statusText") ?: "$progress%"
                    DownloadForegroundService.updateProgress(applicationContext, title, progress, statusText)
                    result.success(true)
                }
                "completeDownloadForeground" -> {
                    val title = call.argument<String>("title") ?: "Download Complete"
                    val statusText = call.argument<String>("statusText") ?: "Saved to Downloads"
                    DownloadForegroundService.complete(applicationContext, title, statusText)
                    result.success(true)
                }
                "stopDownloadForeground" -> {
                    DownloadForegroundService.stop(applicationContext)
                    result.success(true)
                }
                "requestNotificationPermission" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        if (ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                            ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.POST_NOTIFICATIONS), 7721)
                        }
                    }
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        // WhatsApp Status Saver Channel
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WHATSAPP_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "checkPermissions" -> {
                    result.success(hasStoragePermissions())
                }
                "requestPermissions" -> {
                    requestStoragePermissions { granted ->
                        runOnUiThread {
                            result.success(granted)
                        }
                    }
                }
                "scanStatuses" -> {
                    val appType = call.argument<String>("appType") ?: "all"
                    Thread {
                        val statuses = scanWhatsAppStatuses(appType)
                        runOnUiThread {
                            result.success(statuses)
                        }
                    }.start()
                }
                "saveStatusMedia" -> {
                    val sourcePath = call.argument<String>("sourcePath")
                    val fileName = call.argument<String>("fileName")
                    val isVideo = call.argument<Boolean>("isVideo") ?: false
                    if (sourcePath == null || fileName == null) {
                        result.error("INVALID_ARGS", "Missing sourcePath or fileName", null)
                        return@setMethodCallHandler
                    }
                    Thread {
                        val savedPath = saveStatusMedia(sourcePath, fileName, isVideo)
                        runOnUiThread {
                            if (savedPath != null) {
                                result.success(savedPath)
                            } else {
                                result.error("SAVE_FAILED", "Failed to save status media", null)
                            }
                        }
                    }.start()
                }
                "isStatusSaved" -> {
                    val fileName = call.argument<String>("fileName") ?: ""
                    val isVideo = call.argument<Boolean>("isVideo") ?: false
                    result.success(isStatusSaved(fileName, isVideo))
                }
                "isWhatsAppInstalled" -> {
                    val appType = call.argument<String>("appType") ?: "whatsapp"
                    result.success(isWhatsAppInstalled(appType))
                }
                "openWhatsAppApp" -> {
                    val appType = call.argument<String>("appType") ?: "whatsapp"
                    result.success(openWhatsAppApp(appType))
                }
                "hasFolderPermission" -> {
                    val appType = call.argument<String>("appType") ?: "whatsapp"
                    result.success(hasFolderPermission(appType))
                }
                "requestFolderPermission" -> {
                    val appType = call.argument<String>("appType") ?: "whatsapp"
                    requestFolderPermission(appType) { granted ->
                        runOnUiThread {
                            result.success(granted)
                        }
                    }
                }
                "openPlayStore" -> {
                    val packageName = call.argument<String>("packageName") ?: "com.whatsapp"
                    result.success(openPlayStore(packageName))
                }
                "getVideoThumbnail" -> {
                    val videoPath = call.argument<String>("videoPath") ?: ""
                    Thread {
                        val thumb = getVideoThumbnail(videoPath)
                        runOnUiThread {
                            result.success(thumb)
                        }
                    }.start()
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun mux(videoPath: String, audioPath: String, outputPath: String): Boolean {
        var videoExtractor: MediaExtractor? = null
        var audioExtractor: MediaExtractor? = null
        var muxer: MediaMuxer? = null

        try {
            videoExtractor = MediaExtractor().apply { setDataSource(videoPath) }
            audioExtractor = MediaExtractor().apply { setDataSource(audioPath) }

            var videoTrackIndex = -1
            var videoFormat: MediaFormat? = null
            for (i in 0 until videoExtractor.trackCount) {
                val format = videoExtractor.getTrackFormat(i)
                val mime = format.getString(MediaFormat.KEY_MIME) ?: ""
                if (mime.startsWith("video/")) {
                    videoTrackIndex = i
                    videoFormat = format
                    break
                }
            }

            var audioTrackIndex = -1
            var audioFormat: MediaFormat? = null
            for (i in 0 until audioExtractor.trackCount) {
                val format = audioExtractor.getTrackFormat(i)
                val mime = format.getString(MediaFormat.KEY_MIME) ?: ""
                if (mime.startsWith("audio/")) {
                    audioTrackIndex = i
                    audioFormat = format
                    break
                }
            }

            if (videoTrackIndex == -1 || videoFormat == null) {
                return false
            }

            val outFile = File(outputPath)
            if (outFile.exists()) {
                outFile.delete()
            }

            val formatType = if (outputPath.endsWith(".webm", ignoreCase = true)) {
                MediaMuxer.OutputFormat.MUXER_OUTPUT_WEBM
            } else {
                MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4
            }

            muxer = MediaMuxer(outputPath, formatType)
            val muxerVideoTrack = muxer.addTrack(videoFormat)
            val muxerAudioTrack = if (audioTrackIndex != -1 && audioFormat != null) {
                try {
                    muxer.addTrack(audioFormat)
                } catch (_: Exception) {
                    -1
                }
            } else {
                -1
            }

            muxer.start()

            // Copy video stream
            videoExtractor.selectTrack(videoTrackIndex)
            val maxVideoBuf = if (videoFormat.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)) {
                videoFormat.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE).coerceAtLeast(1024 * 1024)
            } else {
                2 * 1024 * 1024
            }
            val videoBuf = ByteBuffer.allocate(maxVideoBuf)
            val bufferInfo = MediaCodec.BufferInfo()

            while (true) {
                bufferInfo.offset = 0
                bufferInfo.size = videoExtractor.readSampleData(videoBuf, 0)
                if (bufferInfo.size < 0) break
                bufferInfo.presentationTimeUs = videoExtractor.sampleTime
                bufferInfo.flags = videoExtractor.sampleFlags
                muxer.writeSampleData(muxerVideoTrack, videoBuf, bufferInfo)
                videoExtractor.advance()
            }

            // Copy audio stream
            if (audioTrackIndex != -1 && muxerAudioTrack != -1 && audioFormat != null) {
                audioExtractor.selectTrack(audioTrackIndex)
                val maxAudioBuf = if (audioFormat.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)) {
                    audioFormat.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE).coerceAtLeast(512 * 1024)
                } else {
                    512 * 1024
                }
                val audioBuf = ByteBuffer.allocate(maxAudioBuf)

                while (true) {
                    bufferInfo.offset = 0
                    bufferInfo.size = audioExtractor.readSampleData(audioBuf, 0)
                    if (bufferInfo.size < 0) break
                    bufferInfo.presentationTimeUs = audioExtractor.sampleTime
                    bufferInfo.flags = audioExtractor.sampleFlags
                    muxer.writeSampleData(muxerAudioTrack, audioBuf, bufferInfo)
                    audioExtractor.advance()
                }
            }

            muxer.stop()
            return true
        } finally {
            try { videoExtractor?.release() } catch (_: Exception) {}
            try { audioExtractor?.release() } catch (_: Exception) {}
            try { muxer?.release() } catch (_: Exception) {}
        }
    }

    private fun extractAudioTrack(sourcePath: String, outputPath: String): Boolean {
        var extractor: MediaExtractor? = null
        var muxer: MediaMuxer? = null

        try {
            val srcFile = File(sourcePath)
            if (!srcFile.exists() || srcFile.length() == 0L) {
                return false
            }

            extractor = MediaExtractor().apply { setDataSource(sourcePath) }
            var audioTrackIndex = -1
            var audioFormat: MediaFormat? = null

            for (i in 0 until extractor.trackCount) {
                val format = extractor.getTrackFormat(i)
                val mime = format.getString(MediaFormat.KEY_MIME) ?: ""
                if (mime.startsWith("audio/")) {
                    audioTrackIndex = i
                    audioFormat = format
                    break
                }
            }

            if (audioTrackIndex == -1 || audioFormat == null) {
                return false
            }

            val outFile = File(outputPath)
            if (outFile.exists()) {
                outFile.delete()
            }
            outFile.parentFile?.mkdirs()

            val formatType = if (outputPath.endsWith(".webm", ignoreCase = true) ||
                                 outputPath.endsWith(".ogg", ignoreCase = true)) {
                MediaMuxer.OutputFormat.MUXER_OUTPUT_WEBM
            } else {
                MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4
            }

            muxer = MediaMuxer(outputPath, formatType)
            val muxerAudioTrack = muxer.addTrack(audioFormat)
            muxer.start()

            extractor.selectTrack(audioTrackIndex)
            val maxAudioBuf = if (audioFormat.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)) {
                audioFormat.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE).coerceAtLeast(512 * 1024)
            } else {
                512 * 1024
            }
            val audioBuf = ByteBuffer.allocate(maxAudioBuf)
            val bufferInfo = MediaCodec.BufferInfo()

            while (true) {
                bufferInfo.offset = 0
                bufferInfo.size = extractor.readSampleData(audioBuf, 0)
                if (bufferInfo.size < 0) break
                bufferInfo.presentationTimeUs = extractor.sampleTime
                bufferInfo.flags = extractor.sampleFlags
                muxer.writeSampleData(muxerAudioTrack, audioBuf, bufferInfo)
                extractor.advance()
            }

            muxer.stop()
            return outFile.exists() && outFile.length() > 0
        } catch (e: Exception) {
            Log.e("MainActivity", "extractAudioTrack failed: ${e.message}", e)
            return false
        } finally {
            try { extractor?.release() } catch (_: Exception) {}
            try { muxer?.release() } catch (_: Exception) {}
        }
    }

    private fun writeId3v2Tags(
        filePath: String,
        title: String,
        artist: String,
        album: String?,
        thumbnailUrl: String?,
        trackNumber: Int?,
        year: Int?
    ): Boolean {
        if (!filePath.endsWith(".mp3", ignoreCase = true)) {
            return false
        }
        val file = File(filePath)
        if (!file.exists() || file.length() < 1024) {
            return false
        }

        try {
            val fileBytes = file.readBytes()
            var audioOffset = 0

            // Check if existing ID3v2 header is present at the beginning of the file
            if (fileBytes.size >= 10 &&
                fileBytes[0] == 0x49.toByte() && // 'I'
                fileBytes[1] == 0x44.toByte() && // 'D'
                fileBytes[2] == 0x33.toByte()    // '3'
            ) {
                // Read syncsafe size (bytes 6-9)
                val tagSize = ((fileBytes[6].toInt() and 0x7F) shl 21) or
                              ((fileBytes[7].toInt() and 0x7F) shl 14) or
                              ((fileBytes[8].toInt() and 0x7F) shl 7) or
                              (fileBytes[9].toInt() and 0x7F)
                val flags = fileBytes[5].toInt()
                val hasFooter = (flags and 0x10) != 0
                audioOffset = 10 + tagSize + (if (hasFooter) 10 else 0)
                if (audioOffset > fileBytes.size) {
                    audioOffset = 0
                }
            }

            val framesStream = ByteArrayOutputStream()

            // 1. Title frame (TIT2)
            if (title.isNotBlank()) {
                writeTextFrame(framesStream, "TIT2", title)
            }

            // 2. Artist frame (TPE1)
            if (artist.isNotBlank()) {
                writeTextFrame(framesStream, "TPE1", artist)
            }

            // 3. Album frame (TALB)
            if (!album.isNullOrBlank()) {
                writeTextFrame(framesStream, "TALB", album)
            }

            // 4. Track number frame (TRCK)
            if (trackNumber != null && trackNumber > 0) {
                writeTextFrame(framesStream, "TRCK", trackNumber.toString())
            }

            // 5. Year frame (TYER)
            if (year != null && year > 0) {
                writeTextFrame(framesStream, "TYER", year.toString())
            }

            // 6. Cover art frame (APIC)
            if (!thumbnailUrl.isNullOrBlank()) {
                try {
                    val coverBytes = downloadCoverImage(thumbnailUrl)
                    if (coverBytes != null && coverBytes.isNotEmpty()) {
                        writeApicFrame(framesStream, coverBytes)
                    }
                } catch (e: Exception) {
                    Log.w("MainActivity", "Failed to download cover art for ID3: ${e.message}")
                }
            }

            val framesBytes = framesStream.toByteArray()
            if (framesBytes.isEmpty()) {
                return false
            }

            // Build ID3v2.3 10-byte header
            val header = ByteArray(10)
            header[0] = 0x49.toByte() // 'I'
            header[1] = 0x44.toByte() // 'D'
            header[2] = 0x33.toByte() // '3'
            header[3] = 0x03.toByte() // Version 2.3
            header[4] = 0x00.toByte() // Revision 0
            header[5] = 0x00.toByte() // Flags: none

            // Syncsafe integer for frame bytes length
            val tagSize = framesBytes.size
            header[6] = ((tagSize shr 21) and 0x7F).toByte()
            header[7] = ((tagSize shr 14) and 0x7F).toByte()
            header[8] = ((tagSize shr 7) and 0x7F).toByte()
            header[9] = (tagSize and 0x7F).toByte()

            // Write new tagged file
            val tempFile = File(file.parentFile, "${file.name}.tmp_id3")
            FileOutputStream(tempFile).use { fos ->
                fos.write(header)
                fos.write(framesBytes)
                fos.write(fileBytes, audioOffset, fileBytes.size - audioOffset)
                fos.flush()
            }

            if (tempFile.exists() && tempFile.length() > (fileBytes.size - audioOffset)) {
                if (file.delete()) {
                    tempFile.renameTo(file)
                } else {
                    tempFile.copyTo(file, overwrite = true)
                    tempFile.delete()
                }
                return true
            } else {
                tempFile.delete()
                return false
            }
        } catch (e: Exception) {
            Log.e("MainActivity", "Error writing ID3v2 tags: ${e.message}", e)
            return false
        }
    }

    private fun writeTextFrame(out: ByteArrayOutputStream, frameId: String, text: String) {
        val frameIdBytes = frameId.toByteArray(Charsets.US_ASCII)
        if (frameIdBytes.size != 4) return

        // Text encoding: 0x01 = UTF-16 with BOM
        val textBytes = text.toByteArray(Charsets.UTF_16)
        val payload = ByteArray(1 + textBytes.size)
        payload[0] = 0x01.toByte()
        System.arraycopy(textBytes, 0, payload, 1, textBytes.size)

        out.write(frameIdBytes)
        val size = payload.size
        out.write((size shr 24) and 0xFF)
        out.write((size shr 16) and 0xFF)
        out.write((size shr 8) and 0xFF)
        out.write(size and 0xFF)
        out.write(0x00)
        out.write(0x00)

        out.write(payload)
    }

    private fun writeApicFrame(out: ByteArrayOutputStream, imageBytes: ByteArray) {
        val frameIdBytes = "APIC".toByteArray(Charsets.US_ASCII)

        val isPng = imageBytes.size > 4 &&
                    imageBytes[0] == 0x89.toByte() &&
                    imageBytes[1] == 0x50.toByte() &&
                    imageBytes[2] == 0x4E.toByte() &&
                    imageBytes[3] == 0x47.toByte()
        val mimeType = if (isPng) "image/png" else "image/jpeg"
        val mimeBytes = mimeType.toByteArray(Charsets.ISO_8859_1)

        val apicPayload = ByteArrayOutputStream()
        apicPayload.write(0x00) // Encoding ISO-8859-1 for MIME and description
        apicPayload.write(mimeBytes)
        apicPayload.write(0x00) // Null terminator for MIME string
        apicPayload.write(0x03) // Picture type: 0x03 = Cover (front)
        apicPayload.write(0x00) // Empty description null terminator
        apicPayload.write(imageBytes) // Image binary

        val payload = apicPayload.toByteArray()
        val size = payload.size

        out.write(frameIdBytes)
        out.write((size shr 24) and 0xFF)
        out.write((size shr 16) and 0xFF)
        out.write((size shr 8) and 0xFF)
        out.write(size and 0xFF)
        out.write(0x00)
        out.write(0x00)

        out.write(payload)
    }

    private fun downloadCoverImage(urlStr: String): ByteArray? {
        val urlsToTry = mutableListOf<String>()

        if (urlStr.contains("ytimg.com") || urlStr.contains("youtube.com")) {
            val videoIdMatch = Regex("/vi/([a-zA-Z0-9_-]{11})/").find(urlStr)
            if (videoIdMatch != null) {
                val vid = videoIdMatch.groupValues[1]
                urlsToTry.add("https://i.ytimg.com/vi/$vid/maxresdefault.jpg")
                urlsToTry.add("https://i.ytimg.com/vi/$vid/hqdefault.jpg")
            }
        }
        if (!urlsToTry.contains(urlStr)) {
            urlsToTry.add(urlStr)
        }

        for (u in urlsToTry) {
            var conn: HttpURLConnection? = null
            try {
                val url = URL(u)
                conn = url.openConnection() as HttpURLConnection
                conn.connectTimeout = 5000
                conn.readTimeout = 6000
                conn.instanceFollowRedirects = true
                conn.setRequestProperty("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64)")
                conn.connect()

                if (conn.responseCode == 200) {
                    val bytes = conn.inputStream.readBytes()
                    if (bytes.size > 512) {
                        try {
                            val bitmap = android.graphics.BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
                            if (bitmap != null) {
                                val width = bitmap.width
                                val height = bitmap.height
                                val squareBitmap = if (width != height && width > 0 && height > 0) {
                                    val size = Math.min(width, height)
                                    val xOffset = (width - size) / 2
                                    val yOffset = (height - size) / 2
                                    Bitmap.createBitmap(bitmap, xOffset, yOffset, size, size)
                                } else {
                                    bitmap
                                }
                                val stream = ByteArrayOutputStream()
                                squareBitmap.compress(android.graphics.Bitmap.CompressFormat.JPEG, 92, stream)
                                return stream.toByteArray()
                            }
                        } catch (_: Exception) {}
                        return bytes
                    }
                }
            } catch (_: Exception) {
            } finally {
                try { conn?.disconnect() } catch (_: Exception) {}
            }
        }
        return null
    }

    private fun writeM4aMetadata(
        filePath: String,
        title: String,
        artist: String,
        album: String?,
        thumbnailUrl: String?,
        trackNumber: Int?,
        year: Int?
    ): Boolean {
        val file = File(filePath)
        if (!file.exists() || file.length() < 1024) {
            return false
        }

        try {
            val fileBytes = file.readBytes()
            if (fileBytes.size < 32) return false

            // Build ilst payload
            val ilstStream = ByteArrayOutputStream()

            // 1. ©nam (Title)
            if (title.isNotBlank()) {
                val dataBox = makeMp4DataBox(1, title.toByteArray(Charsets.UTF_8))
                ilstStream.write(makeMp4Box("\u00A9nam", dataBox))
            }

            // 2. ©ART (Artist)
            if (artist.isNotBlank()) {
                val dataBox = makeMp4DataBox(1, artist.toByteArray(Charsets.UTF_8))
                ilstStream.write(makeMp4Box("\u00A9ART", dataBox))
            }

            // 3. ©alb (Album)
            if (!album.isNullOrBlank()) {
                val dataBox = makeMp4DataBox(1, album.toByteArray(Charsets.UTF_8))
                ilstStream.write(makeMp4Box("\u00A9alb", dataBox))
            }

            // 4. ©day (Year)
            if (year != null && year > 0) {
                val dataBox = makeMp4DataBox(1, year.toString().toByteArray(Charsets.UTF_8))
                ilstStream.write(makeMp4Box("\u00A9day", dataBox))
            }

            // 5. trkn (Track number)
            if (trackNumber != null && trackNumber > 0) {
                val trkBytes = ByteArray(8)
                trkBytes[2] = ((trackNumber shr 8) and 0xFF).toByte()
                trkBytes[3] = (trackNumber and 0xFF).toByte()
                val dataBox = makeMp4DataBox(0, trkBytes)
                ilstStream.write(makeMp4Box("trkn", dataBox))
            }

            // 6. covr (Cover art / Thumbnail)
            if (!thumbnailUrl.isNullOrBlank()) {
                try {
                    val coverBytes = downloadCoverImage(thumbnailUrl)
                    if (coverBytes != null && coverBytes.isNotEmpty()) {
                        val isPng = coverBytes.size > 4 &&
                                coverBytes[0] == 0x89.toByte() &&
                                coverBytes[1] == 0x50.toByte() &&
                                coverBytes[2] == 0x4E.toByte() &&
                                coverBytes[3] == 0x47.toByte()
                        // 13 = JPEG, 14 = PNG
                        val typeFlag = if (isPng) 14 else 13
                        val dataBox = makeMp4DataBox(typeFlag, coverBytes)
                        ilstStream.write(makeMp4Box("covr", dataBox))
                    }
                } catch (e: Exception) {
                    Log.w("MainActivity", "Failed to download cover art for M4A: ${e.message}")
                }
            }

            val ilstBytes = ilstStream.toByteArray()
            if (ilstBytes.isEmpty()) {
                return false
            }

            // Build meta box (FullBox: size, 'meta', 4 bytes 0x00 version/flags, hdlr box, ilst box)
            val ilstBox = makeMp4Box("ilst", ilstBytes)
            val hdlrBox = byteArrayOf(
                0x00, 0x00, 0x00, 0x21, // size = 33
                0x68, 0x64, 0x6C, 0x72, // 'hdlr'
                0x00, 0x00, 0x00, 0x00, // version/flags
                0x00, 0x00, 0x00, 0x00, // pre_defined
                0x6D, 0x64, 0x69, 0x72, // 'mdir'
                0x61, 0x70, 0x70, 0x6C, // 'appl'
                0x00, 0x00, 0x00, 0x00, // reserved
                0x00, 0x00, 0x00, 0x00, // reserved
                0x00                    // component name
            )

            val metaPayload = ByteArrayOutputStream()
            metaPayload.write(0x00) // version
            metaPayload.write(0x00) // flags
            metaPayload.write(0x00)
            metaPayload.write(0x00)
            metaPayload.write(hdlrBox)
            metaPayload.write(ilstBox)

            val metaBox = makeMp4Box("meta", metaPayload.toByteArray())
            val udtaBox = makeMp4Box("udta", metaBox)

            // Scan fileBytes to find 'moov' atom
            var offset = 0
            var moovOffset = -1
            var moovSize = 0

            while (offset + 8 <= fileBytes.size) {
                val size = ((fileBytes[offset].toInt() and 0xFF) shl 24) or
                           ((fileBytes[offset + 1].toInt() and 0xFF) shl 16) or
                           ((fileBytes[offset + 2].toInt() and 0xFF) shl 8) or
                           (fileBytes[offset + 3].toInt() and 0xFF)
                val type = String(fileBytes, offset + 4, 4, Charsets.US_ASCII)

                if (type == "moov") {
                    moovOffset = offset
                    moovSize = size
                    break
                }
                if (size <= 0 || offset + size > fileBytes.size) break
                offset += size
            }

            if (moovOffset == -1 || moovSize <= 8) {
                Log.w("MainActivity", "moov box not found in M4A file")
                return false
            }

            // Check if existing udta box exists inside moov
            var innerOffset = moovOffset + 8
            val moovEnd = moovOffset + moovSize
            var existingUdtaOffset = -1
            var existingUdtaSize = 0

            while (innerOffset + 8 <= moovEnd) {
                val innerSize = ((fileBytes[innerOffset].toInt() and 0xFF) shl 24) or
                                ((fileBytes[innerOffset + 1].toInt() and 0xFF) shl 16) or
                                ((fileBytes[innerOffset + 2].toInt() and 0xFF) shl 8) or
                                (fileBytes[innerOffset + 3].toInt() and 0xFF)
                val innerType = String(fileBytes, innerOffset + 4, 4, Charsets.US_ASCII)

                if (innerType == "udta") {
                    existingUdtaOffset = innerOffset
                    existingUdtaSize = innerSize
                    break
                }
                if (innerSize <= 0 || innerOffset + innerSize > moovEnd) break
                innerOffset += innerSize
            }

            // Construct updated moov payload
            val newMoovPayload = ByteArrayOutputStream()
            if (existingUdtaOffset != -1 && existingUdtaSize > 0) {
                // Replace existing udta
                newMoovPayload.write(fileBytes, moovOffset + 8, existingUdtaOffset - (moovOffset + 8))
                newMoovPayload.write(udtaBox)
                val remainingStart = existingUdtaOffset + existingUdtaSize
                val remainingLen = moovEnd - remainingStart
                if (remainingLen > 0) {
                    newMoovPayload.write(fileBytes, remainingStart, remainingLen)
                }
            } else {
                // Append udta at end of moov
                newMoovPayload.write(fileBytes, moovOffset + 8, moovSize - 8)
                newMoovPayload.write(udtaBox)
            }

            val newMoovPayloadBytes = newMoovPayload.toByteArray()
            val newMoovBox = makeMp4Box("moov", newMoovPayloadBytes)
            val delta = (newMoovBox.size - moovSize).toLong()
            adjustMp4ChunkOffsets(newMoovBox, moovOffset, delta)

            // Write modified file
            val tempFile = File(file.parentFile, "${file.name}.tmp_m4a")
            FileOutputStream(tempFile).use { fos ->
                fos.write(fileBytes, 0, moovOffset)
                fos.write(newMoovBox)
                val afterMoov = moovOffset + moovSize
                val afterLen = fileBytes.size - afterMoov
                if (afterLen > 0) {
                    fos.write(fileBytes, afterMoov, afterLen)
                }
                fos.flush()
            }

            if (tempFile.exists() && tempFile.length() > 1024) {
                if (file.delete()) {
                    tempFile.renameTo(file)
                } else {
                    tempFile.copyTo(file, overwrite = true)
                    tempFile.delete()
                }
                return true
            } else {
                tempFile.delete()
                return false
            }
        } catch (e: Exception) {
            Log.e("MainActivity", "Error writing M4A metadata: ${e.message}", e)
            return false
        }
    }

    private fun makeMp4Box(type: String, payload: ByteArray): ByteArray {
        val typeBytes = type.toByteArray(Charsets.ISO_8859_1)
        val size = 8 + payload.size
        val out = ByteArray(size)
        out[0] = ((size shr 24) and 0xFF).toByte()
        out[1] = ((size shr 16) and 0xFF).toByte()
        out[2] = ((size shr 8) and 0xFF).toByte()
        out[3] = (size and 0xFF).toByte()
        System.arraycopy(typeBytes, 0, out, 4, 4)
        System.arraycopy(payload, 0, out, 8, payload.size)
        return out
    }

    private fun makeMp4DataBox(typeFlags: Int, data: ByteArray): ByteArray {
        val size = 8 + 8 + data.size
        val out = ByteArray(size)
        out[0] = ((size shr 24) and 0xFF).toByte()
        out[1] = ((size shr 16) and 0xFF).toByte()
        out[2] = ((size shr 8) and 0xFF).toByte()
        out[3] = (size and 0xFF).toByte()
        // "data"
        out[4] = 0x64.toByte() // 'd'
        out[5] = 0x61.toByte() // 'a'
        out[6] = 0x74.toByte() // 't'
        out[7] = 0x61.toByte() // 'a'
        // typeFlags (4 bytes)
        out[8] = ((typeFlags shr 24) and 0xFF).toByte()
        out[9] = ((typeFlags shr 16) and 0xFF).toByte()
        out[10] = ((typeFlags shr 8) and 0xFF).toByte()
        out[11] = (typeFlags and 0xFF).toByte()
        // locale (4 bytes: 0x00000000)
        out[12] = 0x00
        out[13] = 0x00
        out[14] = 0x00
        out[15] = 0x00
        // data
        System.arraycopy(data, 0, out, 16, data.size)
        return out
    }

    private fun adjustMp4ChunkOffsets(moovBoxBytes: ByteArray, moovOffset: Int, delta: Long) {
        if (delta == 0L) return
        var i = 0
        while (i + 8 <= moovBoxBytes.size) {
            val boxSize = ((moovBoxBytes[i].toInt() and 0xFF) shl 24) or
                          ((moovBoxBytes[i + 1].toInt() and 0xFF) shl 16) or
                          ((moovBoxBytes[i + 2].toInt() and 0xFF) shl 8) or
                          (moovBoxBytes[i + 3].toInt() and 0xFF)
            val boxType = String(moovBoxBytes, i + 4, 4, Charsets.ISO_8859_1)

            if (boxType == "stco" && i + 16 <= moovBoxBytes.size) {
                // stco: 4 bytes size, 4 bytes type, 1 byte version, 3 bytes flags, 4 bytes entry count
                val entryCount = ((moovBoxBytes[i + 12].toInt() and 0xFF) shl 24) or
                                 ((moovBoxBytes[i + 13].toInt() and 0xFF) shl 16) or
                                 ((moovBoxBytes[i + 14].toInt() and 0xFF) shl 8) or
                                 (moovBoxBytes[i + 15].toInt() and 0xFF)
                var entryPos = i + 16
                val limit = (i + boxSize).coerceAtMost(moovBoxBytes.size)
                for (idx in 0 until entryCount) {
                    if (entryPos + 4 > limit) break
                    val currentOffset = ((moovBoxBytes[entryPos].toLong() and 0xFF) shl 24) or
                                        ((moovBoxBytes[entryPos + 1].toLong() and 0xFF) shl 16) or
                                        ((moovBoxBytes[entryPos + 2].toLong() and 0xFF) shl 8) or
                                        (moovBoxBytes[entryPos + 3].toLong() and 0xFF)
                    if (currentOffset >= moovOffset) {
                        val newOffset = (currentOffset + delta).coerceAtLeast(0L)
                        moovBoxBytes[entryPos] = ((newOffset shr 24) and 0xFF).toByte()
                        moovBoxBytes[entryPos + 1] = ((newOffset shr 16) and 0xFF).toByte()
                        moovBoxBytes[entryPos + 2] = ((newOffset shr 8) and 0xFF).toByte()
                        moovBoxBytes[entryPos + 3] = (newOffset and 0xFF).toByte()
                    }
                    entryPos += 4
                }
            } else if (boxType == "co64" && i + 16 <= moovBoxBytes.size) {
                // co64: 4 bytes size, 4 bytes type, 1 byte version, 3 bytes flags, 4 bytes entry count
                val entryCount = ((moovBoxBytes[i + 12].toInt() and 0xFF) shl 24) or
                                 ((moovBoxBytes[i + 13].toInt() and 0xFF) shl 16) or
                                 ((moovBoxBytes[i + 14].toInt() and 0xFF) shl 8) or
                                 (moovBoxBytes[i + 15].toInt() and 0xFF)
                var entryPos = i + 16
                val limit = (i + boxSize).coerceAtMost(moovBoxBytes.size)
                for (idx in 0 until entryCount) {
                    if (entryPos + 8 > limit) break
                    val currentOffset = ((moovBoxBytes[entryPos].toLong() and 0xFF) shl 56) or
                                        ((moovBoxBytes[entryPos + 1].toLong() and 0xFF) shl 48) or
                                        ((moovBoxBytes[entryPos + 2].toLong() and 0xFF) shl 40) or
                                        ((moovBoxBytes[entryPos + 3].toLong() and 0xFF) shl 32) or
                                        ((moovBoxBytes[entryPos + 4].toLong() and 0xFF) shl 24) or
                                        ((moovBoxBytes[entryPos + 5].toLong() and 0xFF) shl 16) or
                                        ((moovBoxBytes[entryPos + 6].toLong() and 0xFF) shl 8) or
                                        (moovBoxBytes[entryPos + 7].toLong() and 0xFF)
                    if (currentOffset >= moovOffset) {
                        val newOffset = (currentOffset + delta).coerceAtLeast(0L)
                        moovBoxBytes[entryPos] = ((newOffset shr 56) and 0xFF).toByte()
                        moovBoxBytes[entryPos + 1] = ((newOffset shr 48) and 0xFF).toByte()
                        moovBoxBytes[entryPos + 2] = ((newOffset shr 40) and 0xFF).toByte()
                        moovBoxBytes[entryPos + 3] = ((newOffset shr 32) and 0xFF).toByte()
                        moovBoxBytes[entryPos + 4] = ((newOffset shr 24) and 0xFF).toByte()
                        moovBoxBytes[entryPos + 5] = ((newOffset shr 16) and 0xFF).toByte()
                        moovBoxBytes[entryPos + 6] = ((newOffset shr 8) and 0xFF).toByte()
                        moovBoxBytes[entryPos + 7] = (newOffset and 0xFF).toByte()
                    }
                    entryPos += 8
                }
            }

            if (boxType == "trak" || boxType == "mdia" || boxType == "minf" || boxType == "stbl") {
                i += 8
            } else if (boxSize > 0 && boxSize <= moovBoxBytes.size - i) {
                i += boxSize
            } else {
                i++
            }
        }
    }

    private fun exportToPublicDownloads(sourcePath: String, fileName: String, mimeType: String): String {
        val sourceFile = File(sourcePath)
        if (!sourceFile.exists() || sourceFile.length() == 0L) {
            return sourcePath
        }

        val cleanName = fileName.replace(Regex("[\\\\/*?:\"<>|#]"), " ")
            .replace(Regex("\\s+"), " ")
            .trim()
        val finalFileName = if (cleanName.isNotBlank()) cleanName else "video_${System.currentTimeMillis()}.mp4"

        val publicDownloadsDir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
        if (!publicDownloadsDir.exists()) {
            try { publicDownloadsDir.mkdirs() } catch (_: Exception) {}
        }
        val directTargetFile = File(publicDownloadsDir, finalFileName)

        var resolvedPublicPath: String? = null

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            // Android 10+ (API 29+): Use MediaStore exclusively.
            // This writes the file to /storage/emulated/0/Download/<finalFileName>
            // and indexes it in Android MediaStore in one atomic operation without creating duplicates.
            try {
                val resolver = applicationContext.contentResolver

                // Delete any existing broken/pending rows or old files with same name so MediaStore never creates " (1)"
                try {
                    val selection = "${MediaStore.MediaColumns.DISPLAY_NAME} = ? AND ${MediaStore.MediaColumns.RELATIVE_PATH} LIKE ?"
                    val selectionArgs = arrayOf(finalFileName, "${Environment.DIRECTORY_DOWNLOADS}%")
                    resolver.delete(MediaStore.Downloads.EXTERNAL_CONTENT_URI, selection, selectionArgs)
                } catch (_: Exception) {}
                if (directTargetFile.exists()) {
                    try { directTargetFile.delete() } catch (_: Exception) {}
                }

                val contentValues = ContentValues().apply {
                    put(MediaStore.MediaColumns.DISPLAY_NAME, finalFileName)
                    put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
                    put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
                    put(MediaStore.MediaColumns.IS_PENDING, 1)
                }

                val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, contentValues)

                if (uri != null) {
                    var copySuccess = false
                    try {
                        resolver.openOutputStream(uri)?.use { outStream ->
                            sourceFile.inputStream().use { inStream ->
                                inStream.copyTo(outStream)
                            }
                        }
                        copySuccess = true
                    } catch (e: Exception) {
                        Log.e("MainActivity", "Failed writing to MediaStore stream", e)
                    }

                    if (copySuccess) {
                        contentValues.clear()
                        contentValues.put(MediaStore.MediaColumns.IS_PENDING, 0)
                        resolver.update(uri, contentValues, null, null)

                        // Query resolved physical file path
                        try {
                            resolver.query(uri, arrayOf(MediaStore.MediaColumns.DATA), null, null, null)?.use { cursor ->
                                if (cursor.moveToFirst()) {
                                    val dataIdx = cursor.getColumnIndex(MediaStore.MediaColumns.DATA)
                                    if (dataIdx != -1) {
                                        val path = cursor.getString(dataIdx)
                                        if (!path.isNullOrBlank()) {
                                            val f = File(path)
                                            if (f.exists() && f.length() > 0L) {
                                                resolvedPublicPath = f.absolutePath
                                            }
                                        }
                                    }
                                }
                            }
                        } catch (_: Exception) {}
                    }
                }
            } catch (e: Exception) {
                Log.e("MainActivity", "MediaStore Downloads insert failed", e)
            }
        } else {
            // Android 9 and below: Direct POSIX file copy
            try {
                sourceFile.copyTo(directTargetFile, overwrite = true)
                if (directTargetFile.exists() && directTargetFile.length() > 0L) {
                    resolvedPublicPath = directTargetFile.absolutePath
                }
            } catch (e: Exception) {
                Log.e("MainActivity", "Direct copy failed on legacy Android", e)
            }
        }

        // Fallback to direct target file if verified
        if (resolvedPublicPath.isNullOrBlank() && directTargetFile.exists() && directTargetFile.length() > 0L) {
            resolvedPublicPath = directTargetFile.absolutePath
        }

        val pathsToScan = mutableListOf<String>()
        if (!resolvedPublicPath.isNullOrBlank()) pathsToScan.add(resolvedPublicPath!!)
        if (directTargetFile.exists() && !pathsToScan.contains(directTargetFile.absolutePath)) pathsToScan.add(directTargetFile.absolutePath)
        if (pathsToScan.isEmpty()) pathsToScan.add(sourceFile.absolutePath)

        // 3. Trigger MediaScanner so system file managers & music players immediately index the file
        MediaScannerConnection.scanFile(
            applicationContext,
            pathsToScan.toTypedArray(),
            Array(pathsToScan.size) { mimeType },
            null
        )

        // Return resolved public path if available; otherwise return sourcePath so file is never lost!
        return resolvedPublicPath ?: sourcePath
    }

    private fun checkFileExists(filePath: String): Boolean {
        try {
            val file = File(filePath)
            if (file.exists() && file.length() > 0L) return true

            val fileName = file.name
            val publicDownloads = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), fileName)
            if (publicDownloads.exists() && publicDownloads.length() > 0L) return true

            val publicClipVault = File(File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), "ClipVault"), fileName)
            if (publicClipVault.exists() && publicClipVault.length() > 0L) return true

            val publicDlSub = File(File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), "VideoDownloader"), fileName)
            if (publicDlSub.exists() && publicDlSub.length() > 0L) return true

            val moviesClipVault = File(File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MOVIES), "ClipVault"), fileName)
            if (moviesClipVault.exists() && moviesClipVault.length() > 0L) return true

            val moviesFile = File(File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MOVIES), "VideoDownloader"), fileName)
            if (moviesFile.exists() && moviesFile.length() > 0L) return true

            val musicClipVault = File(File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MUSIC), "ClipVault"), fileName)
            if (musicClipVault.exists() && musicClipVault.length() > 0L) return true

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val projection = arrayOf(MediaStore.MediaColumns._ID)
                val selection = "${MediaStore.MediaColumns.DISPLAY_NAME} = ?"
                val selectionArgs = arrayOf(fileName)
                contentResolver.query(MediaStore.Downloads.EXTERNAL_CONTENT_URI, projection, selection, selectionArgs, null)?.use {
                    if (it.count > 0) return true
                }
                contentResolver.query(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, projection, selection, selectionArgs, null)?.use {
                    if (it.count > 0) return true
                }
                contentResolver.query(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, projection, selection, selectionArgs, null)?.use {
                    if (it.count > 0) return true
                }
            }
        } catch (_: Exception) {}
        return false
    }

    private fun resolveMediaUri(filePath: String): Uri? {
        if (filePath.isBlank()) return null
        if (filePath.startsWith("content://")) {
            return Uri.parse(filePath)
        }

        val targetFile = File(filePath)
        val fileName = targetFile.name
        val cleanName = fileName.replace(Regex("[\\\\/*?:\"<>|#]"), " ").replace(Regex("\\s+"), " ").trim()
        val candidateNames = listOf(fileName, cleanName).filter { it.isNotBlank() }.distinct()

        // 1. Try physical file existence with FileProvider
        var physicalFile: File? = if (targetFile.exists() && targetFile.length() > 0L) targetFile else null
        if (physicalFile == null) {
            for (cand in candidateNames) {
                val publicDl = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), cand)
                if (publicDl.exists() && publicDl.length() > 0L) {
                    physicalFile = publicDl
                    break
                }
                val publicDlSub = File(File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), "VideoDownloader"), cand)
                if (publicDlSub.exists() && publicDlSub.length() > 0L) {
                    physicalFile = publicDlSub
                    break
                }
                val publicMovies = File(File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MOVIES), "VideoDownloader"), cand)
                if (publicMovies.exists() && publicMovies.length() > 0L) {
                    physicalFile = publicMovies
                    break
                }
                val extFiles = applicationContext.getExternalFilesDir(null)
                if (extFiles != null) {
                    val appExt = File(extFiles, cand)
                    if (appExt.exists() && appExt.length() > 0L) {
                        physicalFile = appExt
                        break
                    }
                }
                val appDocs = File(applicationContext.filesDir, cand)
                if (appDocs.exists() && appDocs.length() > 0L) {
                    physicalFile = appDocs
                    break
                }
                val appCache = File(applicationContext.cacheDir, cand)
                if (appCache.exists() && appCache.length() > 0L) {
                    physicalFile = appCache
                    break
                }
            }
        }

        if (physicalFile != null) {
            try {
                val authority = "${applicationContext.packageName}.fileprovider"
                return FileProvider.getUriForFile(applicationContext, authority, physicalFile)
            } catch (e: Exception) {
                Log.w("MainActivity", "FileProvider.getUriForFile failed for: ${physicalFile.absolutePath}", e)
            }
        }

        // 2. Query MediaStore across Downloads, Video, Audio, and Images collections
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val resolver = applicationContext.contentResolver
            val collections = listOf(
                MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                MediaStore.Video.Media.EXTERNAL_CONTENT_URI,
                MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                MediaStore.Images.Media.EXTERNAL_CONTENT_URI
            )
            for (collectionUri in collections) {
                for (cand in candidateNames) {
                    try {
                        val projection = arrayOf(MediaStore.MediaColumns._ID)
                        val selection = "${MediaStore.MediaColumns.DISPLAY_NAME} = ?"
                        val selectionArgs = arrayOf(cand)
                        resolver.query(collectionUri, projection, selection, selectionArgs, null)?.use { cursor ->
                            if (cursor.moveToFirst()) {
                                val id = cursor.getLong(cursor.getColumnIndexOrThrow(MediaStore.MediaColumns._ID))
                                return ContentUris.withAppendedId(collectionUri, id)
                            }
                        }
                    } catch (e: Exception) {
                        Log.w("MainActivity", "MediaStore query error for $cand in $collectionUri", e)
                    }
                }
            }
        }

        // 3. Fallback: If physical file exists, return Uri.fromFile as last resort
        if (physicalFile != null) {
            return Uri.fromFile(physicalFile)
        }

        return null
    }

    private fun openWithSystemPlayer(filePath: String, mimeType: String): Boolean {
        try {
            val uri = resolveMediaUri(filePath)
            if (uri == null) {
                Log.w("MainActivity", "openWithSystemPlayer: Could not resolve Uri for $filePath")
                return false
            }

            val effectiveMime = if (mimeType.isNotBlank() && mimeType != "*/*") mimeType else "video/*"
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, effectiveMime)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            val chooser = Intent.createChooser(intent, "Play Video").apply {
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            val resInfoList = packageManager.queryIntentActivities(chooser, PackageManager.MATCH_DEFAULT_ONLY)
            for (resolveInfo in resInfoList) {
                val pkgName = resolveInfo.activityInfo.packageName
                grantUriPermission(pkgName, uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivity(chooser)
            return true
        } catch (e: Exception) {
            Log.e("MainActivity", "Failed to open video with system player", e)
            return false
        }
    }

    private fun shareMediaFile(filePath: String, mimeType: String, title: String?): Boolean {
        try {
            val uri = resolveMediaUri(filePath)
            if (uri == null) {
                Log.w("MainActivity", "shareMediaFile: Could not resolve Uri for $filePath")
                return false
            }

            val effectiveMime = if (mimeType.isNotBlank() && mimeType != "*/*") mimeType else "video/*"
            val intent = Intent(Intent.ACTION_SEND).apply {
                type = effectiveMime
                putExtra(Intent.EXTRA_STREAM, uri)
                if (!title.isNullOrBlank()) {
                    putExtra(Intent.EXTRA_TEXT, title)
                    putExtra(Intent.EXTRA_SUBJECT, title)
                }
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            val chooser = Intent.createChooser(intent, "Share Media").apply {
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            val resInfoList = packageManager.queryIntentActivities(chooser, PackageManager.MATCH_DEFAULT_ONLY)
            for (resolveInfo in resInfoList) {
                val pkgName = resolveInfo.activityInfo.packageName
                grantUriPermission(pkgName, uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivity(chooser)
            return true
        } catch (e: Exception) {
            Log.e("MainActivity", "Failed to share media file", e)
            return false
        }
    }

    private fun deleteMediaFile(filePath: String): Boolean {
        var anyDeleted = false
        try {
            val targetFile = File(filePath)
            val fileName = targetFile.name
            val cleanName = fileName.replace(Regex("[\\\\/*?:\"<>|#]"), " ").replace(Regex("\\s+"), " ").trim()
            val candidateNames = listOf(fileName, cleanName).distinct()

            // 1. Delete physical file if accessible
            if (targetFile.exists()) {
                if (targetFile.delete()) anyDeleted = true
            }

            for (cand in candidateNames) {
                // Also check public downloads
                val publicDl = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), cand)
                if (publicDl.exists()) {
                    if (publicDl.delete()) anyDeleted = true
                }
                val publicDlSub = File(File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), "VideoDownloader"), cand)
                if (publicDlSub.exists()) {
                    if (publicDlSub.delete()) anyDeleted = true
                }

                // 2. Delete from MediaStore (Android 10+)
                val resolver = applicationContext.contentResolver
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    try {
                        val count = resolver.delete(
                            MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                            "${MediaStore.MediaColumns.DISPLAY_NAME} = ?",
                            arrayOf(cand)
                        )
                        if (count > 0) anyDeleted = true
                    } catch (_: Exception) {}
                }

                // 3. Delete from Video & Audio & Images MediaStore
                try {
                    val videoCount = resolver.delete(
                        MediaStore.Video.Media.EXTERNAL_CONTENT_URI,
                        "${MediaStore.MediaColumns.DISPLAY_NAME} = ?",
                        arrayOf(cand)
                    )
                    if (videoCount > 0) anyDeleted = true
                } catch (_: Exception) {}

                try {
                    val audioCount = resolver.delete(
                        MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                        "${MediaStore.MediaColumns.DISPLAY_NAME} = ?",
                        arrayOf(cand)
                    )
                    if (audioCount > 0) anyDeleted = true
                } catch (_: Exception) {}
            }

            // 4. Trigger rescan
            try {
                val scanPaths = mutableListOf(targetFile.absolutePath)
                for (cand in candidateNames) {
                    scanPaths.add(File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), cand).absolutePath)
                    scanPaths.add(File(File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), "VideoDownloader"), cand).absolutePath)
                }
                MediaScannerConnection.scanFile(
                    applicationContext,
                    scanPaths.distinct().toTypedArray(),
                    null,
                    null
                )
            } catch (_: Exception) {}

            return anyDeleted
        } catch (e: Exception) {
            Log.e("MainActivity", "Failed to delete media file: $filePath", e)
            return false
        }
    }

    private fun openInFileManager(filePath: String?): Boolean {
        // 1. Try launching Downloads via DownloadManager
        try {
            val intent = Intent(DownloadManager.ACTION_VIEW_DOWNLOADS).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            return true
        } catch (_: Exception) {}

        // 2. Try launching Downloads folder via MediaStore Content URI
        try {
            val uri = Uri.parse("content://media/external/downloads")
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "resource/folder")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            return true
        } catch (_: Exception) {}

        // 3. Try viewing file location with FileProvider
        if (!filePath.isNullOrBlank()) {
            try {
                val f = File(filePath)
                if (f.exists()) {
                    val authority = "${applicationContext.packageName}.fileprovider"
                    val contentUri = FileProvider.getUriForFile(applicationContext, authority, f)
                    val intent = Intent(Intent.ACTION_VIEW).apply {
                        setDataAndType(contentUri, "*/*")
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    startActivity(Intent.createChooser(intent, "Open in Files").apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    })
                    return true
                }
            } catch (_: Exception) {}
        }

        return false
    }

    private fun hasStoragePermissions(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R && Environment.isExternalStorageManager()) {
            return true
        }
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ContextCompat.checkSelfPermission(this, Manifest.permission.READ_MEDIA_IMAGES) == PackageManager.PERMISSION_GRANTED &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.READ_MEDIA_VIDEO) == PackageManager.PERMISSION_GRANTED
        } else {
            ContextCompat.checkSelfPermission(this, Manifest.permission.READ_EXTERNAL_STORAGE) == PackageManager.PERMISSION_GRANTED
        }
    }

    private fun requestStoragePermissions(callback: (Boolean) -> Unit) {
        if (hasStoragePermissions()) {
            callback(true)
            return
        }
        permissionCallback = callback
        val permissions = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            arrayOf(Manifest.permission.READ_MEDIA_IMAGES, Manifest.permission.READ_MEDIA_VIDEO)
        } else {
            arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE)
        }
        ActivityCompat.requestPermissions(this, permissions, PERMISSION_REQUEST_CODE)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == PERMISSION_REQUEST_CODE) {
            val allGranted = grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            permissionCallback?.invoke(allGranted || hasStoragePermissions())
            permissionCallback = null
        }
    }

    private fun scanWhatsAppStatuses(appType: String): List<Map<String, Any>> {
        val results = mutableListOf<Map<String, Any>>()
        val visitedPaths = mutableSetOf<String>()

        val scanWA = (appType == "all" || appType == "whatsapp")
        val scanWB = (appType == "all" || appType == "whatsappBusiness")

        // 1. Direct File Scan across all known file system locations
        val directories = mutableListOf<Pair<File, String>>()

        if (scanWA) {
            directories.add(Pair(File("/storage/emulated/0/Android/media/com.whatsapp/WhatsApp/Media/.Statuses"), "whatsapp"))
            directories.add(Pair(File("/storage/emulated/0/WhatsApp/Media/.Statuses"), "whatsapp"))
            directories.add(Pair(File(Environment.getExternalStorageDirectory(), "Android/media/com.whatsapp/WhatsApp/Media/.Statuses"), "whatsapp"))
            directories.add(Pair(File(Environment.getExternalStorageDirectory(), "WhatsApp/Media/.Statuses"), "whatsapp"))
            directories.add(Pair(File("/storage/emulated/0/Android/media/com.gbwhatsapp/GBWhatsApp/Media/.Statuses"), "whatsapp"))
            directories.add(Pair(File("/storage/emulated/0/GBWhatsApp/Media/.Statuses"), "whatsapp"))
            directories.add(Pair(File("/storage/emulated/0/Android/media/com.fmwhatsapp/FMWhatsApp/Media/.Statuses"), "whatsapp"))
            directories.add(Pair(File("/storage/emulated/0/Android/media/com.yowhatsapp/YoWhatsApp/Media/.Statuses"), "whatsapp"))
            directories.add(Pair(File("/storage/emulated/0/Android/media/com.whatsappplus/WhatsAppPlus/Media/.Statuses"), "whatsapp"))
            directories.add(Pair(File("/storage/emulated/999/Android/media/com.whatsapp/WhatsApp/Media/.Statuses"), "whatsapp"))
            directories.add(Pair(File("/storage/emulated/999/WhatsApp/Media/.Statuses"), "whatsapp"))
            directories.add(Pair(File("/storage/emulated/10/Android/media/com.whatsapp/WhatsApp/Media/.Statuses"), "whatsapp"))
            directories.add(Pair(File("/storage/emulated/10/WhatsApp/Media/.Statuses"), "whatsapp"))
        }

        if (scanWB) {
            directories.add(Pair(File("/storage/emulated/0/Android/media/com.whatsapp.w4b/WhatsApp Business/Media/.Statuses"), "whatsappBusiness"))
            directories.add(Pair(File("/storage/emulated/0/WhatsApp Business/Media/.Statuses"), "whatsappBusiness"))
            directories.add(Pair(File(Environment.getExternalStorageDirectory(), "Android/media/com.whatsapp.w4b/WhatsApp Business/Media/.Statuses"), "whatsappBusiness"))
            directories.add(Pair(File(Environment.getExternalStorageDirectory(), "WhatsApp Business/Media/.Statuses"), "whatsappBusiness"))
            directories.add(Pair(File("/storage/emulated/999/Android/media/com.whatsapp.w4b/WhatsApp Business/Media/.Statuses"), "whatsappBusiness"))
            directories.add(Pair(File("/storage/emulated/999/WhatsApp Business/Media/.Statuses"), "whatsappBusiness"))
            directories.add(Pair(File("/storage/emulated/10/Android/media/com.whatsapp.w4b/WhatsApp Business/Media/.Statuses"), "whatsappBusiness"))
            directories.add(Pair(File("/storage/emulated/10/WhatsApp Business/Media/.Statuses"), "whatsappBusiness"))
        }

        for ((dir, sourceApp) in directories) {
            try {
                if (dir.exists() && dir.isDirectory && dir.canRead()) {
                    val files = dir.listFiles()
                    if (files != null) {
                        for (file in files) {
                            if (file.isFile && file.length() > 0L) {
                                val name = file.name
                                if (name.startsWith(".nomedia", ignoreCase = true) || name.startsWith(".")) continue
                                val ext = file.extension.lowercase()
                                if (ext == "jpg" || ext == "jpeg" || ext == "png" || ext == "mp4") {
                                    if (visitedPaths.add(name)) {
                                        val isVid = (ext == "mp4")
                                        val thumbPath = if (isVid) getVideoThumbnail(file.absolutePath) else null
                                        results.add(mapOf(
                                            "path" to file.absolutePath,
                                            "fileName" to name,
                                            "isVideo" to isVid,
                                            "thumbnailPath" to (thumbPath ?: ""),
                                            "fileSize" to file.length(),
                                            "modifiedTime" to file.lastModified(),
                                            "appType" to sourceApp
                                        ))
                                    }
                                }
                            }
                        }
                    }
                }
            } catch (e: Exception) {
                Log.w("MainActivity", "Error scanning directory: ${dir.absolutePath}", e)
            }
        }

        // 2. Scan via persisted SAF Tree URIs (crucial for Android 11+ Scoped Storage)
        if (scanWA) {
            val waTreeUri = getPersistedTreeUri("whatsapp")
            if (waTreeUri != null) {
                scanSafTree(waTreeUri, "whatsapp", visitedPaths, results)
            }
        }
        if (scanWB) {
            val wbTreeUri = getPersistedTreeUri("whatsappBusiness")
            if (wbTreeUri != null) {
                scanSafTree(wbTreeUri, "whatsappBusiness", visitedPaths, results)
            }
        }

        results.sortByDescending { (it["modifiedTime"] as? Long) ?: 0L }
        return results
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == AppUpdateHelper.UPDATE_REQUEST_CODE) {
            if (::appUpdateHelper.isInitialized) {
                appUpdateHelper.handleActivityResult(resultCode)
            }
        }
        if (requestCode == SAF_REQUEST_CODE_WA || requestCode == SAF_REQUEST_CODE_WB) {
            val isBusiness = (requestCode == SAF_REQUEST_CODE_WB)
            val treeUri = data?.data
            if (resultCode == RESULT_OK && treeUri != null) {
                try {
                    val takeFlags = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                    contentResolver.takePersistableUriPermission(treeUri, takeFlags)

                    val prefKey = if (isBusiness) "saf_tree_wb" else "saf_tree_wa"
                    getSharedPreferences("whatsapp_status_prefs", MODE_PRIVATE)
                        .edit()
                        .putString(prefKey, treeUri.toString())
                        .apply()

                    safResultCallback?.invoke(true)
                } catch (e: Exception) {
                    Log.e("MainActivity", "Failed to persist tree URI", e)
                    val prefKey = if (isBusiness) "saf_tree_wb" else "saf_tree_wa"
                    getSharedPreferences("whatsapp_status_prefs", MODE_PRIVATE)
                        .edit()
                        .putString(prefKey, treeUri.toString())
                        .apply()
                    safResultCallback?.invoke(true)
                }
            } else {
                safResultCallback?.invoke(false)
            }
            safResultCallback = null
        }
    }

    private fun getPersistedTreeUri(appType: String): Uri? {
        val prefKey = if (appType == "whatsappBusiness") "saf_tree_wb" else "saf_tree_wa"
        val uriStr = getSharedPreferences("whatsapp_status_prefs", MODE_PRIVATE).getString(prefKey, null) ?: return null
        return try { Uri.parse(uriStr) } catch (_: Exception) { null }
    }

    private fun hasFolderPermission(appType: String): Boolean {
        // 1. If All Files Access is granted on Android 11+, we have full access
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R && Environment.isExternalStorageManager()) {
            return true
        }

        // 2. Check persisted SAF tree URI
        val treeUri = getPersistedTreeUri(appType)
        if (treeUri != null) {
            val hasPersisted = contentResolver.persistedUriPermissions.any {
                it.uri == treeUri && it.isReadPermission
            }
            if (hasPersisted) {
                try {
                    val doc = DocumentFile.fromTreeUri(applicationContext, treeUri)
                    if (doc != null && doc.canRead()) return true
                } catch (_: Exception) {}
            }
            try {
                val doc = DocumentFile.fromTreeUri(applicationContext, treeUri)
                if (doc != null && doc.canRead()) return true
            } catch (_: Exception) {}
        }

        // 3. Check direct file access (Android 10 & below, or Android 11/12 with storage permission)
        val isBusiness = (appType == "whatsappBusiness")
        val dirs = if (isBusiness) {
            listOf(
                File("/storage/emulated/0/Android/media/com.whatsapp.w4b/WhatsApp Business/Media/.Statuses"),
                File("/storage/emulated/0/WhatsApp Business/Media/.Statuses"),
                File(Environment.getExternalStorageDirectory(), "Android/media/com.whatsapp.w4b/WhatsApp Business/Media/.Statuses"),
                File(Environment.getExternalStorageDirectory(), "WhatsApp Business/Media/.Statuses")
            )
        } else {
            listOf(
                File("/storage/emulated/0/Android/media/com.whatsapp/WhatsApp/Media/.Statuses"),
                File("/storage/emulated/0/WhatsApp/Media/.Statuses"),
                File("/storage/emulated/0/Android/media/com.gbwhatsapp/GBWhatsApp/Media/.Statuses"),
                File(Environment.getExternalStorageDirectory(), "Android/media/com.whatsapp/WhatsApp/Media/.Statuses"),
                File(Environment.getExternalStorageDirectory(), "WhatsApp/Media/.Statuses")
            )
        }

        for (dir in dirs) {
            if (dir.exists() && dir.canRead()) {
                return true
            }
        }

        return false
    }

    private fun requestFolderPermission(appType: String, callback: (Boolean) -> Unit) {
        safResultCallback = callback
        val isBusiness = (appType == "whatsappBusiness")
        val reqCode = if (isBusiness) SAF_REQUEST_CODE_WB else SAF_REQUEST_CODE_WA

        val targetPath = if (isBusiness) {
            "Android%2Fmedia%2Fcom.whatsapp.w4b%2FWhatsApp%20Business%2FMedia"
        } else {
            "Android%2Fmedia%2Fcom.whatsapp%2FWhatsApp%2FMedia"
        }

        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                Intent.FLAG_GRANT_PREFIX_URI_PERMISSION
            )
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val waFolder = if (isBusiness) {
                    File(Environment.getExternalStorageDirectory(), "Android/media/com.whatsapp.w4b")
                } else {
                    File(Environment.getExternalStorageDirectory(), "Android/media/com.whatsapp")
                }
                val path = if (waFolder.exists()) {
                    targetPath
                } else {
                    if (isBusiness) "WhatsApp%20Business%2FMedia" else "WhatsApp%2FMedia"
                }
                val uri = Uri.parse("content://com.android.externalstorage.documents/document/primary%3A$path")
                putExtra(DocumentsContract.EXTRA_INITIAL_URI, uri)
            }
        }
        try {
            startActivityForResult(intent, reqCode)
        } catch (e: Exception) {
            Log.e("MainActivity", "Failed to launch OPEN_DOCUMENT_TREE", e)
            callback(false)
            safResultCallback = null
        }
    }

    private fun scanSafTree(treeUri: Uri, appType: String, visitedNames: MutableSet<String>, results: MutableList<Map<String, Any>>) {
        val isBusiness = (appType == "whatsappBusiness")
        val treeDocId = DocumentsContract.getTreeDocumentId(treeUri) ?: ""

        val candidateStatusDocIds = mutableListOf<String>()

        if (treeDocId.endsWith("/.Statuses")) {
            candidateStatusDocIds.add(treeDocId)
        } else {
            if (isBusiness) {
                candidateStatusDocIds.add("primary:Android/media/com.whatsapp.w4b/WhatsApp Business/Media/.Statuses")
                candidateStatusDocIds.add("primary:WhatsApp Business/Media/.Statuses")
                if (treeDocId.isNotEmpty()) {
                    candidateStatusDocIds.add("$treeDocId/.Statuses")
                    candidateStatusDocIds.add("$treeDocId/Media/.Statuses")
                }
            } else {
                candidateStatusDocIds.add("primary:Android/media/com.whatsapp/WhatsApp/Media/.Statuses")
                candidateStatusDocIds.add("primary:WhatsApp/Media/.Statuses")
                candidateStatusDocIds.add("primary:Android/media/com.gbwhatsapp/GBWhatsApp/Media/.Statuses")
                candidateStatusDocIds.add("primary:GBWhatsApp/Media/.Statuses")
                if (treeDocId.isNotEmpty()) {
                    candidateStatusDocIds.add("$treeDocId/.Statuses")
                    candidateStatusDocIds.add("$treeDocId/Media/.Statuses")
                }
            }
        }

        val cacheFolder = File(cacheDir, "whatsapp_statuses")
        if (!cacheFolder.exists()) cacheFolder.mkdirs()

        var scannedAny = false

        for (statusDocId in candidateStatusDocIds.distinct()) {
            try {
                val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, statusDocId)
                val projection = arrayOf(
                    DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                    DocumentsContract.Document.COLUMN_DISPLAY_NAME,
                    DocumentsContract.Document.COLUMN_MIME_TYPE,
                    DocumentsContract.Document.COLUMN_SIZE,
                    DocumentsContract.Document.COLUMN_LAST_MODIFIED
                )

                contentResolver.query(childrenUri, projection, null, null, null)?.use { cursor ->
                    val idIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DOCUMENT_ID)
                    val nameIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DISPLAY_NAME)
                    val mimeIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_MIME_TYPE)
                    val sizeIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_SIZE)
                    val modIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_LAST_MODIFIED)

                    while (cursor.moveToNext()) {
                        val docId = if (idIdx != -1) cursor.getString(idIdx) else null ?: continue
                        val name = if (nameIdx != -1) cursor.getString(nameIdx) else null ?: continue
                        if (name.startsWith(".nomedia", ignoreCase = true) || name.startsWith(".")) continue

                        val ext = name.substringAfterLast('.', "").lowercase()
                        val mime = if (mimeIdx != -1) cursor.getString(mimeIdx) ?: "" else ""
                        val isVideo = (ext == "mp4" || mime.startsWith("video/"))
                        val isImage = (ext == "jpg" || ext == "jpeg" || ext == "png" || mime.startsWith("image/"))

                        if (isImage || isVideo) {
                            if (visitedNames.add(name)) {
                                scannedAny = true
                                val fileSize = if (sizeIdx != -1) cursor.getLong(sizeIdx) else 0L
                                val lastMod = if (modIdx != -1) cursor.getLong(modIdx) else System.currentTimeMillis()
                                val fileDocUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, docId)

                                val cachedFile = File(cacheFolder, name)
                                if (!cachedFile.exists() || cachedFile.length() == 0L || (fileSize > 0L && cachedFile.length() != fileSize)) {
                                    try {
                                        contentResolver.openInputStream(fileDocUri)?.use { input ->
                                            cachedFile.outputStream().use { output ->
                                                input.copyTo(output)
                                            }
                                        }
                                    } catch (e: Exception) {
                                        Log.e("MainActivity", "Failed caching status file $name", e)
                                    }
                                }

                                val finalPath = if (cachedFile.exists() && cachedFile.length() > 0L) {
                                    cachedFile.absolutePath
                                } else {
                                    fileDocUri.toString()
                                }

                                val thumbPath = if (isVideo) getVideoThumbnail(finalPath) else null

                                results.add(mapOf(
                                    "path" to finalPath,
                                    "fileName" to name,
                                    "isVideo" to isVideo,
                                    "thumbnailPath" to (thumbPath ?: ""),
                                    "fileSize" to if (cachedFile.exists()) cachedFile.length() else fileSize,
                                    "modifiedTime" to lastMod,
                                    "appType" to appType
                                ))
                            }
                        }
                    }
                }
                if (scannedAny) {
                    break
                }
            } catch (e: Exception) {
                Log.d("MainActivity", "Querying candidate statusDocId $statusDocId: ${e.message}")
            }
        }

        // Fallback: If direct candidate query returned nothing, try DocumentFile tree inspection
        if (!scannedAny) {
            try {
                val rootDoc = DocumentFile.fromTreeUri(applicationContext, treeUri)
                if (rootDoc != null && rootDoc.isDirectory) {
                    scanDocFileRecursive(rootDoc, treeUri, appType, visitedNames, results, cacheFolder, 0)
                }
            } catch (e: Exception) {
                Log.e("MainActivity", "Fallback scan error: ${e.message}")
            }
        }
    }

    private fun scanDocFileRecursive(
        dir: DocumentFile,
        treeUri: Uri,
        appType: String,
        visitedNames: MutableSet<String>,
        results: MutableList<Map<String, Any>>,
        cacheFolder: File,
        depth: Int
    ) {
        if (depth > 3) return
        val children = dir.listFiles()
        for (child in children) {
            if (child.isDirectory) {
                val name = child.name ?: ""
                if (name == ".Statuses" || name == "Media" || name.contains("WhatsApp", ignoreCase = true)) {
                    scanDocFileRecursive(child, treeUri, appType, visitedNames, results, cacheFolder, depth + 1)
                }
            } else if (child.isFile) {
                val name = child.name ?: continue
                if (name.startsWith(".nomedia", ignoreCase = true) || name.startsWith(".")) continue
                val ext = name.substringAfterLast('.', "").lowercase()
                val isVideo = (ext == "mp4" || (child.type ?: "").startsWith("video/"))
                val isImage = (ext == "jpg" || ext == "jpeg" || ext == "png" || (child.type ?: "").startsWith("image/"))
                if (isImage || isVideo) {
                    if (visitedNames.add(name)) {
                        val cachedFile = File(cacheFolder, name)
                        if (!cachedFile.exists() || cachedFile.length() == 0L) {
                            try {
                                contentResolver.openInputStream(child.uri)?.use { input ->
                                    cachedFile.outputStream().use { output ->
                                        input.copyTo(output)
                                    }
                                }
                            } catch (_: Exception) {}
                        }
                        val finalPath = if (cachedFile.exists() && cachedFile.length() > 0L) cachedFile.absolutePath else child.uri.toString()
                        val thumbPath = if (isVideo) getVideoThumbnail(finalPath) else null
                        results.add(mapOf(
                            "path" to finalPath,
                            "fileName" to name,
                            "isVideo" to isVideo,
                            "thumbnailPath" to (thumbPath ?: ""),
                            "fileSize" to if (cachedFile.exists()) cachedFile.length() else child.length(),
                            "modifiedTime" to child.lastModified(),
                            "appType" to appType
                        ))
                    }
                }
            }
        }
    }

    private fun saveStatusMedia(sourcePath: String, fileName: String, isVideo: Boolean): String? {
        val isContentUri = sourcePath.startsWith("content://")
        val sourceFile = if (!isContentUri) File(sourcePath) else null

        if (sourceFile != null && (!sourceFile.exists() || sourceFile.length() == 0L)) return null

        val ext = if (sourceFile != null) {
            sourceFile.extension.lowercase().ifEmpty { if (isVideo) "mp4" else "jpg" }
        } else {
            if (isVideo) "mp4" else "jpg"
        }
        val finalFileName = if (fileName.contains(".")) fileName else "status_${System.currentTimeMillis()}.$ext"
        val mimeType = if (isVideo) "video/mp4" else (if (ext == "png") "image/png" else "image/jpeg")

        var savedPath: String? = null

        val openInputStream: () -> java.io.InputStream? = {
            if (isContentUri) {
                contentResolver.openInputStream(Uri.parse(sourcePath))
            } else {
                sourceFile?.inputStream()
            }
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val resolver = applicationContext.contentResolver
            val subFolder = if (isVideo) "Movies/WhatsAppStatus" else "Pictures/WhatsAppStatus"
            val targetUri = if (isVideo) MediaStore.Video.Media.EXTERNAL_CONTENT_URI else MediaStore.Images.Media.EXTERNAL_CONTENT_URI

            try {
                try {
                    resolver.delete(targetUri, "${MediaStore.MediaColumns.DISPLAY_NAME} = ?", arrayOf(finalFileName))
                } catch (_: Exception) {}

                val contentValues = ContentValues().apply {
                    put(MediaStore.MediaColumns.DISPLAY_NAME, finalFileName)
                    put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
                    put(MediaStore.MediaColumns.RELATIVE_PATH, subFolder)
                    put(MediaStore.MediaColumns.IS_PENDING, 1)
                }

                val uri = resolver.insert(targetUri, contentValues)
                if (uri != null) {
                    var copySuccess = false
                    try {
                        resolver.openOutputStream(uri)?.use { out ->
                            openInputStream()?.use { input ->
                                input.copyTo(out)
                                copySuccess = true
                            }
                        }
                    } catch (e: Exception) {
                        Log.e("MainActivity", "Failed copying status stream to MediaStore", e)
                    }

                    if (copySuccess) {
                        contentValues.clear()
                        contentValues.put(MediaStore.MediaColumns.IS_PENDING, 0)
                        resolver.update(uri, contentValues, null, null)

                        resolver.query(uri, arrayOf(MediaStore.MediaColumns.DATA), null, null, null)?.use { cursor ->
                            if (cursor.moveToFirst()) {
                                val idx = cursor.getColumnIndex(MediaStore.MediaColumns.DATA)
                                if (idx != -1) {
                                    savedPath = cursor.getString(idx)
                                }
                            }
                        }
                    }
                }
            } catch (e: Exception) {
                Log.e("MainActivity", "MediaStore status save failed", e)
            }
        }

        if (savedPath.isNullOrBlank()) {
            val baseDir = if (isVideo) {
                Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MOVIES)
            } else {
                Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES)
            }
            val statusDir = File(baseDir, "WhatsAppStatus")
            if (!statusDir.exists()) statusDir.mkdirs()
            val destFile = File(statusDir, finalFileName)
            try {
                openInputStream()?.use { input ->
                    destFile.outputStream().use { output ->
                        input.copyTo(output)
                    }
                }
                if (destFile.exists() && destFile.length() > 0L) {
                    savedPath = destFile.absolutePath
                }
            } catch (e: Exception) {
                Log.e("MainActivity", "Direct status copy failed", e)
            }
        }

        val finalPath = savedPath ?: sourcePath
        if (!finalPath.startsWith("content://")) {
            MediaScannerConnection.scanFile(
                applicationContext,
                arrayOf(finalPath),
                arrayOf(mimeType),
                null
            )
        }

        return savedPath ?: (if (!isContentUri) sourcePath else null)
    }

    private fun isStatusSaved(fileName: String, isVideo: Boolean): Boolean {
        try {
            val picturesDir = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES), "WhatsAppStatus")
            if (File(picturesDir, fileName).exists()) return true

            val moviesDir = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MOVIES), "WhatsAppStatus")
            if (File(moviesDir, fileName).exists()) return true

            val downloadDir = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), "WhatsAppStatus")
            if (File(downloadDir, fileName).exists()) return true

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val targetUri = if (isVideo) MediaStore.Video.Media.EXTERNAL_CONTENT_URI else MediaStore.Images.Media.EXTERNAL_CONTENT_URI
                val projection = arrayOf(MediaStore.MediaColumns._ID)
                val selection = "${MediaStore.MediaColumns.DISPLAY_NAME} = ?"
                contentResolver.query(targetUri, projection, selection, arrayOf(fileName), null)?.use {
                    if (it.count > 0) return true
                }
            }
        } catch (_: Exception) {}
        return false
    }

    private fun isWhatsAppInstalled(appType: String): Boolean {
        val packages = if (appType == "whatsappBusiness") {
            listOf("com.whatsapp.w4b")
        } else {
            listOf("com.whatsapp", "com.gbwhatsapp", "com.fmwhatsapp", "com.yowhatsapp", "com.whatsapp4b")
        }

        for (pkg in packages) {
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    packageManager.getPackageInfo(pkg, PackageManager.PackageInfoFlags.of(0))
                } else {
                    @Suppress("DEPRECATION")
                    packageManager.getPackageInfo(pkg, 0)
                }
                return true
            } catch (_: Exception) {}
            try {
                if (packageManager.getLaunchIntentForPackage(pkg) != null) {
                    return true
                }
            } catch (_: Exception) {}
        }

        // Check if WhatsApp directories exist on external storage
        val checkDirs = if (appType == "whatsappBusiness") {
            listOf(
                File("/storage/emulated/0/Android/media/com.whatsapp.w4b"),
                File("/storage/emulated/0/WhatsApp Business"),
                File(Environment.getExternalStorageDirectory(), "Android/media/com.whatsapp.w4b"),
                File(Environment.getExternalStorageDirectory(), "WhatsApp Business")
            )
        } else {
            listOf(
                File("/storage/emulated/0/Android/media/com.whatsapp"),
                File("/storage/emulated/0/WhatsApp"),
                File("/storage/emulated/0/Android/media/com.gbwhatsapp"),
                File("/storage/emulated/0/GBWhatsApp"),
                File(Environment.getExternalStorageDirectory(), "Android/media/com.whatsapp"),
                File(Environment.getExternalStorageDirectory(), "WhatsApp")
            )
        }
        for (dir in checkDirs) {
            if (dir.exists()) return true
        }

        // Check if tree URI is persisted
        if (getPersistedTreeUri(appType) != null) return true

        return false
    }

    private fun openWhatsAppApp(appType: String): Boolean {
        val packages = if (appType == "whatsappBusiness") {
            listOf("com.whatsapp.w4b")
        } else {
            listOf("com.whatsapp", "com.gbwhatsapp", "com.fmwhatsapp", "com.yowhatsapp", "com.whatsapp4b", "com.whatsapp.w4b")
        }

        for (pkg in packages) {
            val launchIntent = packageManager.getLaunchIntentForPackage(pkg)
            if (launchIntent != null) {
                launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(launchIntent)
                return true
            }
        }
        return false
    }

    private fun openPlayStore(packageName: String): Boolean {
        return try {
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$packageName")).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            true
        } catch (_: Exception) {
            try {
                val intent = Intent(Intent.ACTION_VIEW, Uri.parse("https://play.google.com/store/apps/details?id=$packageName")).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(intent)
                true
            } catch (_: Exception) {
                false
            }
        }
    }

    private fun getVideoThumbnail(videoPath: String): String? {
        try {
            val cacheDir = File(applicationContext.cacheDir, "whatsapp_thumbs")
            if (!cacheDir.exists()) cacheDir.mkdirs()

            val hash = videoPath.hashCode().toString()
            val thumbFile = File(cacheDir, "thumb_$hash.jpg")
            if (thumbFile.exists() && thumbFile.length() > 0L) {
                return thumbFile.absolutePath
            }

            val retriever = MediaMetadataRetriever()
            try {
                if (videoPath.startsWith("content://")) {
                    retriever.setDataSource(applicationContext, Uri.parse(videoPath))
                } else {
                    val file = File(videoPath)
                    if (!file.exists() || file.length() == 0L) return null
                    retriever.setDataSource(videoPath)
                }

                val bitmap = retriever.getFrameAtTime(1000000, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                    ?: retriever.getFrameAtTime(0, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                    ?: retriever.frameAtTime

                if (bitmap != null) {
                    thumbFile.outputStream().use { out ->
                        bitmap.compress(Bitmap.CompressFormat.JPEG, 85, out)
                    }
                    bitmap.recycle()
                    if (thumbFile.exists() && thumbFile.length() > 0L) {
                        return thumbFile.absolutePath
                    }
                }
            } finally {
                try { retriever.release() } catch (_: Exception) {}
            }
        } catch (e: Exception) {
            Log.e("MainActivity", "Failed generating video thumbnail: $videoPath", e)
        }
        return null
    }
}
