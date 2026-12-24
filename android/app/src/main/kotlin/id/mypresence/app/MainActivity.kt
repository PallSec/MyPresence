package id.mypresence.app

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Drawable
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Process
import android.provider.Settings
import android.util.Base64
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.Locale

/**
 * MainActivity + MethodChannel.
 *
 * Channel:
 *  - "id.mypresence.app/discord" : SDK native, service, OAuth PKCE opsional
 *  - "id.mypresence.app/system"  : daftar aplikasi, izin, snapshot config,
 *                                   ekspor/impor JSON (document picker)
 *
 * Tidak ada token Discord yang diminta di mana pun.
 */
class MainActivity : FlutterActivity() {

    // Dibuat di configureFlutterEngine karena MethodChannel kini
    // membutuhkan BinaryMessenger dari FlutterEngine.
    private lateinit var discordChannel: MethodChannel
    private lateinit var systemChannel: MethodChannel

    private val native = DiscordNative()

    // Thread latar untuk panggilan native yang memblokir (native menunggu
    // callback UpdateRichPresence hingga ~3 detik): thread utama Flutter
    // tidak boleh diblokir.
    private val discordIo = java.util.concurrent.Executors.newSingleThreadExecutor()

    private var pendingExportContent: String? = null
    private var lastImportResult: String? = null
    private var lastImportDone = false

    private companion object {
        const val REQ_EXPORT = 4102
        const val REQ_IMPORT = 4103
        const val TAG = "MyPresence/Main"
    }

    // Ekspor/impor memakai startActivityForResult klasik: tidak butuh
    // dependensi activity-ktx (registerForActivityResult) yang tidak
    // ada di classpath build ini.
    @Deprecated("Digunakan untuk picker dokumen ekspor/impor")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        when (requestCode) {
            REQ_EXPORT -> {
                val uri = data?.data
                val content = pendingExportContent
                pendingExportContent = null
                if (resultCode == Activity.RESULT_OK && uri != null && content != null) {
                    runCatching {
                        contentResolver.openOutputStream(uri, "w")
                            ?.use { it.write(content.toByteArray()) }
                    }
                }
                // Fire-and-forget; UI mengonfirmasi lewat dialog.
            }
            REQ_IMPORT -> {
                val uri = data?.data
                lastImportResult = if (resultCode == Activity.RESULT_OK && uri != null) {
                    runCatching {
                        contentResolver.openInputStream(uri)
                            ?.use { it.bufferedReader().readText() }
                    }.getOrNull()
                } else {
                    null
                }
                lastImportDone = true
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Wajib dipanggil sekali per proses sebelum Client dibuat
        // (dokumentasi Android Social SDK). Dipakai reflection agar build
        // preview tanpa AAR tetap bisa dikompilasi.
        initEngineActivityByReflection()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        discordChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "id.mypresence.app/discord",
        )
        systemChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "id.mypresence.app/system",
        )
        discordChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInfo" -> result.success(
                    mapOf(
                        "sdkAvailable" to native.sdkAvailable,
                        "appId" to BuildConfig.DISCORD_APP_ID,
                        "discordInstalled" to DiscordNative.isDiscordInstalled(packageManager),
                        "engineActivitySet" to engineActivitySet,
                        "initialized" to native.isInitialized,
                    )
                )
                "init" -> result.success(native.init(BuildConfig.DISCORD_APP_ID))
                "testPresence" -> {
                    val p = call.arguments as? Map<*, *>
                    if (p == null) {
                        result.error("bad_args", "testPresence butuh map", null)
                    } else {
                        // nativeUpdatePresence memblokir hingga ~3 detik
                        // menunggu callback; jalankan di thread latar.
                        discordIo.execute {
                            try {
                                val ok = native.updatePresence(
                                    DiscordNative.Presence(
                                        type = (p["type"] as? Number)?.toInt() ?: 0,
                                        name = p["name"] as? String ?: "",
                                        details = p["details"] as? String ?: "",
                                        state = p["state"] as? String ?: "",
                                        largeImage = p["largeImage"] as? String ?: "",
                                        largeText = p["largeText"] as? String ?: "",
                                        smallImage = p["smallImage"] as? String ?: "",
                                        smallText = p["smallText"] as? String ?: "",
                                        startMillis = (p["startMillis"] as? Number)?.toLong() ?: 0L,
                                        buttons = buttonsFrom(p["buttons"]),
                                    )
                                )
                                result.success(ok)
                            } catch (e: Exception) {
                                Log.w(TAG, "testPresence gagal: ${e.message}")
                                result.error("native_error", e.message ?: "testPresence gagal", null)
                            }
                        }
                    }
                }
                "clearPresence" -> {
                    native.clearPresence()
                    result.success(true)
                }
                "startService" -> {
                    PresenceService.start(this)
                    result.success(true)
                }
                "stopService" -> {
                    PresenceService.stop(this)
                    result.success(true)
                }
                "isServiceRunning" -> result.success(
                    // Tidak memakai getRunningServices() (disembunyikan
                    // di API 26+); service menulis statusnya sendiri
                    // ke SharedPreferences.
                    getSharedPreferences(PresenceService.PREFS_STATUS, MODE_PRIVATE)
                        .getBoolean("running", false)
                )
                "getServiceStatus" -> {
                    val prefs = getSharedPreferences(PresenceService.PREFS_STATUS, MODE_PRIVATE)
                    result.success(
                        mapOf(
                            "running" to prefs.getBoolean("running", false),
                            "foregroundPackage" to prefs.getString("foregroundPackage", "").orEmpty(),
                            "lastPublishedPackage" to prefs.getString("lastPublishedPackage", "").orEmpty(),
                            "lastError" to prefs.getString("lastError", "").orEmpty(),
                            "updatedAt" to prefs.getLong("updatedAt", 0L),
                            "sdkAvailable" to prefs.getBoolean("sdkAvailable", native.sdkAvailable),
                            "appId" to prefs.getLong("appId", BuildConfig.DISCORD_APP_ID),
                        )
                    )
                }
                // OAuth2 PKCE opsional — hanya bila Public Client diaktifkan.
                "beginAuth" -> result.success(native.beginAuth())
                "authStatus" -> result.success(native.authStatus())
                "exchangeAuth" -> result.success(native.exchangeAuth())
                "takeTokens" -> result.success(native.takeTokens())
                "refreshToken" -> {
                    val token = call.argument<String>("refreshToken") ?: ""
                    result.success(native.refreshToken(token))
                }
                "restoreToken" -> {
                    val token = call.argument<String>("accessToken") ?: ""
                    result.success(native.restoreToken(token))
                }
                "disconnectAuth" -> {
                    native.disconnectAuth()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        systemChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInstalledApps" -> result.success(installedAppsJson())
                "getForegroundApp" -> result.success(foregroundPackageProbe())
                "hasUsageAccess" -> result.success(hasUsageAccess())
                "openUsageAccess" -> {
                    startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS))
                    result.success(true)
                }
                "openBatterySettings" -> {
                    val intent = Intent(
                        Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS,
                    )
                    startActivity(intent)
                    result.success(true)
                }
                "isBatteryIgnored" -> result.success(isBatteryIgnored())
                "requestNotificationPermission" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        requestPermissions(
                            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                            4211,
                        )
                    }
                    result.success(true)
                }
                "openNotificationSettings" -> {
                    val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                        putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                    }
                    startActivity(intent)
                    result.success(true)
                }
                "saveConfig" -> {
                    val json = call.argument<String>("json") ?: ""
                    getSharedPreferences(PresenceService.PREFS_CONFIG, MODE_PRIVATE)
                        .edit().putString(PresenceService.KEY_CONFIG, json).apply()
                    result.success(true)
                }
                "loadConfig" -> {
                    val json = getSharedPreferences(PresenceService.PREFS_CONFIG, MODE_PRIVATE)
                        .getString(PresenceService.KEY_CONFIG, null)
                    result.success(json)
                }
                "exportJson" -> {
                    val content = call.argument<String>("content") ?: ""
                    pendingExportContent = content
                    val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "application/json"
                        putExtra(Intent.EXTRA_TITLE, "mypresence-settings.json")
                    }
                    startActivityForResult(intent, REQ_EXPORT)
                    result.success(true)
                }
                "importJson" -> {
                    lastImportDone = false
                    lastImportResult = null
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "application/json"
                        addFlags(Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
                    }
                    startActivityForResult(intent, REQ_IMPORT)
                    result.success(true)
                }
                "takeImportResult" -> {
                    result.success(
                        mapOf(
                            "done" to lastImportDone,
                            "content" to lastImportResult,
                        )
                    )
                }
                "isOnline" -> result.success(isOnline())
                "getLogs" -> result.success(recentLogs())
                "isDiscordInstalled" -> result.success(DiscordNative.isDiscordInstalled(packageManager))
                "openDiscord" -> {
                    runCatching {
                        startActivity(
                            packageManager.getLaunchIntentForPackage("com.discord") ?: Intent()
                        )
                    }
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private var engineActivitySet = false

    private fun initEngineActivityByReflection() {
        runCatching {
            val cls = Class.forName("com.discord.socialsdk.DiscordSocialSdkInit")
            val method = cls.getMethod("setEngineActivity", Activity::class.java)
            method.invoke(null, this)
            engineActivitySet = true
            Log.i(TAG, "DiscordSocialSdkInit.setEngineActivity dipanggil")
        }.onFailure {
            engineActivitySet = false
            Log.w(TAG, "setEngineActivity GAGAL (SDK tidak ada di build ini?): ${it.message}")
        }
    }

    private fun buttonsFrom(raw: Any?): List<Pair<String, String>> {
        val list = raw as? List<*> ?: return emptyList()
        return list.take(2).mapNotNull { item ->
            val m = item as? Map<*, *> ?: return@mapNotNull null
            val label = m["label"] as? String ?: ""
            val url = m["url"] as? String ?: ""
            if (label.isBlank() || url.isBlank()) null else label to url
        }
    }

    private fun installedAppsJson(): String {
        val apps = mutableListOf<Map<String, Any>>()
        val pm = packageManager
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            PackageManager.MATCH_UNINSTALLED_PACKAGES
        } else {
            @Suppress("DEPRECATION") PackageManager.GET_UNINSTALLED_PACKAGES
        }
        runCatching {
            pm.getInstalledApplications(flags).forEach { info ->
                val label = runCatching { pm.getApplicationLabel(info).toString() }
                    .getOrDefault(info.packageName)
                apps += mapOf(
                    "packageName" to info.packageName,
                    "label" to label,
                    "isSystem" to ((info.flags and android.content.pm.ApplicationInfo.FLAG_SYSTEM) != 0),
                    "iconBase64" to (iconToBase64(info) ?: ""),
                )
            }
        }
        apps.sortBy { (it["label"] as String).lowercase(Locale.ROOT) }
        val arr = org.json.JSONArray()
        for (app in apps) {
            arr.put(
                org.json.JSONObject().apply {
                    put("packageName", app["packageName"] as String)
                    put("label", app["label"] as String)
                    put("isSystem", app["isSystem"] as Boolean)
                    put("iconBase64", app["iconBase64"] as String)
                }
            )
        }
        return arr.toString()
    }

    private fun iconToBase64(info: android.content.pm.ApplicationInfo): String? = runCatching {
        val drawable = info.loadIcon(packageManager)
        val size = 192
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        drawable.setBounds(0, 0, size, size)
        drawable.draw(canvas)
        val out = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
        Base64.encodeToString(out.toByteArray(), Base64.NO_WRAP)
    }.getOrNull()

    private fun foregroundPackageProbe(): String? {
        val usm = getSystemService(Context.USAGE_STATS_SERVICE) as? android.app.usage.UsageStatsManager
            ?: return null
        val end = System.currentTimeMillis()
        return try {
            val events = usm.queryEvents(end - 10_000L, end)
            var last: String? = null
            val e = android.app.usage.UsageEvents.Event()
            while (events.hasNextEvent()) {
                events.getNextEvent(e)
                if (e.eventType == android.app.usage.UsageEvents.Event.ACTIVITY_RESUMED) {
                    last = e.packageName
                }
            }
            last
        } catch (ex: Exception) {
            null
        }
    }

    /**
     * Logcat proses ini saja (maks 300 baris, dipangkas 32 KB) untuk
     * tombol "Salin log" di layar Akun. Tidak pernah berisi token:
     * log native hanya mencatat keberhasilan/gagal operasi.
     */
    private fun recentLogs(): String = try {
        val process = ProcessBuilder(
            "logcat", "-d", "--pid=${Process.myPid()}", "-t", "300",
        ).redirectErrorStream(true).start()
        val text = process.inputStream.bufferedReader().readText()
        process.waitFor(5, java.util.concurrent.TimeUnit.SECONDS)
        if (text.length > 32768) text.takeLast(32768) else text
    } catch (e: Exception) {
        "Gagal membaca logcat: ${e.message}"
    }

    private fun isOnline(): Boolean = runCatching {
        val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as? android.net.ConnectivityManager
            ?: return false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val network = cm.activeNetwork ?: return false
            cm.getNetworkCapabilities(network)?.hasCapability(
                android.net.NetworkCapabilities.NET_CAPABILITY_INTERNET,
            ) == true
        } else {
            @Suppress("DEPRECATION")
            cm.activeNetworkInfo?.isConnected == true
        }
    }.getOrDefault(false)

    private fun hasUsageAccess(): Boolean {
        val appOps = getSystemService(Context.APP_OPS_SERVICE) as? android.app.AppOpsManager
            ?: return false
        val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP_MR1) {
            appOps.checkOpNoThrow(
                android.app.AppOpsManager.OPSTR_GET_USAGE_STATS,
                Process.myUid(),
                packageName,
            )
        } else {
            @Suppress("DEPRECATION")
            appOps.checkOpNoThrow(
                android.app.AppOpsManager.OPSTR_GET_USAGE_STATS,
                Process.myUid(),
                packageName,
            )
        }
        return mode == android.app.AppOpsManager.MODE_ALLOWED
    }

    private fun isBatteryIgnored(): Boolean = runCatching {
        Build.VERSION.SDK_INT < Build.VERSION_CODES.M ||
            powerManager.isIgnoringBatteryOptimizations(packageName)
    }.getOrDefault(false)

    private val powerManager: android.os.PowerManager
        get() = getSystemService(Context.POWER_SERVICE) as android.os.PowerManager
}
