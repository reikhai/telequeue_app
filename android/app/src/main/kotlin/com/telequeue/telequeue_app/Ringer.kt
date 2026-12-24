package com.telequeue.telequeue_app

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.Ringtone
import android.media.RingtoneManager
import android.os.Build
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.provider.Settings

/**
 * Rings for an incoming call with the user's own ringtone, following the
 * phone's silent, vibrate and ringer volume settings.
 */
class Ringer(private val context: Context) {
    private val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager

    @Suppress("DEPRECATION") // its replacement needs Android 12
    private val vibrator = context.getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
    private var ringtone: Ringtone? = null

    fun start() {
        stop()
        val mode = audio.ringerMode
        if (mode == AudioManager.RINGER_MODE_NORMAL) {
            val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
            // Null when the user chose no ringtone.
            ringtone = RingtoneManager.getRingtone(context, uri)?.apply {
                audioAttributes = attributes
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) isLooping = true
                play()
            }
        }
        if (mode != AudioManager.RINGER_MODE_SILENT) vibrate(mode)
    }

    fun stop() {
        ringtone?.stop()
        ringtone = null
        vibrator.cancel()
    }

    private fun vibrate(mode: Int) {
        val pattern = longArrayOf(0, 1000, 1000)
        when {
            // Android itself applies the user's ring vibration setting.
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU -> vibrator.vibrate(
                VibrationEffect.createWaveform(pattern, 0),
                VibrationAttributes.createForUsage(VibrationAttributes.USAGE_RINGTONE),
            )
            mode == AudioManager.RINGER_MODE_NORMAL && !vibratesWhenRinging() -> {}
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.O ->
                @Suppress("DEPRECATION")
                vibrator.vibrate(VibrationEffect.createWaveform(pattern, 0), attributes)
            else ->
                @Suppress("DEPRECATION")
                vibrator.vibrate(pattern, 0, attributes)
        }
    }

    private fun vibratesWhenRinging() =
        Settings.System.getInt(context.contentResolver, "vibrate_when_ringing", 0) == 1

    private companion object {
        val attributes: AudioAttributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
    }
}
