import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

// The upload key lives outside the project. A local key.properties wins if present.
val keystoreProperties = Properties()
val keystorePropertiesFile = listOf(
    rootProject.file("key.properties"),
    File(System.getProperty("user.home"), ".android-keys/tonebench-upload.env"),
).let { files -> files.firstOrNull { it.exists() } ?: files.first() }

// Set when another computer builds the bundle and it is signed here afterwards.
val unsignedBundle = System.getenv("TONEBENCH_UNSIGNED") == "1"

fun signingValue(name: String, envName: String): String? =
    keystoreProperties.getProperty(name) ?: keystoreProperties.getProperty(envName)

if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "com.tonebench.app"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.tonebench.app"
        minSdk = 24
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        multiDexEnabled = true
    }

    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            create("release") {
                keyAlias = signingValue("keyAlias", "KEY_ALIAS")
                keyPassword = signingValue("keyPassword", "KEY_PASSWORD")
                storeFile = signingValue("storeFile", "KEY_PATH")?.let { file(it) }
                storePassword = signingValue("storePassword", "KEY_STORE_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (unsignedBundle) {
                null
            } else if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                // Only for installing a test APK. Bundles for Google Play are blocked below.
                signingConfigs.getByName("debug")
            }
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

// Google Play rejects debug-signed bundles, so stop early with a clear message.
tasks.matching { it.name == "bundleRelease" }.configureEach {
    doFirst {
        if (!keystorePropertiesFile.exists() && !unsignedBundle) {
            throw GradleException(
                "No upload key. Add android/key.properties (see key.properties.example) or ~/.android-keys/tonebench-upload.env before building a bundle for Google Play.",
            )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
