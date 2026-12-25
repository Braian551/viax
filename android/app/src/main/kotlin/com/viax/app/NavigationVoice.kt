package com.viax.app

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import java.util.Locale

/** Voz local de navegación con atención al foco de audio del sistema. */
class NavigationVoice(context: Context) {
    private val main = Handler(Looper.getMainLooper())
    private val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val attributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ASSISTANCE_NAVIGATION_GUIDANCE)
        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build()
    private var focusRequest: AudioFocusRequest? = null
    private var hasFocus = false
    private var ready = false
    private var closed = false
    private var sequence = 0
    private var current: String? = null
    private var pending: String? = null
    private var engine: TextToSpeech? = null
    private val focusListener = AudioManager.OnAudioFocusChangeListener { change ->
        if (change < 0) stop()
    }

    init {
        engine = TextToSpeech(context.applicationContext) { status ->
            main.post {
                if (!closed && status == TextToSpeech.SUCCESS) {
                    val tts = engine ?: return@post
                    tts.setAudioAttributes(attributes)
                    var language = tts.setLanguage(Locale("es", "CO"))
                    if (language < TextToSpeech.LANG_AVAILABLE) {
                        language = tts.setLanguage(Locale("es", "ES"))
                    }
                    val localVoice = tts.voices?.firstOrNull {
                        it.locale.language == "es" && !it.isNetworkConnectionRequired &&
                            !it.features.orEmpty().contains(TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED)
                    }
                    ready = language >= TextToSpeech.LANG_AVAILABLE &&
                        localVoice != null && tts.setVoice(localVoice) == TextToSpeech.SUCCESS
                    pending?.let { if (ready) speak(it) }
                    pending = null
                }
            }
        }
    }

    fun speak(text: String) {
        if (closed || text.isBlank()) return
        if (!ready) {
            pending = text
            return
        }
        val tts = engine ?: return
        if (!hasFocus) {
            val granted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
                    .setAudioAttributes(attributes).setOnAudioFocusChangeListener(focusListener).build()
                focusRequest = request
                audio.requestAudioFocus(request)
            } else {
                @Suppress("DEPRECATION")
                audio.requestAudioFocus(focusListener, AudioManager.STREAM_MUSIC,
                    AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
            }
            hasFocus = granted == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
            if (!hasFocus) return
        }
        val id = (++sequence).toString()
        current = id
        tts.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(utteranceId: String?) {}
            override fun onDone(utteranceId: String?) { finish(utteranceId) }
            @Deprecated("Compatibilidad con versiones anteriores")
            override fun onError(utteranceId: String?) { finish(utteranceId) }
        })
        if (tts.speak(text, TextToSpeech.QUEUE_FLUSH, null, id) == TextToSpeech.ERROR) stop()
    }

    private fun finish(id: String?) {
        main.post {
            if (current == id) {
                current = null
                releaseFocus()
            }
        }
    }

    private fun releaseFocus() {
        if (!hasFocus) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            focusRequest?.let { audio.abandonAudioFocusRequest(it) }
            focusRequest = null
        } else {
            @Suppress("DEPRECATION")
            audio.abandonAudioFocus(focusListener)
        }
        hasFocus = false
    }

    fun stop() {
        pending = null
        current = null
        engine?.stop()
        releaseFocus()
    }

    fun close() {
        closed = true
        stop()
        engine?.shutdown()
        engine = null
    }
}
