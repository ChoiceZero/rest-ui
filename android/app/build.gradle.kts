import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing: android/key.properties (git-ignored; CI writes it from
// secrets). Without it, release builds fall back to the debug key.
val keystoreProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}
val hasReleaseKey = keystoreProperties.getProperty("storeFile") != null

// Now playing needs a notification listener to read other apps' media
// sessions, but Play Protect blocks sideloaded apps that declare one ("App
// blocked to protect your device"). Only builds made with
// --dart-define=MEDIA_ACCESS=true get it; the rest send media keys instead.
// lib/services/media.dart reads the same flag. The Flutter tool passes
// dart-defines base64-encoded.
val mediaAccess = (findProperty("dart-defines") as String?).orEmpty()
    .split(',')
    .filter { it.isNotEmpty() }
    .map { String(Base64.getDecoder().decode(it)) }
    .contains("MEDIA_ACCESS=true")

android {
    namespace = "com.choicezero.rest_ui"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.choicezero.rest_ui"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (hasReleaseKey) "release" else "debug")
        }
    }
}

androidComponents {
    onVariants { variant ->
        if (mediaAccess) variant.sources.manifests.addStaticManifestFile("src/mediaAccess/AndroidManifest.xml")
    }
}

flutter {
    source = "../.."
}
