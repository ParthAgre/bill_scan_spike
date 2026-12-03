plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// OCR model delivery. Default: bundled in the APK (com.google.mlkit:text-recognition,
// the plugin's default). With BILL_SCAN_OCR=unbundled the model comes through
// Google Play services instead (play-services-mlkit-text-recognition).
val unbundledOcr = System.getenv("BILL_SCAN_OCR") == "unbundled"

android {
    namespace = "com.fyntrest.bill_scan_spike"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    buildFeatures {
        resValues = true // app_name differs for the unbundled build
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // An unbundled build gets its own app id, so both can be installed.
        applicationId =
            if (unbundledOcr) "com.fyntrest.bill_scan_spike.unbundled" else "com.fyntrest.bill_scan_spike"
        // Same SDK levels as coined.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // Asks Play services to fetch the OCR module at install time (unbundled only).
        manifestPlaceholders["mlkitDependencies"] = if (unbundledOcr) "ocr" else ""
        resValue("string", "app_name", if (unbundledOcr) "Bill scan (unbundled)" else "Bill scan spike")
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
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

if (unbundledOcr) {
    configurations.all {
        exclude(group = "com.google.mlkit", module = "text-recognition")
    }
    dependencies {
        implementation("com.google.android.gms:play-services-mlkit-text-recognition:19.0.1")
    }
}
