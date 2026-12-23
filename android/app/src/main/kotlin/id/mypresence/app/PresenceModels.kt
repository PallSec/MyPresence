package id.mypresence.app

import org.json.JSONArray
import org.json.JSONObject

/**
 * Model konfigurasi yang ditulis Dart (shared_preferences) lalu dicerminkan
 * ke SharedPreferences native "mypresence_native" oleh MethodChannel
 * system/saveConfig. Foreground service membaca snapshot ini sehingga
 * bekerja tanpa engine Flutter.
 *
 * Format JSON (satu-satunya kontrak Dart <-> native):
 * {
 *   "version": 1,
 *   "global": { "defaultLargeImage": "https://...|asset-key|", "defaultLargeText": "..." },
 *   "apps": [
 *     { "packageName": "com.example", "enabled": true, "mode": "auto|custom",
 *       "activityType": 0, "name": "", "details": "", "state": "",
 *       "largeImage": "", "largeText": "", "smallImage": "", "smallText": "",
 *       "showTimer": true, "buttons": [ {"label": "...", "url": "https://..."} ] }
 *   ]
 * }
 *
 * Default semua aplikasi: enabled=false (tidak pernah aktif sendiri).
 */

data class NativeAppConfig(
    val packageName: String,
    val enabled: Boolean,
    val mode: String,
    val activityType: Int,
    val name: String,
    val details: String,
    val state: String,
    val largeImage: String,
    val largeText: String,
    val smallImage: String,
    val smallText: String,
    val showTimer: Boolean,
    val buttons: List<Pair<String, String>>,
)

data class NativeConfig(
    val defaultLargeImage: String,
    val defaultLargeText: String,
    val apps: List<NativeAppConfig>,
) {
    fun appFor(packageName: String): NativeAppConfig? =
        apps.firstOrNull { it.packageName == packageName }

    companion object {
        val EMPTY = NativeConfig("", "", emptyList())

        fun parse(json: String?): NativeConfig {
            if (json.isNullOrBlank()) return EMPTY
            return runCatching {
                val root = JSONObject(json)
                val global = root.optJSONObject("global") ?: JSONObject()
                val apps = mutableListOf<NativeAppConfig>()
                val arr: JSONArray? = root.optJSONArray("apps")
                if (arr != null) {
                    for (i in 0 until arr.length()) {
                        val o = arr.getJSONObject(i)
                        val buttons = mutableListOf<Pair<String, String>>()
                        val bArr = o.optJSONArray("buttons")
                        if (bArr != null) {
                            for (j in 0 until minOf(bArr.length(), 2)) {
                                val b = bArr.getJSONObject(j)
                                buttons += b.optString("label") to b.optString("url")
                            }
                        }
                        apps += NativeAppConfig(
                            packageName = o.optString("packageName"),
                            enabled = o.optBoolean("enabled", false),
                            mode = o.optString("mode", "auto"),
                            activityType = o.optInt("activityType", 0),
                            name = o.optString("name"),
                            details = o.optString("details"),
                            state = o.optString("state"),
                            largeImage = o.optString("largeImage"),
                            largeText = o.optString("largeText"),
                            smallImage = o.optString("smallImage"),
                            smallText = o.optString("smallText"),
                            showTimer = o.optBoolean("showTimer", true),
                            buttons = buttons,
                        )
                    }
                }
                NativeConfig(
                    defaultLargeImage = global.optString("defaultLargeImage"),
                    defaultLargeText = global.optString("defaultLargeText"),
                    apps = apps,
                )
            }.getOrDefault(EMPTY)
        }
    }
}

/**
 * Ubah konfigurasi aplikasi menjadi payload presence Discord.
 * Aturan yang sama dengan preview di Dart (lihat lib/models/app_config.dart).
 */
fun NativeConfig.resolvePresence(
    app: NativeAppConfig,
    appLabel: String,
    sessionStartMillis: Long,
): DiscordNative.Presence {
    if (app.mode == "custom") {
        return DiscordNative.Presence(
            type = app.activityType,
            name = app.name,
            details = app.details,
            state = app.state,
            largeImage = app.largeImage,
            largeText = app.largeText,
            smallImage = app.smallImage,
            smallText = app.smallText,
            startMillis = if (app.showTimer) sessionStartMillis else 0L,
            buttons = app.buttons,
        )
    }
    // Mode Otomatis: nama asli aplikasi, Playing, timer, gambar default global.
    return DiscordNative.Presence(
        type = 0, // ActivityTypes::Playing
        name = appLabel,
        details = "Membuka $appLabel",
        state = "",
        largeImage = defaultLargeImage,
        largeText = defaultLargeText.ifBlank { appLabel },
        smallImage = "",
        smallText = "",
        startMillis = sessionStartMillis,
        buttons = emptyList(),
    )
}
