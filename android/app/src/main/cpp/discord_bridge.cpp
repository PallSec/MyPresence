// MyPresence — JNI bridge ke Discord Social SDK (discordpp).
//
// Sumber kebenaran API (dibaca dari dokumentasi resmi / referensi
// discordpp.h yang terpublikasi, bukan ditebak):
//  - Setting Rich Presence:
//    https://docs.discord.com/developers/discord-social-sdk/development-guides/setting-rich-presence
//      client->SetApplicationId(APPLICATION_ID) lalu
//      client->UpdateRichPresence(activity, callback)
//    Presence dapat diterbitkan tanpa login (RPC), tetapi MyPresence
//    mewajibkan login OAuth2 PKCE terlebih dahulu, lalu tetap memakai
//    SetApplicationId + UpdateRichPresence setelah Connect().
//  - discordpp::Activity / ActivityAssets / ActivityButton /
//    ActivityTimestamps: https://discord.com/developers/docs/social-sdk/
//    (SetType, SetName, SetDetails, SetState, SetAssets, SetTimestamps,
//     AddButton; ActivityTypes::Playing=0, Listening=2, Watching=3,
//     Competing=5).
//  - Account Linking on Mobile:
//    https://docs.discord.com/developers/discord-social-sdk/development-guides/account-linking-on-mobile
//    (Client::CreateAuthorizationCodeVerifier, Client::Authorize,
//     Client::GetToken, Client::UpdateToken, Client::Connect,
//     Client::GetDefaultPresenceScopes, Client::RefreshToken,
//     Client::RevokeToken, Client::Disconnect,
//     Client::SetStatusChangedCallback, Client::SetTokenExpirationCallback).
//    TokenExpirationCallback adalah Function<void()> (tanpa parameter).
//    Refresh tokens berputar: nilai baru harus menggantikan yang lama.
//  - discordpp::RunCallbacks() harus dipanggil berkala; thread pompa
//    di bawah melakukannya setiap 50 ms selama service berjalan.
//
// Timestamps: header resmi menyatakan nilai dalam MILIDETIK sejak epoch
// (SDK mengonversi nilai kecil dari detik, tetapi kami mengirim
// milidetik eksplisit agar tidak ambigu).
//
// Build tanpa SDK: semua fungsi native mengembalikan "tidak tersedia".

#include <jni.h>
#include <android/log.h>

#define MP_LOG_TAG "MyPresence/Discord"
#define MP_LOGI(...) __android_log_print(ANDROID_LOG_INFO, MP_LOG_TAG, __VA_ARGS__)
#define MP_LOGW(...) __android_log_print(ANDROID_LOG_WARN, MP_LOG_TAG, __VA_ARGS__)

#include <atomic>
#include <chrono>
#include <cstdint>
#include <mutex>
#include <string>
#include <thread>

#if MY_PRESENCE_HAS_SDK
// Harus didefinisikan tepat di satu file (dokumentasi C++ Discord).
#define DISCORDPP_IMPLEMENTATION
#include "discordpp.h"
#endif

namespace {

#if MY_PRESENCE_HAS_SDK
std::shared_ptr<discordpp::Client> g_client;
// Client tanpa Connect(): mengirim presence lewat RPC ke aplikasi Discord di HP.
std::shared_ptr<discordpp::Client> g_rpcClient;
std::thread g_pumpThread;
std::atomic<bool> g_pumpRunning{false};
uint64_t g_appId = 0;

// Hasil UpdateRichPresence terakhir: 0=pending, 1=sukses, -1=gagal.
// g_lastPresenceOk/g_lastPresenceAt (epoch ms) untuk kartu Diagnostik.
std::atomic<int> g_updateResult{0};
std::atomic<int> g_lastPresenceOk{-1}; // -1=belum pernah, 1=sukses, 0=gagal
std::atomic<int64_t> g_lastPresenceAt{0};
std::string g_lastError;
// Error koneksi terakhir dari callback status (Error + errorDetail).
std::mutex g_connMutex;
std::string g_lastConnError;

// State OAuth PKCE.
std::mutex g_authMutex;
std::string g_pendingVerifier;
std::string g_pendingCode;
std::string g_pendingRedirectUri;
std::string g_authState = "idle"; // idle|waiting|code_ready|exchanging|linked|error|needs_refresh
std::string g_authError;
std::string g_lastAccessToken;   // diambil sekali oleh Dart via nativeTakeTokens()
std::string g_lastRefreshToken;
int32_t g_lastExpiresIn = 0;      // detik, dari callback TokenExchange

// Status koneksi: nilai Client::Status (0 Disconnected ... 3 Ready ...).
std::atomic<int> g_statusCode{0};
bool g_callbacksRegistered = false;

std::string statusToString(int code) {
    switch (code) {
        case 1: return "Connecting";
        case 2: return "Connected";
        case 3: return "Ready";
        case 4: return "Reconnecting";
        case 5: return "Disconnecting";
        case 6: return "HttpWait";
        default: return "Disconnected";
    }
}

// Pesan error ASLI dari SDK (ClientResult::Error) — ditampilkan apa
// adanya ke UI agar penyebab kegagalan login terlihat, bukan teks
// generik. Token tidak pernah masuk ke sini.
std::string describeError(const char* op, const discordpp::ClientResult& result) {
    std::string detail = result.Error();
    if (!detail.empty()) return std::string(op) + ": " + detail;
    return std::string(op) + " gagal";
}

std::string jsonEscape(const std::string& s) {
    std::string out;
    for (char c : s) {
        switch (c) {
            case '"': out += "\\\""; break;
            case '\\': out += "\\\\"; break;
            case '\n': out += "\\n"; break;
            case '\r': out += "\\r"; break;
            case '\t': out += "\\t"; break;
            default:
                if (static_cast<unsigned char>(c) < 0x20) {
                    char buf[8];
                    std::snprintf(buf, sizeof(buf), "\\u%04x", c);
                    out += buf;
                } else {
                    out += c;
                }
        }
    }
    return out;
}

void startPump() {
    if (g_pumpRunning.exchange(true)) return;
    g_pumpThread = std::thread([] {
        while (g_pumpRunning.load()) {
            discordpp::RunCallbacks();
            std::this_thread::sleep_for(std::chrono::milliseconds(50));
        }
    });
    g_pumpThread.detach();
}

void stopPump() {
    if (!g_pumpRunning.exchange(false)) return;
    // Thread di-detach dan berhenti setelah iterasi berikutnya.
}

std::string jstringToStd(JNIEnv* env, jstring j) {
    if (j == nullptr) return "";
    const jchar* chars = env->GetStringChars(j, nullptr);
    if (chars == nullptr) return "";
    std::u16string utf16(reinterpret_cast<const char16_t*>(chars), env->GetStringLength(j));
    env->ReleaseStringChars(j, chars);
    // JNI jstring adalah UTF-16; ubah ke UTF-8 secara sederhana.
    std::string out;
    for (size_t i = 0; i < utf16.size(); ++i) {
        uint32_t cp = utf16[i];
        if (cp >= 0xD800 && cp <= 0xDBFF && i + 1 < utf16.size() &&
            utf16[i + 1] >= 0xDC00 && utf16[i + 1] <= 0xDFFF) {
            cp = 0x10000 + ((cp - 0xD800) << 10) + (utf16[++i] - 0xDC00);
        }
        if (cp < 0x80) {
            out.push_back(static_cast<char>(cp));
        } else if (cp < 0x800) {
            out.push_back(static_cast<char>(0xC0 | (cp >> 6)));
            out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
        } else if (cp < 0x10000) {
            out.push_back(static_cast<char>(0xE0 | (cp >> 12)));
            out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
            out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
        } else {
            out.push_back(static_cast<char>(0xF0 | (cp >> 18)));
            out.push_back(static_cast<char>(0x80 | ((cp >> 12) & 0x3F)));
            out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
            out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
        }
    }
    return out;
}

jstring stdToJstring(JNIEnv* env, const std::string& s) {
    // Lewat UTF-16 agar emoji aman.
    std::u16string utf16;
    for (size_t i = 0; i < s.size();) {
        uint32_t cp = static_cast<unsigned char>(s[i++]);
        if (cp >= 0xC0 && cp < 0xE0 && i < s.size()) {
            cp = ((cp & 0x1F) << 6) | (static_cast<unsigned char>(s[i++]) & 0x3F);
        } else if (cp >= 0xE0 && cp < 0xF0 && i + 1 < s.size()) {
            cp = ((cp & 0x0F) << 12) |
                 ((static_cast<unsigned char>(s[i++]) & 0x3F) << 6) |
                 (static_cast<unsigned char>(s[i++]) & 0x3F);
        } else if (cp >= 0xF0 && cp < 0xF8 && i + 2 < s.size()) {
            cp = ((cp & 0x07) << 18) |
                 ((static_cast<unsigned char>(s[i++]) & 0x3F) << 12) |
                 ((static_cast<unsigned char>(s[i++]) & 0x3F) << 6) |
                 (static_cast<unsigned char>(s[i++]) & 0x3F);
        }
        if (cp >= 0x10000) {
            cp -= 0x10000;
            utf16.push_back(static_cast<char16_t>(0xD800 + (cp >> 10)));
            utf16.push_back(static_cast<char16_t>(0xDC00 + (cp & 0x3FF)));
        } else {
            utf16.push_back(static_cast<char16_t>(cp));
        }
    }
    return env->NewString(reinterpret_cast<const jchar*>(utf16.data()),
                          static_cast<jsize>(utf16.size()));
}

bool initClient(uint64_t appId) {
    if (appId == 0) return false;
    if (!g_client) {
        g_client = std::make_shared<discordpp::Client>();
        if (!g_callbacksRegistered) {
            g_callbacksRegistered = true;
            // OnStatusChanged(status, error, errorDetail) — lihat
            // discordpp::Client::OnStatusChanged di referensi header.
            g_client->SetStatusChangedCallback(
                [](discordpp::Client::Status status, discordpp::Client::Error error,
                   int32_t errorDetail) {
                    g_statusCode.store(static_cast<int>(status));
                    if (error != discordpp::Client::Error::None) {
                        std::lock_guard<std::mutex> lock(g_connMutex);
                        g_lastConnError =
                            discordpp::Client::ErrorToString(error) + " (" +
                            std::to_string(errorDetail) + ")";
                        MP_LOGW("Status berubah ke %s, error: %s",
                                statusToString(static_cast<int>(status)).c_str(),
                                g_lastConnError.c_str());
                    } else {
                        std::lock_guard<std::mutex> lock(g_connMutex);
                        g_lastConnError.clear();
                        MP_LOGI("Status berubah ke %s",
                                statusToString(static_cast<int>(status)).c_str());
                    }
                });
            // TokenExpirationCallback adalah Function<void()>.
            g_client->SetTokenExpirationCallback([]() {
                std::lock_guard<std::mutex> lock(g_authMutex);
                if (g_authState == "linked") g_authState = "needs_refresh";
            });
        }
    }
    g_appId = appId;
    g_client->SetApplicationId(appId);
    MP_LOGI("initClient: Client dibuat, SetApplicationId(%llu)", static_cast<unsigned long long>(appId));
    startPump();
    return true;
}

// Parsing JSON tombol yang sangat kecil: [{"label":"..","url":".."}, ...]
// Hanya dipakai untuk tombol; nilai tidak mengandung escape kompleks dari UI.
std::string jsonEscapeUnescape(const std::string& in, size_t& pos) {
    // pos menunjuk ke '"' pembuka.
    std::string out;
    if (pos >= in.size() || in[pos] != '"') return out;
    ++pos;
    while (pos < in.size()) {
        char c = in[pos++];
        if (c == '"') break;
        if (c == '\\' && pos < in.size()) {
            char n = in[pos++];
            switch (n) {
                case 'n': out += '\n'; break;
                case 't': out += '\t'; break;
                case 'r': out += '\r'; break;
                default: out += n; break;
            }
        } else {
            out += c;
        }
    }
    return out;
}

void extractField(const std::string& json, const char* key, std::string& out) {
    std::string needle = std::string("\"") + key + "\"";
    size_t pos = json.find(needle);
    if (pos == std::string::npos) return;
    pos = json.find(':', pos + needle.size());
    if (pos == std::string::npos) return;
    ++pos;
    while (pos < json.size() && (json[pos] == ' ' || json[pos] == '\t')) ++pos;
    out = jsonEscapeUnescape(json, pos);
}
#endif // MY_PRESENCE_HAS_SDK

} // namespace

// ---------------------------------------------------------------------------
// JNI: id.mypresence.app.DiscordNative
// ---------------------------------------------------------------------------

extern "C" JNIEXPORT jboolean JNICALL
Java_id_mypresence_app_DiscordNative_nativeSdkAvailable(JNIEnv*, jclass) {
#if MY_PRESENCE_HAS_SDK
    return JNI_TRUE;
#else
    return JNI_FALSE;
#endif
}

extern "C" JNIEXPORT jboolean JNICALL
Java_id_mypresence_app_DiscordNative_nativeInit(JNIEnv*, jclass, jlong appId) {
#if MY_PRESENCE_HAS_SDK
    return initClient(static_cast<uint64_t>(appId)) ? JNI_TRUE : JNI_FALSE;
#else
    (void)appId;
    return JNI_FALSE;
#endif
}

extern "C" JNIEXPORT jboolean JNICALL
Java_id_mypresence_app_DiscordNative_nativeUpdatePresence(
    JNIEnv* env, jclass, jint type, jstring name, jstring details, jstring state,
    jstring largeImage, jstring largeText, jstring smallImage, jstring smallText,
    jlong startMillis, jstring buttonsJson) {
#if MY_PRESENCE_HAS_SDK
    if (!g_client) {
        if (!initClient(g_appId)) return JNI_FALSE;
    }
    discordpp::Activity activity;
    activity.SetType(static_cast<discordpp::ActivityTypes>(type));
    std::string n = jstringToStd(env, name);
    std::string d = jstringToStd(env, details);
    std::string s = jstringToStd(env, state);
    if (!n.empty()) activity.SetName(n);
    if (!d.empty()) activity.SetDetails(d);
    if (!s.empty()) activity.SetState(s);

    std::string li = jstringToStd(env, largeImage);
    std::string lt = jstringToStd(env, largeText);
    std::string si = jstringToStd(env, smallImage);
    std::string st = jstringToStd(env, smallText);
    if (!li.empty() || !si.empty() || !lt.empty() || !st.empty()) {
        discordpp::ActivityAssets assets;
        if (!li.empty()) assets.SetLargeImage(li);
        if (!lt.empty()) assets.SetLargeText(lt);
        if (!si.empty()) assets.SetSmallImage(si);
        if (!st.empty()) assets.SetSmallText(st);
        activity.SetAssets(assets);
    }
    if (startMillis > 0) {
        discordpp::ActivityTimestamps timestamps;
        timestamps.SetStart(static_cast<uint64_t>(startMillis));
        activity.SetTimestamps(timestamps);
    }
    // Maks 2 tombol (spesifikasi Discord & aplikasi).
    std::string bj = jstringToStd(env, buttonsJson);
    size_t cursor = 0;
    for (int i = 0; i < 2; ++i) {
        size_t start = bj.find('{', cursor);
        if (start == std::string::npos) break;
        size_t end = bj.find('}', start);
        if (end == std::string::npos) break;
        std::string obj = bj.substr(start, end - start + 1);
        std::string label, url;
        extractField(obj, "label", label);
        extractField(obj, "url", url);
        if (!label.empty() && url.rfind("http", 0) == 0) {
            discordpp::ActivityButton button;
            button.SetLabel(label);
            button.SetUrl(url);
            activity.AddButton(button);
        }
        cursor = end + 1;
    }

    // Thread pompa bisa berhenti bila service dihentikan (stopPump).
    // Pastikan hidup lagi agar callback di bawah benar-benar diproses.
    startPump();
    MP_LOGI("UpdateRichPresence dikirim (status=%d, type=%d)", g_statusCode.load(), static_cast<int>(type));
    {
        std::lock_guard<std::mutex> lock(g_authMutex);
        g_lastError.clear();
    }
    auto nowMs = std::chrono::duration_cast<std::chrono::milliseconds>(
        std::chrono::system_clock::now().time_since_epoch()).count();

    // Hasil tiap percobaan disimpan terpisah agar callback yang terlambat
    // tidak menimpa hasil percobaan berikutnya.
    auto send = [&activity](const std::shared_ptr<discordpp::Client>& client,
                            std::string& error) -> bool {
        auto state = std::make_shared<std::atomic<int>>(0);
        auto message = std::make_shared<std::string>();
        client->UpdateRichPresence(activity, [state, message](discordpp::ClientResult result) {
            if (result.Successful()) {
                state->store(1);
            } else {
                *message = describeError("UpdateRichPresence", result);
                state->store(-1);
            }
        });
        for (int i = 0; i < 160 && state->load() == 0; ++i) {
            std::this_thread::sleep_for(std::chrono::milliseconds(25));
        }
        int r = state->load();
        if (r == -1) error = *message;
        if (r == 0) error = "tidak ada balasan";
        return r == 1;
    };

    if (!g_rpcClient) {
        g_rpcClient = std::make_shared<discordpp::Client>();
        g_rpcClient->SetApplicationId(g_appId);
    }
    std::string rpcError;
    std::string loginError;
    bool ok = send(g_rpcClient, rpcError);
    std::string note;
    if (ok) {
        note = "terkirim lewat RPC langsung";
    } else {
        ok = send(g_client, loginError);
        note = "RPC gagal (" + rpcError + "); koneksi login " +
               (ok ? "berhasil" : "gagal (" + loginError + ")");
    }
    MP_LOGI("UpdateRichPresence: %s", note.c_str());
    g_lastPresenceOk.store(ok ? 1 : 0);
    g_lastPresenceAt.store(nowMs);
    {
        std::lock_guard<std::mutex> lock(g_authMutex);
        g_lastError = note;
    }
    return ok ? JNI_TRUE : JNI_FALSE;
#else
    (void)env; (void)type; (void)name; (void)details; (void)state;
    (void)largeImage; (void)largeText; (void)smallImage; (void)smallText;
    (void)startMillis; (void)buttonsJson;
    return JNI_FALSE;
#endif
}

extern "C" JNIEXPORT void JNICALL
Java_id_mypresence_app_DiscordNative_nativeClearPresence(JNIEnv*, jclass) {
#if MY_PRESENCE_HAS_SDK
    if (g_rpcClient) g_rpcClient->ClearRichPresence();
    if (g_client) g_client->ClearRichPresence();
#endif
}

extern "C" JNIEXPORT void JNICALL
Java_id_mypresence_app_DiscordNative_nativeShutdown(JNIEnv*, jclass) {
#if MY_PRESENCE_HAS_SDK
    if (g_rpcClient) g_rpcClient->ClearRichPresence();
    if (g_client) g_client->ClearRichPresence();
    stopPump();
#endif
}

#if MY_PRESENCE_HAS_SDK
// --- OAuth2 PKCE opsional -----------------------------------------------

extern "C" JNIEXPORT jboolean JNICALL
Java_id_mypresence_app_DiscordNative_nativeBeginAuth(JNIEnv*, jclass) {
    if (!g_client) {
        if (!initClient(g_appId)) return JNI_FALSE;
    }
    {
        std::lock_guard<std::mutex> lock(g_authMutex);
        g_authState = "waiting";
        g_authError.clear();
        g_pendingCode.clear();
        g_pendingRedirectUri.clear();
        g_pendingVerifier.clear();
    }
    auto verifier = g_client->CreateAuthorizationCodeVerifier();
    {
        std::lock_guard<std::mutex> lock(g_authMutex);
        g_pendingVerifier = verifier.Verifier();
    }
    discordpp::AuthorizationArgs args{};
    args.SetClientId(g_appId);
    args.SetScopes(discordpp::Client::GetDefaultPresenceScopes());
    args.SetCodeChallenge(verifier.Challenge());
    MP_LOGI("Authorize dipanggil (appId=%llu)", static_cast<unsigned long long>(g_appId));
    g_client->Authorize(args, [](discordpp::ClientResult result, std::string code,
                                 std::string redirectUri) {
        std::lock_guard<std::mutex> lock(g_authMutex);
        if (result.Successful()) {
            g_pendingCode = code;
            g_pendingRedirectUri = redirectUri;
            g_authState = "code_ready";
            MP_LOGI("Authorize sukses, code diterima (redirectUri=%s)", redirectUri.c_str());
        } else {
            g_authState = "error";
            g_authError = describeError("Authorize", result);
            MP_LOGW("Authorize gagal: %s", g_authError.c_str());
        }
    });
    return JNI_TRUE;
}

extern "C" JNIEXPORT jstring JNICALL
Java_id_mypresence_app_DiscordNative_nativeAuthStatus(JNIEnv* env, jclass) {
    std::string state;
    std::string error;
    std::string presenceError;
    {
        std::lock_guard<std::mutex> lock(g_authMutex);
        presenceError = g_lastError;
        state = g_authState;
        error = g_authError;
    }
    std::string connError;
    {
        std::lock_guard<std::mutex> lock(g_connMutex);
        connError = g_lastConnError;
    }
    std::string json = "{\"state\":\"" + jsonEscape(state) +
                       "\",\"error\":\"" + jsonEscape(error) +
                       "\",\"presenceError\":\"" + jsonEscape(presenceError) +
                       "\",\"status\":\"" + statusToString(g_statusCode.load()) +
                       "\",\"connError\":\"" + jsonEscape(connError) +
                       "\",\"presenceOk\":" + std::to_string(g_lastPresenceOk.load()) +
                       ",\"presenceAt\":" + std::to_string(g_lastPresenceAt.load()) + "}";
    return stdToJstring(env, json);
}

extern "C" JNIEXPORT jboolean JNICALL
Java_id_mypresence_app_DiscordNative_nativeExchangeAuth(JNIEnv*, jclass) {
    if (!g_client) return JNI_FALSE;
    std::string code, redirectUri, verifier;
    {
        std::lock_guard<std::mutex> lock(g_authMutex);
        if (g_authState != "code_ready") return JNI_FALSE;
        code = g_pendingCode;
        redirectUri = g_pendingRedirectUri;
        verifier = g_pendingVerifier;
        g_authState = "exchanging";
    }
    g_client->GetToken(g_appId, code, verifier, redirectUri,
        [](discordpp::ClientResult result, std::string accessToken,
           std::string refreshToken, discordpp::AuthorizationTokenType tokenType,
           int32_t expiresIn, std::string /*scope*/) {
            std::lock_guard<std::mutex> lock(g_authMutex);
            if (!result.Successful()) {
                g_authState = "error";
                g_authError = describeError("GetToken", result);
                MP_LOGW("GetToken gagal: %s", g_authError.c_str());
                return;
            }
            MP_LOGI("GetToken sukses (expiresIn=%d)", expiresIn);
            // Token disimpan sementara di sini dan diambil SEKALI oleh
            // Dart lewat nativeTakeTokens(), lalu Dart menyimpannya
            // dengan flutter_secure_storage (Keystore). Tidak dicetak/log.
            g_lastAccessToken = accessToken;
            g_lastRefreshToken = refreshToken;
            g_lastExpiresIn = expiresIn;
            g_authState = "linked";
            (void)tokenType;
        });
    return JNI_TRUE;
}

extern "C" JNIEXPORT jstring JNICALL
Java_id_mypresence_app_DiscordNative_nativeTakeTokens(JNIEnv* env, jclass) {
    std::string access, refresh;
    int32_t expiresIn = 0;
    {
        std::lock_guard<std::mutex> lock(g_authMutex);
        access = g_lastAccessToken;
        refresh = g_lastRefreshToken;
        expiresIn = g_lastExpiresIn;
        g_lastAccessToken.clear();
        g_lastRefreshToken.clear();
        g_lastExpiresIn = 0;
    }
    std::string json = "{\"accessToken\":\"" + access + "\",\"refreshToken\":\"" + refresh +
                      "\",\"expiresIn\":" + std::to_string(expiresIn) + "}";
    return stdToJstring(env, json);
}

// Memperbarui access token dari refresh token tersimpan.
// Client::RefreshToken(applicationId, refreshToken, TokenExchangeCallback).
// Refresh token Discord berputar: Dart wajib menimpa nilai lama.
extern "C" JNIEXPORT jboolean JNICALL
Java_id_mypresence_app_DiscordNative_nativeRefreshToken(JNIEnv* env, jclass, jstring refreshToken) {
    if (!g_client) return JNI_FALSE;
    std::string token = jstringToStd(env, refreshToken);
    if (token.empty()) return JNI_FALSE;
    g_client->RefreshToken(g_appId, token,
        [](discordpp::ClientResult result, std::string accessToken,
           std::string refreshToken, discordpp::AuthorizationTokenType tokenType,
           int32_t expiresIn, std::string /*scope*/) {
            std::lock_guard<std::mutex> lock(g_authMutex);
            if (!result.Successful()) {
                g_authState = "error";
                g_authError = describeError("RefreshToken", result);
                MP_LOGW("RefreshToken gagal: %s", g_authError.c_str());
                return;
            }
            MP_LOGI("RefreshToken sukses (expiresIn=%d)", expiresIn);
            g_lastAccessToken = accessToken;
            g_lastRefreshToken = refreshToken;
            g_lastExpiresIn = expiresIn;
            g_authState = "linked";
            (void)tokenType;
        });
    return JNI_TRUE;
}

extern "C" JNIEXPORT jboolean JNICALL
Java_id_mypresence_app_DiscordNative_nativeRestoreToken(JNIEnv* env, jclass, jstring accessToken) {
    std::string token = jstringToStd(env, accessToken);
    if (!g_client || token.empty()) return JNI_FALSE;
    // UpdateToken lalu Connect() hanya bila UpdateToken sukses
    // (pola resmi di dokumentasi Account Linking).
    g_client->UpdateToken(discordpp::AuthorizationTokenType::Bearer, token,
        [](discordpp::ClientResult result) {
            if (result.Successful()) {
                {
                    std::lock_guard<std::mutex> lock(g_authMutex);
                    g_authState = "linked";
                }
                MP_LOGI("UpdateToken sukses, Connect dipanggil");
                g_client->Connect();
            } else {
                std::lock_guard<std::mutex> lock(g_authMutex);
                g_authState = "error";
                g_authError = describeError("UpdateToken", result);
                MP_LOGW("UpdateToken gagal: %s", g_authError.c_str());
            }
        });
    return JNI_TRUE;
}

extern "C" JNIEXPORT void JNICALL
Java_id_mypresence_app_DiscordNative_nativeDisconnectAuth(JNIEnv*, jclass) {
    if (g_client) g_client->Disconnect();
    std::lock_guard<std::mutex> lock(g_authMutex);
    g_authState = "idle";
    g_authError.clear();
    g_pendingCode.clear();
    g_pendingVerifier.clear();
    g_lastAccessToken.clear();
    g_lastRefreshToken.clear();
    g_lastExpiresIn = 0;
}
#endif // MY_PRESENCE_HAS_SDK

#if !MY_PRESENCE_HAS_SDK
// Stub OAuth untuk build preview.
extern "C" JNIEXPORT jboolean JNICALL
Java_id_mypresence_app_DiscordNative_nativeBeginAuth(JNIEnv*, jclass) { return JNI_FALSE; }

extern "C" JNIEXPORT jstring JNICALL
Java_id_mypresence_app_DiscordNative_nativeAuthStatus(JNIEnv* env, jclass) {
    return env->NewStringUTF("{\"state\":\"idle\",\"status\":\"Disconnected\"}");
}

extern "C" JNIEXPORT jboolean JNICALL
Java_id_mypresence_app_DiscordNative_nativeExchangeAuth(JNIEnv*, jclass) { return JNI_FALSE; }

extern "C" JNIEXPORT jstring JNICALL
Java_id_mypresence_app_DiscordNative_nativeTakeTokens(JNIEnv* env, jclass) {
    return env->NewStringUTF("{\"accessToken\":\"\",\"refreshToken\":\"\",\"expiresIn\":0}");
}

extern "C" JNIEXPORT jboolean JNICALL
Java_id_mypresence_app_DiscordNative_nativeRefreshToken(JNIEnv*, jclass, jstring) { return JNI_FALSE; }

extern "C" JNIEXPORT jboolean JNICALL
Java_id_mypresence_app_DiscordNative_nativeRestoreToken(JNIEnv*, jclass, jstring) { return JNI_FALSE; }

extern "C" JNIEXPORT void JNICALL
Java_id_mypresence_app_DiscordNative_nativeDisconnectAuth(JNIEnv*, jclass) {}
#endif
