plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val androidSigningVariables = listOf(
    "BLOODONOR_ANDROID_KEYSTORE",
    "BLOODONOR_ANDROID_KEYSTORE_PASSWORD",
    "BLOODONOR_ANDROID_KEY_ALIAS",
    "BLOODONOR_ANDROID_KEY_PASSWORD",
)
val androidSigning = androidSigningVariables.associateWith {
    providers.environmentVariable(it).orNull
}
val missingAndroidSigning = androidSigningVariables.filter {
    androidSigning[it].isNullOrBlank()
}
val releaseKeystore = androidSigning["BLOODONOR_ANDROID_KEYSTORE"]
    ?.takeIf { it.isNotBlank() }
    ?.let { rootProject.file(it) }

android {
    namespace = "com.bloodonor.bloodonor"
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
        applicationId = "com.bloodonor.bloodonor"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (missingAndroidSigning.isEmpty()) {
            create("release") {
                storeFile = releaseKeystore
                storePassword = androidSigning["BLOODONOR_ANDROID_KEYSTORE_PASSWORD"]
                keyAlias = androidSigning["BLOODONOR_ANDROID_KEY_ALIAS"]
                keyPassword = androidSigning["BLOODONOR_ANDROID_KEY_PASSWORD"]
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release")
        }
    }
}

// Keep debug and IDE sync available without a release key. Release builds
// require a configured keystore and never fall back to debug signing.
val requireAndroidReleaseSigning by tasks.registering {
    doLast {
        if (missingAndroidSigning.isNotEmpty()) {
            throw GradleException(
                "Configure Android release signing: ${missingAndroidSigning.joinToString(", ")}",
            )
        }
        if (releaseKeystore?.isFile != true) {
            throw GradleException("The configured Android release keystore is unavailable.")
        }
    }
}
tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    dependsOn(requireAndroidReleaseSigning)
}

flutter {
    source = "../.."
}

// Apply Google Services only once google-services.json is present, so the
// project still builds (without push) before Firebase is configured.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}
