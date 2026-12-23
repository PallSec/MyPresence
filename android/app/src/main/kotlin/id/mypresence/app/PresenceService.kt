package id.mypresence.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat

/**
 * Foreground service native — jantung MyPresence.
 *
 * Berjalan tanpa engine Flutter sehingga status tetap muncul saat
 * aplikasi diminimize, dan berganti mengikuti aplikasi yang dibuka.
 * Deteksi foreground memakai UsageStatsManager (izin "Akses penggunaan"),
 * bukan aksesibilitas dan bukan screenshot.
 *
 * Aturan:
 *  - Aplikasi sendiri di depan  -> jangan ubah presence (jaga session).
 *  - Layar utama / tidak ada aplikasi -> hapus presence.
 *  - Aplikasi aktif + enabled=true -> terbitkan (timer mulai saat aplikasi
 *    itu pertama kali terdeteksi; tidak di-reset setiap polling).
 *  - Aplikasi aktif + enabled=false / belum dikonfigurasi -> hapus presence.
 *
 * Status terakhir disimpan ke SharedPreferences "mypresence_service_status"
 * agar UI Dart bisa menampilkannya dengan polling MethodChannel.
 */
class PresenceService : Service() {

    private val native = DiscordNative()
    private lateinit var handlerThread: HandlerThread
    private lateinit var handler: Handler
    private val pollMs = 1500L

    private var lastPackage: String? = null
    private var sessionStartMillis = 0L
    private var lastConfigHash: Int = 0
    private var lastPublishedPackage: String? = null
    private var lastError: String = ""
    private var started = false

    override fun onCreate() {
        super.onCreate()
        handlerThread = HandlerThread("mypresence-poll")
        handlerThread.start()
        handler = Handler(handlerThread.looper)
        native.init(BuildConfig.DISCORD_APP_ID)
        started = true
        handler.post(pollRunnable)
        Log.i(TAG, "PresenceService dibuat, sdk=${native.sdkAvailable}, appId=${BuildConfig.DISCORD_APP_ID}")
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startForeground()
        return START_STICKY
    }

    override fun onDestroy() {
        started = false
        handler.removeCallbacks(pollRunnable)
        handlerThread.quitSafely()
        native.clearPresence()
        native.shutdown()
        writeStatus(running = false)
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private val pollRunnable = object : Runnable {
        override fun run() {
            if (!started) return
            try {
                tick()
            } catch (e: Exception) {
                Log.w(TAG, "tick gagal: ${e.message}")
                lastError = e.message ?: "tick gagal"
            }
            handler.postDelayed(this, pollMs)
        }
    }

    private fun tick() {
        val config = loadConfig()
        val configHash = config.apps.hashCode() xor config.defaultLargeImage.hashCode()
        val foreground = foregroundPackage()

        when {
            foreground == null -> {
                // Tidak ada data usage -> biarkan apa adanya, tunggu izin.
                writeStatus()
            }
            foreground == packageName -> {
                // UI MyPresence sendiri di depan: jangan ganggu presence.
                writeStatus()
            }
            isHomePackage(foreground) -> {
                clearIfNeeded()
                lastPackage = null
                sessionStartMillis = 0L
                writeStatus()
            }
            else -> {
                val app = config.appFor(foreground)
                if (app == null || !app.enabled) {
                    clearIfNeeded()
                    lastPackage = foreground
                    sessionStartMillis = 0L
                    writeStatus()
                } else {
                    if (foreground != lastPackage || sessionStartMillis == 0L) {
                        sessionStartMillis = System.currentTimeMillis()
                    }
                    val label = appLabel(foreground) ?: foreground
                    val payload = config.resolvePresence(app, label, sessionStartMillis)
                    val needPublish = foreground != lastPublishedPackage ||
                        configHash != lastConfigHash ||
                        lastError.isNotEmpty()
                    if (needPublish) {
                        val ok = native.updatePresence(payload)
                        if (ok) {
                            lastPublishedPackage = foreground
                            lastConfigHash = configHash
                            lastError = ""
                        } else {
                            lastError = if (!native.sdkAvailable) {
                                "SDK Discord tidak ada di build ini (preview)"
                            } else if (BuildConfig.DISCORD_APP_ID <= 0L) {
                                "Application ID belum diisi"
                            } else {
                                "Gagal mengirim ke Discord — pastikan aplikasi Discord terpasang & masuk"
                            }
                            Log.w(TAG, "Publikasi gagal: $lastError")
                        }
                    }
                    lastPackage = foreground
                    writeStatus()
                }
            }
        }
    }

    private fun clearIfNeeded() {
        if (lastPublishedPackage != null) {
            native.clearPresence()
            lastPublishedPackage = null
            lastConfigHash = 0
            lastError = ""
        }
    }

    private fun loadConfig(): NativeConfig {
        val prefs = getSharedPreferences(PREFS_CONFIG, Context.MODE_PRIVATE)
        return NativeConfig.parse(prefs.getString(KEY_CONFIG, null))
    }

    private fun foregroundPackage(): String? {
        val usm = getSystemService(Context.USAGE_STATS_SERVICE) as? UsageStatsManager ?: return null
        val end = System.currentTimeMillis()
        val start = end - 10_000L
        // 1) Event ACTIVITY_RESUMED terakhir = foreground paling akurat.
        try {
            val events = usm.queryEvents(start, end)
            var lastResumed: String? = null
            var lastAny: String? = null
            while (events.hasNextEvent()) {
                val e = UsageEvents.Event()
                events.getNextEvent(e)
                if (e.packageName.isNotBlank()) {
                    lastAny = e.packageName
                    if (e.type == UsageEvents.Event.TYPE_ACTIVITY_RESUMED) {
                        lastResumed = e.packageName
                    }
                }
            }
            if (lastResumed != null) return lastResumed
            if (lastAny != null) return lastAny
        } catch (e: Exception) {
            Log.w(TAG, "queryEvents gagal: ${e.message}")
        }
        // 2) Fallback: interval usage terakhir.
        return try {
            usm.queryUsageStats(UsageStatsManager.INTERVAL_BEST, start, end)
                ?.filter { it.lastTimeUsed > 0 }
                ?.maxByOrNull { it.lastTimeUsed }
                ?.packageName
        } catch (e: Exception) {
            null
        }
    }

    private fun isHomePackage(pkg: String): Boolean {
        return try {
            val home = Intent(Intent.ACTION_MAIN).apply {
                addCategory(Intent.CATEGORY_HOME)
            }
            val resolve = packageManager.resolveActivity(home, PackageManager.MATCH_DEFAULT_ONLY)
            resolve?.activityInfo?.packageName == pkg
        } catch (e: Exception) {
            false
        }
    }

    private fun appLabel(pkg: String): String? = runCatching {
        packageManager.getApplicationInfo(pkg, 0).let {
            packageManager.getApplicationLabel(it).toString()
        }
    }.getOrNull()

    private fun writeStatus() {
        getSharedPreferences(PREFS_STATUS, Context.MODE_PRIVATE).edit()
            .putBoolean("running", started)
            .putString("foregroundPackage", lastPackage ?: "")
            .putString("lastPublishedPackage", lastPublishedPackage ?: "")
            .putString("lastError", lastError)
            .putLong("updatedAt", System.currentTimeMillis())
            .putBoolean("sdkAvailable", native.sdkAvailable)
            .putLong("appId", BuildConfig.DISCORD_APP_ID)
            .apply()
    }

    private fun startForeground() {
        val channelId = "mypresence_status"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                channelId,
                "MyPresence — status Discord",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "Menunjukkan deteksi aplikasi berjalan di latar belakang"
                setShowBadge(false)
            }
            getSystemService(NotificationManager::class.java)?.createNotificationChannel(channel)
        }
        val openApp = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val notif: Notification = NotificationCompat.Builder(this, channelId)
            .setContentTitle("MyPresence aktif")
            .setContentText("Men-detect aplikasi yang dibuka di latar belakang")
            .setSmallIcon(android.R.drawable.ic_menu_info_details)
            .setContentIntent(openApp)
            .setOngoing(true)
            .build()
        // Tipe dataSync dideklarasikan di manifest; runtime API < 34
        // tidak mengenal enum ini, jadi startForeground() biasa cukup.
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(
                NOTIF_ID,
                notif,
                android.content.pm.ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC,
            )
        } else {
            startForeground(NOTIF_ID, notif)
        }
    }

    companion object {
        private const val TAG = "MyPresence/Service"
        private const val NOTIF_ID = 4101
        const val PREFS_CONFIG = "mypresence_native"
        const val KEY_CONFIG = "config_json"
        const val PREFS_STATUS = "mypresence_service_status"

        fun start(context: Context) {
            ContextCompat.startForegroundService(
                context,
                Intent(context, PresenceService::class.java),
            )
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, PresenceService::class.java))
        }
    }
}
