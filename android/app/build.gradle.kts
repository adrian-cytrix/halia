plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.zerosum"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Its own ID: phones that had the old zerosum app remember
        // com.example.zerosum with another key, and refuse Halia as an update
        // to it. Never change it again, or updates install as a second app.
        applicationId = "io.github.adrian_cytrix.halia"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 31 // Android 12
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // Plugins bring libraries for every ABI; keep only those Flutter
        // is building for.
        val abis = mapOf(
            "android-arm" to "armeabi-v7a",
            "android-arm64" to "arm64-v8a",
            "android-x64" to "x86_64",
        )
        (project.findProperty("target-platform") as String?)?.let { platforms ->
            ndk {
                abiFilters.clear()
                abiFilters.addAll(platforms.split(",").mapNotNull { abis[it] })
            }
        }
    }

    // Compressed libraries: the APK is downloaded as it is, not from a store.
    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }

    // Releases are signed with the owner's key, which the release workflow
    // passes in the environment. An update installs over the old version only
    // when both carry the same key.
    val releaseKeystore = System.getenv("HALIA_KEYSTORE")
    signingConfigs {
        if (releaseKeystore != null) {
            create("release") {
                storeFile = file(releaseKeystore)
                storeType = "PKCS12"
                storePassword = System.getenv("HALIA_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("HALIA_KEY_ALIAS")
                keyPassword = System.getenv("HALIA_KEYSTORE_PASSWORD")
                // Some phone makers' installers call an APK without the old
                // v1 signature invalid, though Android 12 doesn't need it.
                enableV1Signing = true
                enableV2Signing = true
                enableV3Signing = true
            }
        }
    }

    buildTypes {
        release {
            // Local builds without that key use the debug one, so
            // `flutter run --release` works.
            signingConfig =
                signingConfigs.getByName(if (releaseKeystore != null) "release" else "debug")
            // R8 strips constructors that ML Kit calls by reflection, which
            // leaves receipt reading out of the app without an error.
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

flutter {
    source = "../.."
}
