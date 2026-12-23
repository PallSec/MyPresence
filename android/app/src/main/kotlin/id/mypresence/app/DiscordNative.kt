package id.mypresence.app

import android.content.pm.PackageManager
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject

/**
 * Jembatan Kotlin -> JNI -> Discord Social SDK (discordpp).
 *
 * Semua pemanggilan SDK dilakukan di thread native (lihat
 * android/app/src/main/cpp/discord_bridge.cpp). Kotlin hanya meneruskan
 * data dan menerjemahkan hasilnya.
 *
 * Jika AAR tidak ikut build, .so stub yang sama tetap dibuat (lihat
 * CMakeLists.txt) sehingga class ini selalu bisa dipakai; [sdkAvailable]
 * akan bernilai false dan semua pemanggilan publikasi menjadi no-op yang
 * jujur — tidak pernah berpura-pura berhasil.
 *
 * Tidak ada token akun Discord yang diminta atau dipakai di jalur ini.
 * Presence tanpa login memakai Client::SetApplicationId +
 * Client::UpdateRichPresence (RPC ke aplikasi Discord yang terpasang,
 * didukung sejak Social SDK 1.10 untuk Android).
 */
class DiscordNative {

    /** Payload presence yang siap diteruskan ke native. */
    data class Presence(
        val type: Int, // 0 Playing, 2 Listening, 3 Watching, 5 Competing
        val name: String,
        val details: String,
        val state: String,
        val largeImage: String,
        val largeText: String,
        val smallImage: String,
        val smallText: String,
        val startMillis: Long, // 0 = tanpa timer
        val buttons: List<Pair<String, String>>, // maks 2: label ke URL
    )

    private var libraryLoaded = false
    private var initialized = false

    /** True bila nativeInit sudah berhasil dipanggil sekali. */
    val isInitialized: Boolean get() = initialized

    val sdkAvailable: Boolean
        get() = libraryLoaded && runCatching { nativeSdkAvailable() }.getOrDefault(false)

    init {
        libraryLoaded = runCatching {
            System.loadLibrary("mypresence_discord")
            true
        }.getOrElse { e ->
            Log.w(TAG, "Native library tidak dimuat (build preview?): ${e.message}")
            false
        }
    }

    fun init(appId: Long): Boolean {
        if (!libraryLoaded || appId <= 0L) {
            Log.w(TAG, "init dibatalkan: libraryLoaded=$libraryLoaded appId=$appId")
            return false
        }
        val ok = runCatching { nativeInit(appId) }.getOrElse { e ->
            Log.w(TAG, "nativeInit gagal: ${e.message}")
            false
        }
        if (ok) initialized = true
        return ok
    }

    /** Pastikan nativeInit sudah berjalan sebelum memanggil fungsi auth. */
    private fun ensureInitialized(): Boolean {
        if (initialized) return true
        return init(BuildConfig.DISCORD_APP_ID)
    }

    /**
     * Menerbitkan presence. Mengembalikan true hanya jika callback SDK
     * melaporkan sukses (native menunggu sampai ~3 detik).
     */
    fun updatePresence(presence: Presence): Boolean {
        if (!libraryLoaded) return false
        val buttonsJson = JSONArray().apply {
            presence.buttons.take(2).forEach { (label, url) ->
                if (label.isNotBlank() && url.isNotBlank()) {
                    put(JSONObject().put("label", label).put("url", url))
                }
            }
        }.toString()
        return runCatching {
            nativeUpdatePresence(
                presence.type,
                presence.name,
                presence.details,
                presence.state,
                presence.largeImage,
                presence.largeText,
                presence.smallImage,
                presence.smallText,
                presence.startMillis,
                buttonsJson,
            )
        }.getOrElse { e ->
            Log.w(TAG, "updatePresence gagal: ${e.message}")
            false
        }
    }

    fun clearPresence() {
        if (!libraryLoaded) return
        runCatching { nativeClearPresence() }
    }

    fun shutdown() {
        if (!libraryLoaded) return
        runCatching { nativeShutdown() }
    }

    // --- OAuth2 PKCE wajib (scope GetDefaultPresenceScopes di native) ---

    fun beginAuth(): Boolean {
        // Tanpa nativeInit dulu, g_appId native masih 0 dan
        // Authorize tidak pernah dipanggil (Discord tidak terbuka).
        if (!ensureInitialized()) {
            Log.w(TAG, "beginAuth dibatalkan: nativeInit belum berhasil")
            return false
        }
        return runCatching { nativeBeginAuth() }.getOrElse { e ->
            Log.w(TAG, "nativeBeginAuth gagal: ${e.message}")
            false
        }
    }

    /** JSON: {"state":"idle|waiting|code_ready|exchanging|linked|error|needs_refresh","error":..,"status":..} */
    fun authStatus(): String =
        if (libraryLoaded) runCatching { nativeAuthStatus() }.getOrDefault("""{"state":"idle","status":"Disconnected"}""")
        else """{"state":"idle","status":"Disconnected"}"""

    fun exchangeAuth(): Boolean =
        if (ensureInitialized()) runCatching { nativeExchangeAuth() }.getOrDefault(false) else false

    /** JSON {"accessToken":..,"refreshToken":..,"expiresIn":..}; token diambil sekali lalu dibersihkan native. */
    fun takeTokens(): String =
        if (libraryLoaded) runCatching { nativeTakeTokens() }.getOrDefault(
            """{"accessToken":"","refreshToken":"","expiresIn":0}"""
        ) else """{"accessToken":"","refreshToken":"","expiresIn":0}"""

    /** Client::RefreshToken — hasil baru diambil lewat takeTokens(). */
    fun refreshToken(refreshToken: String): Boolean =
        if (ensureInitialized()) runCatching { nativeRefreshToken(refreshToken) }.getOrDefault(false)
        else false

    /** Mengembalikan token tersimpan ke SDK + Connect(). Token tidak pernah dicetak/log. */
    fun restoreToken(accessToken: String): Boolean =
        if (ensureInitialized()) runCatching { nativeRestoreToken(accessToken) }.getOrDefault(false)
        else false

    fun disconnectAuth() {
        if (!libraryLoaded) return
        runCatching { nativeDisconnectAuth() }
    }

    companion object {
        private const val TAG = "MyPresence/Discord"

        /** True jika aplikasi Discord (com.discord) terpasang di perangkat. */
        fun isDiscordInstalled(pm: PackageManager): Boolean = runCatching {
            if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.N) {
                pm.getApplicationInfo("com.discord", 0)
            } else {
                @Suppress("DEPRECATION")
                pm.getPackageInfo("com.discord", 0)
            }
            true
        }.getOrDefault(false)
    }

    // Native declarations — implementasi di discord_bridge.cpp (JNI).
    private external fun nativeSdkAvailable(): Boolean
    private external fun nativeInit(appId: Long): Boolean
    private external fun nativeUpdatePresence(
        type: Int,
        name: String,
        details: String,
        state: String,
        largeImage: String,
        largeText: String,
        smallImage: String,
        smallText: String,
        startMillis: Long,
        buttonsJson: String,
    ): Boolean
    private external fun nativeClearPresence()
    private external fun nativeShutdown()
    private external fun nativeBeginAuth(): Boolean
    private external fun nativeAuthStatus(): String
    private external fun nativeExchangeAuth(): Boolean
    private external fun nativeTakeTokens(): String
    private external fun nativeRefreshToken(refreshToken: String): Boolean
    private external fun nativeRestoreToken(accessToken: String): Boolean
    private external fun nativeDisconnectAuth()
}
