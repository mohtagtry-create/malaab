package com.malaab.lite

import android.app.Activity
import android.widget.LinearLayout
import android.app.AlertDialog
import android.os.Bundle
import android.view.Gravity
import android.view.WindowManager
import android.widget.Button
import android.widget.FrameLayout
import android.widget.Toast
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.ui.PlayerView
import androidx.media3.ui.TrackSelectionDialogBuilder

class PlayerActivity : Activity() {
    private var player: ExoPlayer? = null
    private lateinit var view: PlayerView
    private var tries = 0
    private var stuck = 0
    private var url = ""
    private var name = ""

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON or WindowManager.LayoutParams.FLAG_FULLSCREEN)
        url = intent.getStringExtra("url")!!
        name = intent.getStringExtra("name")!!
        view = PlayerView(this)
        view.setShowSubtitleButton(true)
        val root = FrameLayout(this)
        root.addView(view)
        val bar = LinearLayout(this)
        fun button(label: String, click: () -> Unit) = bar.addView(Button(this).apply { text = label; setOnClickListener { click() } })
        button("الجودة") { qualities() }
        button("الصوت") { tracks("الصوت والتعليق", C.TRACK_TYPE_AUDIO) }
        button("الأبعاد") { view.resizeMode = if (view.resizeMode == 0) 4 else 0 }
        button("مباشر") { reload() }
        view.setControllerVisibilityListener(PlayerView.ControllerVisibilityListener { bar.visibility = it })
        root.addView(bar, FrameLayout.LayoutParams(-2, -2, Gravity.TOP or Gravity.END))
        setContentView(root)
    }

    private fun tracks(title: String, type: Int) {
        player?.let { TrackSelectionDialogBuilder(this, title, it, type).build().show() }
    }

    private fun base(n: String) = n.lowercase()
        .replace(Regex("\\b(4k|uhd|fhd|hd|sd|hevc|h265|low|2160p|1080p|720p|576p|480p|360p)\\b"), "")
        .filter { it.isLetterOrDigit() || it == '+' }

    private fun qualities() {
        val others = known.filter { it.url != url && base(it.name) == base(name) }
        val rows = listOf("جودات هذا الرابط") + others.map { "قناة بديلة: ${it.name}" }
        AlertDialog.Builder(this).setTitle("الجودة").setItems(rows.toTypedArray()) { _, i ->
            if (i == 0) tracks("الجودة", C.TRACK_TYPE_VIDEO)
            else { url = others[i - 1].url; name = others[i - 1].name; reload() }
        }.show()
    }

    private fun reload() {
        tries = 0
        stuck = 0
        open()
    }

    private fun open() {
        player?.run {
            setMediaItem(MediaItem.fromUri(url))
            prepare()
            play()
        }
    }

    // Reconnects a stream that stalled, ended or never started
    private val watchdog = object : Runnable {
        override fun run() {
            val p = player ?: return
            if (p.playbackState == Player.STATE_READY || !p.playWhenReady) { stuck = 0; if (p.isPlaying) tries = 0 }
            else if (++stuck >= 5) {
                stuck = 0
                if (++tries <= 4) open()
                else if (tries == 5) Toast.makeText(this@PlayerActivity, "تعذر التشغيل، اضغط مباشر", Toast.LENGTH_LONG).show()
            }
            view.postDelayed(this, 3000)
        }
    }

    override fun onStart() {
        super.onStart()
        val http = DefaultHttpDataSource.Factory().setAllowCrossProtocolRedirects(true)
        val p = ExoPlayer.Builder(this)
            .setMediaSourceFactory(DefaultMediaSourceFactory(this).setDataSourceFactory(http))
            .build()
        view.player = p
        player = p
        open()
        view.postDelayed(watchdog, 3000)
    }

    override fun onStop() {
        super.onStop()
        view.removeCallbacks(watchdog)
        view.player = null
        player?.release()
        player = null
    }
}
