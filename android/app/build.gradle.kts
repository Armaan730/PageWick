import java.util.Properties

// Release signing (PLAN.md Phase 7). The keystore and its passwords live
// outside git: android/key.properties points at the keystore and is
// git-ignored. Without it (a fresh clone, CI), release builds fall back to
// the debug key, which is fine for trying a build but never for publishing.
val keyProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.armaan730.pagewick"
    // 37, not Flutter's default 36: permission_handler_android 14.1 requires it.
    // Only the compile SDK changes; targetSdk (runtime behaviour) stays default.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    // Compress native libraries inside the APK: about half the download
    // size of one universal APK for GitHub Releases. Android unpacks them on
    // install.
    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Permanent: a new ID is a different app (docs/decisions.md).
        applicationId = "com.armaan730.pagewick"
        manifestPlaceholders["appLabel"] = "PageWick"
        minSdk = 30 // Android 11: All files access (see PLAN.md)
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (keyProperties.isNotEmpty()) {
            create("release") {
                storeFile = file(keyProperties.getProperty("storeFile"))
                storePassword = keyProperties.getProperty("storePassword")
                keyAlias = keyProperties.getProperty("keyAlias")
                keyPassword = keyProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        debug {
            // Installs beside the release build (PLAN.md rule 8).
            applicationIdSuffix = ".debug"
            manifestPlaceholders["appLabel"] = "PageWick debug"
        }
        // Flutter copies `debug` into `profile` before this block runs, so
        // the profile build (performance checks) needs the same settings.
        getByName("profile") {
            applicationIdSuffix = ".debug"
            manifestPlaceholders["appLabel"] = "PageWick debug"
        }
        release {
            signingConfig = signingConfigs.findByName("release")
                ?: signingConfigs.getByName("debug").also {
                    logger.warn("android/key.properties not found: signing the release build with the debug key.")
                }
        }
    }
}

// Release APKs are 64-bit ARM only (docs/decisions.md): x86_64 (Intel/AMD)
// and 32-bit ARM would add 27 MB that most phones never use. Flutter resets
// `ndk.abiFilters` itself, so the libraries are left out at packaging instead.
// To try a release build on the x86_64 emulator, build with the environment
// variable PAGEWICK_X86=1.
androidComponents {
    onVariants(selector().withBuildType("release")) { variant ->
        variant.packaging.jniLibs.excludes.add("lib/armeabi-v7a/**")
        if (System.getenv("PAGEWICK_X86") == null) {
            variant.packaging.jniLibs.excludes.add("lib/x86_64/**")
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

dependencies {
    // The camera scanner (DocumentScanner.kt): Google's ML Kit Document
    // Scanner, through Google Play services. Its usage logging is taken out
    // in AndroidManifest.xml (docs/decisions.md, 2026-12-07).
    implementation("com.google.android.gms:play-services-mlkit-document-scanner:16.0.0")
    // Text recognition (OcrEngine.kt, PLAN.md Phase 12): ML Kit's Latin
    // model, bundled in the APK so it works offline and without Google Play
    // services. Closed source, like the scanner, so it stays behind
    // OcrService (PLAN.md, rule 10).
    implementation("com.google.mlkit:text-recognition:16.0.1")
}
