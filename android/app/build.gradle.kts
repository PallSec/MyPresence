// MyPresence — konfigurasi app.
// Discord Social SDK bersifat opsional saat build:
//  - Jika android/app/libs/discord_partner_sdk.aar ada, build FULL. AAR
//    BUKAN milik repo: CI mengunduh DiscordSocialSdk-*.zip dari GitHub
//    Release tag "sdk" dan mengekstrak AAR Android-nya ke folder ini.
//    Jangan pernah commit AAR-nya (sudah di-gitignore).
//  - Jika AAR tidak ada, build PREVIEW tetap berhasil, tetapi native
//    bridge melaporkan sdkAvailable=false dan tidak ada yang dikirim.
// Application ID dibaca dari (berurutan): -PdiscordAppId=..., env DISCORD_APP_ID.
// CI mengisi env DISCORD_APP_ID dari GitHub Secret. Nilai 0 = belum diisi.

// Signing: bila android/key.properties ada (dibuat CI dari GitHub
// Secrets, atau lokal dari Termux — lihat README Bagian Signing),
// build release memakai keystore tetap sehingga APK baru bisa
// meng-upgrade instalasi lama tanpa uninstall. Tanpa file itu,
// release memakai debug signing (hanya untuk pengujian).
import java.util.Properties

val keystorePropertiesFile = file("../key.properties")
val keystoreProperties = Properties()
var hasReleaseKeystore = false
if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
    hasReleaseKeystore = keystoreProperties.getProperty("storeFile") != null &&
        keystoreProperties.getProperty("storePassword") != null &&
        keystoreProperties.getProperty("keyAlias") != null &&
        keystoreProperties.getProperty("keyPassword") != null
}

val discordSdkAar = file("libs/discord_partner_sdk.aar")
val hasDiscordSdk = discordSdkAar.exists()

val discordAppId: String =
    (project.findProperty("discordAppId") as String?)
        ?: System.getenv("DISCORD_APP_ID")?.takeIf { it.isNotBlank() }
        ?: "0"

plugins {
    id("com.android.application")
    // Dideklarasikan eksplisit agar blok kotlin {} di bawah selalu
    // ter-resolve, tanpa bergantung pada urutan penerapan plugin.
    id("org.jetbrains.kotlin.android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "id.mypresence.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    // AGP 9 menonaktifkan BuildConfig secara default; diperlukan
    // untuk BuildConfig.DISCORD_APP_ID.
    buildFeatures {
        buildConfig = true
        // Wajib: tanpa ini CMake tidak menemukan SDK dan APK jadi PREVIEW.
        prefab = true
    }

    defaultConfig {
        applicationId = "id.mypresence.app"
        minSdk = flutter.minSdkVersion // 24 = Android 7.0
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // Manifest placeholder untuk intent-filter AuthenticationActivity:
        // scheme = "discord-<APPLICATION_ID>" (wajib sama dengan redirect
        // URI yang didaftarkan di Developer Portal).
        manifestPlaceholders["discordAppId"] = discordAppId
        buildConfigField("long", "DISCORD_APP_ID", discordAppId)

        externalNativeBuild {
            cmake {
                arguments += "-DANDROID_STL=c++_shared"
            }
        }

        ndk {
            // arm64 + armeabi-v7a untuk HP Android pada umumnya, x86_64 untuk
            // emulator 64-bit. AAR SDK menyediakan keempat ABI; x86 (32-bit)
            // sengaja tidak dipakai untuk menghemat ukuran APK.
            abiFilters += listOf("arm64-v8a", "armeabi-v7a", "x86_64")
        }
    }

    externalNativeBuild {
        cmake {
            path = file("src/main/cpp/CMakeLists.txt")
            version = "3.22.1"
        }
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        debug {
            isMinifyEnabled = false
            isShrinkResources = false
        }
        release {
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    // Wajib untuk flow OAuth2 mobile SDK (AuthenticationActivity / Custom Tab).
    // Versi yang dipakai dokumentasi resmi Discord Social SDK.
    implementation("androidx.browser:browser:1.8.0")
    if (hasDiscordSdk) {
        implementation(files(discordSdkAar))
    }
}

flutter {
    source = "../.."
}
