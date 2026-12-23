// MyPresence — konfigurasi app.
// Discord Social SDK bersifat opsional saat build:
//  - Jika android/app/libs/discord_partner_sdk.aar ada, build FULL (presence
//    benar-benar terkirim ke aplikasi Discord). AAR ini BUKAN milik repo:
//    unduh dari Discord Developer Portal dan letakkan di folder ini (lihat
//    android/app/libs/README.md). Jangan pernah commit AAR-nya.
//  - Jika AAR tidak ada, build PREVIEW tetap berhasil: daftar aplikasi,
//    deteksi foreground, dan UI tetap jalan, tetapi native bridge melaporkan
//    sdkAvailable=false dan tidak ada yang dikirim ke Discord.
// Application ID dibaca dari (berurutan): -PdiscordAppId=..., env DISCORD_APP_ID.
// CI mengisi env DISCORD_APP_ID dari GitHub Secret. Nilai 0 = belum diisi.

import java.util.Properties

val discordSdkAar = file("libs/discord_partner_sdk.aar")
val hasDiscordSdk = discordSdkAar.exists()

val discordAppId: String =
    (project.findProperty("discordAppId") as String?)
        ?: System.getenv("DISCORD_APP_ID")?.takeIf { it.isNotBlank() }
        ?: "0"

plugins {
    id("com.android.application")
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

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
            isMinifyEnabled = false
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
