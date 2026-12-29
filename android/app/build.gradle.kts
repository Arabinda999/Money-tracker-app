plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing is mandatory for distribution. Keep the values at script
// scope so the fail-closed task guard after `android {}` can see them.
import java.io.FileInputStream
import java.util.Properties

val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

val releaseStoreFile = keystoreProperties.getProperty("storeFile") ?: System.getenv("RELEASE_STORE_FILE") ?: System.getProperty("RELEASE_STORE_FILE")
val releaseStorePassword = keystoreProperties.getProperty("storePassword") ?: System.getenv("RELEASE_STORE_PASSWORD") ?: System.getProperty("RELEASE_STORE_PASSWORD")
val releaseKeyAlias = keystoreProperties.getProperty("keyAlias") ?: System.getenv("RELEASE_KEY_ALIAS") ?: System.getProperty("RELEASE_KEY_ALIAS")
val releaseKeyPassword = keystoreProperties.getProperty("keyPassword") ?: System.getenv("RELEASE_KEY_PASSWORD") ?: System.getProperty("RELEASE_KEY_PASSWORD")
val hasReleaseSigning = listOf(
    releaseStoreFile,
    releaseStorePassword,
    releaseKeyAlias,
    releaseKeyPassword,
).all { !it.isNullOrBlank() }

android {
    namespace = "com.dhandiary.app"
    // Google Play requires API 36+ for new apps and updates (Dec 2026).
    // Pinned explicitly so a Flutter SDK bump can never silently lower it.
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // flutter_local_notifications needs java.time APIs on older Android.
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // Unique Application ID for Play Store / distribution
        applicationId = "com.dhandiary.app"
        minSdk = 24
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Two distribution channels share one codebase:
    //  - play     : Play Store build. No SMS permissions at all (paste/share only).
    //  - sideload : GitHub / direct APK build. Keeps opt-in SMS inbox capture.
    //  - qa       : Quality-assurance build for automated testing, side-by-side with the real app.
    flavorDimensions += "distribution"
    productFlavors {
        create("play") {
            dimension = "distribution"
            applicationId = "com.dhandiary.app"
            resValue("string", "app_name", "Dhan Diary")
            manifestPlaceholders["appLabel"] = "Dhan Diary"
        }
        create("sideload") {
            dimension = "distribution"
            applicationId = "com.dhandiary.app.sideload"
            resValue("string", "app_name", "Dhan Diary Sideload")
            manifestPlaceholders["appLabel"] = "Dhan Diary Sideload"
        }
        create("qa") {
            dimension = "distribution"
            applicationId = "com.dhandiary.app.qa"
            resValue("string", "app_name", "Dhan Diary QA")
            manifestPlaceholders["appLabel"] = "Dhan Diary QA"
        }
    }

    buildFeatures {
        // Per-flavor app label (Dhan Diary vs Dhan Diary Sideload).
        resValues = true
    }

    signingConfigs {
        create("release") {
            // APK Signature Scheme v2 + v3 (v3 also enables key rotation).
            // minSdk is 24, so the legacy v1/JAR scheme is not needed.
            enableV1Signing = false
            enableV2Signing = true
            enableV3Signing = true
            if (hasReleaseSigning) {
                storeFile = file(releaseStoreFile!!)
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            } else {
                // Keep a valid config so IDE sync and debug builds do not crash.
                // The task guard below refuses every release artifact in this state.
                println(
                    "WARNING: Release signing config not found — using debug keys for " +
                        "non-release tasks. Release builds will FAIL until RELEASE_* is set."
                )
                storeFile = signingConfigs.getByName("debug").storeFile
                storePassword = "android"
                keyAlias = "androiddebugkey"
                keyPassword = "android"
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
            // R8 + resource shrinking cut the release dex and drop unused
            // resources. Keep rules live in proguard-rules.pro; every release
            // build must pass the install/launch smoke test after changes.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }

    packaging {
        resources {
            // BouncyCastle's PQC lookup tables and X.509 reviewer messages are
            // not used by the app at runtime (~4 MB uncompressed in the APK).
            excludes += listOf(
                "org/bouncycastle/pqc/**",
                "org/bouncycastle/x509/CertPathReviewerMessages*.properties",
            )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

// Fail closed: never produce a release artifact signed with the public debug
// key. This runs before any task executes, so CI fails fast instead of shipping.
gradle.taskGraph.whenReady {
    val releaseTask = allTasks.firstOrNull {
        it.name == "assembleRelease" ||
            it.name == "bundleRelease" ||
            it.name == "packageRelease" ||
            it.name == "packageReleaseBundle"
    }
    if (releaseTask != null && !hasReleaseSigning) {
        throw GradleException(
            "Release signing is not configured. Refusing to run ${releaseTask.name} " +
                "with debug keys. Set RELEASE_STORE_FILE, RELEASE_STORE_PASSWORD, " +
                "RELEASE_KEY_ALIAS and RELEASE_KEY_PASSWORD."
        )
    }
}

// flutter_pdf_text pulls the old JitPack JP2ForAndroid 1.0.4, whose
// libopenjpeg.so is only 4 KB aligned. Google Play requires 16 KB native
// alignment for apps targeting Android 15+. Replace it with the maintained
// Maven Central build, which is aligned to 16 KB and exposes the same
// com.gemalto.jp2 classes that PdfBox uses at runtime.
configurations.configureEach {
    exclude(group = "com.github.Tgo1014", module = "JP2ForAndroid")

    // ML Kit OCR: the Flutter plugin pulls the *bundled* text-recognition
    // artifact, which ships libmlkit_google_ocr_pipeline.so (~10.8 MB) plus
    // ~1.5 MB of .tflite models inside every APK — pushing arm64 past the
    // 40 MB target. Swap it for the *unbundled* Play-services artifact
    // (78 KB in the APK): Google Play services downloads the Latin model on
    // first use. OCR is optional (GST scanner, receipt/PDF scan); everything
    // else stays fully offline. Devices without Play services get a normal
    // OCR error instead of a crash.
    exclude(group = "com.google.mlkit", module = "text-recognition")
    exclude(group = "com.google.mlkit", module = "text-recognition-bundled-common")
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    implementation("io.github.michaldvorak-gemalto:jp2-android:1.0.5")
    implementation("com.google.android.gms:play-services-mlkit-text-recognition:19.0.1")
}

flutter {
    source = "../.."
}
