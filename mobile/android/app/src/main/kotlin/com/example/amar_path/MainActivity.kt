package com.example.amar_path

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.example.amar_path/alert"
    private val NOTIFICATION_PERMISSION_REQUEST_CODE = 9001
    private var pendingPermissionResult: MethodChannel.Result? = null
    private val alertExecutor = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "checkNotificationPermission" -> {
                    result.success(isNotificationPermissionGranted())
                }
                "requestNotificationPermission" -> {
                    if (isNotificationPermissionGranted()) {
                        result.success(true)
                    } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        if (pendingPermissionResult != null) {
                            result.error(
                                "PERMISSION_IN_PROGRESS",
                                "Notification permission request already active",
                                null
                            )
                            return@setMethodCallHandler
                        }
                        pendingPermissionResult = result
                        try {
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                NOTIFICATION_PERMISSION_REQUEST_CODE
                            )
                        } catch (e: Exception) {
                            pendingPermissionResult = null
                            result.success(false)
                        }
                    } else {
                        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                        result.success(manager?.areNotificationsEnabled() ?: true)
                    }
                }
                "playAlert" -> {
                    val title = call.argument<String>("title") ?: "⚠️ Road Hazard Alert"
                    val message = call.argument<String>("message") ?: "Approaching road damage in your area."
                    val hazardId = call.argument<String>("hazardId")
                    val showNotification = call.argument<Boolean>("notification") ?: true
                    val sound = call.argument<Boolean>("sound") ?: true
                    val vibrate = call.argument<Boolean>("vibrate") ?: true
                    val hasPermission = isNotificationPermissionGranted()
                    val appCtx = applicationContext

                    // Acknowledge immediately so the Android main thread never waits on
                    // audio/vibrator/notification Binder IPC during driving alerts.
                    result.success(true)

                    if (!alertExecutor.isShutdown) {
                        alertExecutor.execute {
                            if (vibrate) {
                                triggerHapticVibration(appCtx)
                            }
                            if (sound && (!showNotification || !hasPermission)) {
                                playAlertTone(appCtx)
                            }
                            if (showNotification && hasPermission) {
                                showSystemNotification(appCtx, title, message, hazardId, sound)
                            }
                        }
                    }
                }
                else -> {
                    result.notImplemented()
                }
            }
        }
    }

    private fun isNotificationPermissionGranted(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS
            ) == PackageManager.PERMISSION_GRANTED
        } else {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            manager?.areNotificationsEnabled() ?: true
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == NOTIFICATION_PERMISSION_REQUEST_CODE) {
            val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            try {
                pendingPermissionResult?.success(granted)
            } catch (_: Exception) {}
            pendingPermissionResult = null
        }
    }

    override fun onDestroy() {
        try {
            pendingPermissionResult?.success(false)
        } catch (_: Exception) {}
        pendingPermissionResult = null
        alertExecutor.shutdown()
        super.onDestroy()
    }

    private fun triggerHapticVibration(context: Context) {
        try {
            val pattern = longArrayOf(0, 350, 150, 450)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val vibratorManager = context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
                vibratorManager?.defaultVibrator?.vibrate(
                    VibrationEffect.createWaveform(pattern, -1)
                )
            } else {
                @Suppress("DEPRECATION")
                val vibrator = context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    vibrator?.vibrate(VibrationEffect.createWaveform(pattern, -1))
                } else {
                    @Suppress("DEPRECATION")
                    vibrator?.vibrate(pattern, -1)
                }
            }
        } catch (_: Exception) {}
    }

    private fun playAlertTone(context: Context) {
        try {
            val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
            RingtoneManager.getRingtone(context, uri)?.play()
        } catch (_: Exception) {}
    }

    private fun showSystemNotification(
        context: Context,
        title: String,
        message: String,
        hazardId: String? = null,
        playSound: Boolean = true
    ) {
        try {
            val channelId = if (playSound) "road_hazard_alerts_v2_sound" else "road_hazard_alerts_v2_silent"
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val channel = NotificationChannel(
                    channelId,
                    if (playSound) "Road Hazard Alerts" else "Road Hazard Silent Alerts",
                    NotificationManager.IMPORTANCE_HIGH
                ).apply {
                    description = "High-priority warning notifications for road potholes and damage"
                    // Vibration is triggered explicitly once via triggerHapticVibration()
                    // so toggles take effect immediately and never double-vibrate.
                    enableVibration(false)
                    if (playSound) {
                        val soundUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                        val audioAttributes = AudioAttributes.Builder()
                            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                            .setUsage(AudioAttributes.USAGE_NOTIFICATION_EVENT)
                            .build()
                        setSound(soundUri, audioAttributes)
                    } else {
                        setSound(null, null)
                    }
                }
                manager.createNotificationChannel(channel)
            }

            val notificationId = if (!hazardId.isNullOrEmpty()) {
                (hazardId.hashCode() and 0x7FFFFFFF)
            } else {
                (System.currentTimeMillis() % 100000).toInt()
            }

            val launchIntent = (context.packageManager.getLaunchIntentForPackage(context.packageName)
                ?: Intent(context, MainActivity::class.java)).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val contentIntent = PendingIntent.getActivity(
                context,
                notificationId,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )

            val builder = NotificationCompat.Builder(context, channelId)
                .setSmallIcon(android.R.drawable.stat_notify_error)
                .setContentTitle(title)
                .setContentText(message)
                .setStyle(NotificationCompat.BigTextStyle().bigText(message))
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setContentIntent(contentIntent)
                .setVibrate(longArrayOf(0L))
                .setAutoCancel(true)

            if (playSound) {
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                    builder.setSound(RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION))
                }
            } else {
                builder.setSilent(true)
                builder.setSound(null)
            }

            manager.notify(notificationId, builder.build())
        } catch (_: Exception) {}
    }
}
