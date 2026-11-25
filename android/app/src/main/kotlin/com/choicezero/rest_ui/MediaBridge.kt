package com.choicezero.rest_ui

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.media.MediaMetadata
import android.media.session.MediaController
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

/**
 * Bridges the device's active media session to Flutter.
 *
 * Method channel `rest_ui/media`: hasAccess, openAccessSettings, refresh,
 * toggle, next, previous, seek(ms).
 * Event channel `rest_ui/media/events`: `{access: Boolean, session: Map?}`.
 */
class MediaBridge(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val methods = MethodChannel(messenger, "rest_ui/media")
    private val events = EventChannel(messenger, "rest_ui/media/events")
    private val manager =
        context.getSystemService(Context.MEDIA_SESSION_SERVICE) as MediaSessionManager
    private val listener = ComponentName(context, MediaListenerService::class.java)
    private val main = Handler(Looper.getMainLooper())

    private var sink: EventChannel.EventSink? = null
    private var controller: MediaController? = null
    private var watchingSessions = false
    private var artKey: String? = null
    private var artBytes: ByteArray? = null

    private val controllerCallback = object : MediaController.Callback() {
        override fun onMetadataChanged(metadata: MediaMetadata?) = emit()
        override fun onPlaybackStateChanged(state: PlaybackState?) {
            // A different session may have become the "playing" one.
            if (state?.state == PlaybackState.STATE_PLAYING) emit() else reselect()
        }
        override fun onSessionDestroyed() = reselect()
    }

    private val sessionsListener =
        MediaSessionManager.OnActiveSessionsChangedListener { select(it.orEmpty()) }

    init {
        methods.setMethodCallHandler(this)
        events.setStreamHandler(this)
    }

    fun dispose() {
        detach()
        methods.setMethodCallHandler(null)
        events.setStreamHandler(null)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val transport = controller?.transportControls
        when (call.method) {
            "hasAccess" -> result.success(hasAccess())
            "openAccessSettings" -> {
                openAccessSettings()
                result.success(null)
            }
            "refresh" -> {
                attach()
                emit()
                result.success(null)
            }
            "toggle" -> {
                if (controller?.playbackState?.state == PlaybackState.STATE_PLAYING) {
                    transport?.pause()
                } else {
                    transport?.play()
                }
                result.success(null)
            }
            "next" -> {
                transport?.skipToNext()
                result.success(null)
            }
            "previous" -> {
                transport?.skipToPrevious()
                result.success(null)
            }
            "seek" -> {
                (call.arguments as? Number)?.let { transport?.seekTo(it.toLong()) }
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
        attach()
        emit()
    }

    override fun onCancel(arguments: Any?) {
        sink = null
        detach()
    }

    private fun hasAccess(): Boolean {
        val enabled = Settings.Secure.getString(
            context.contentResolver, "enabled_notification_listeners"
        ) ?: return false
        return enabled.split(':').any {
            ComponentName.unflattenFromString(it)?.packageName == context.packageName
        }
    }

    private fun openAccessSettings() {
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS).putExtra(
                Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME,
                listener.flattenToString(),
            )
        } else {
            Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
        }
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            context.startActivity(intent)
        } catch (_: Exception) {
            context.startActivity(
                Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            )
        }
    }

    private fun attach() {
        if (watchingSessions || !hasAccess()) return
        try {
            manager.addOnActiveSessionsChangedListener(sessionsListener, listener, main)
            watchingSessions = true
            select(manager.getActiveSessions(listener))
        } catch (_: SecurityException) {
            watchingSessions = false
        }
    }

    private fun detach() {
        if (watchingSessions) {
            try {
                manager.removeOnActiveSessionsChangedListener(sessionsListener)
            } catch (_: Exception) {
            }
            watchingSessions = false
        }
        controller?.unregisterCallback(controllerCallback)
        controller = null
    }

    private fun reselect() {
        if (!watchingSessions) return
        try {
            select(manager.getActiveSessions(listener))
        } catch (_: SecurityException) {
            select(emptyList())
        }
    }

    /** Follow the session that is playing, or else the most recent one. */
    private fun select(sessions: List<MediaController>) {
        val best = sessions.firstOrNull { it.playbackState?.state == PlaybackState.STATE_PLAYING }
            ?: sessions.firstOrNull()
        if (best?.sessionToken != controller?.sessionToken) {
            controller?.unregisterCallback(controllerCallback)
            controller = best
            best?.registerCallback(controllerCallback, main)
        }
        emit()
    }

    private fun emit() {
        val out = sink ?: return
        val access = hasAccess()
        if (!access && watchingSessions) detach()
        out.success(mapOf("access" to access, "session" to describe(controller)))
    }

    private fun describe(c: MediaController?): Map<String, Any?>? {
        val meta = c?.metadata ?: return null
        val title = meta.getString(MediaMetadata.METADATA_KEY_TITLE)
            ?: meta.getString(MediaMetadata.METADATA_KEY_DISPLAY_TITLE)
            ?: return null
        val artist = meta.getString(MediaMetadata.METADATA_KEY_ARTIST)
            ?: meta.getString(MediaMetadata.METADATA_KEY_ALBUM_ARTIST)
            ?: meta.getString(MediaMetadata.METADATA_KEY_DISPLAY_SUBTITLE)
            ?: ""
        val state = c.playbackState
        // Shift the reported position to "now" so Dart can extrapolate from it.
        var position = state?.position ?: 0L
        if (state != null && state.state == PlaybackState.STATE_PLAYING && state.lastPositionUpdateTime > 0) {
            val elapsed = android.os.SystemClock.elapsedRealtime() - state.lastPositionUpdateTime
            position += (elapsed * state.playbackSpeed).toLong()
        }
        return mapOf(
            "title" to title,
            "artist" to artist,
            "appName" to appLabel(c.packageName),
            "playing" to (state?.state == PlaybackState.STATE_PLAYING),
            "position" to position,
            "duration" to meta.getLong(MediaMetadata.METADATA_KEY_DURATION),
            "speed" to (state?.playbackSpeed?.toDouble() ?: 1.0),
            "canSeek" to ((state?.actions ?: 0L) and PlaybackState.ACTION_SEEK_TO != 0L),
            "album" to (meta.getString(MediaMetadata.METADATA_KEY_ALBUM) ?: ""),
            "art" to art(meta, "${c.packageName}|$title|$artist"),
        )
    }

    private fun art(meta: MediaMetadata, key: String): ByteArray? {
        if (key == artKey) return artBytes
        val bitmap = meta.getBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART)
            ?: meta.getBitmap(MediaMetadata.METADATA_KEY_ART)
            ?: meta.getBitmap(MediaMetadata.METADATA_KEY_DISPLAY_ICON)
        artKey = key
        artBytes = bitmap?.let { encode(it) }
        return artBytes
    }

    private fun encode(src: Bitmap): ByteArray? = try {
        val max = 384
        val scale = minOf(1f, max.toFloat() / maxOf(src.width, src.height))
        val bmp = if (scale < 1f) {
            Bitmap.createScaledBitmap(
                src, (src.width * scale).toInt().coerceAtLeast(1),
                (src.height * scale).toInt().coerceAtLeast(1), true,
            )
        } else src
        ByteArrayOutputStream().use { stream ->
            bmp.compress(Bitmap.CompressFormat.JPEG, 88, stream)
            stream.toByteArray()
        }
    } catch (_: Exception) {
        null
    }

    private fun appLabel(pkg: String): String = try {
        val pm = context.packageManager
        pm.getApplicationLabel(pm.getApplicationInfo(pkg, 0)).toString()
    } catch (_: Exception) {
        pkg.substringAfterLast('.').replaceFirstChar { it.uppercase() }
    }
}
