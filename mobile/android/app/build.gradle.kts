plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val hostedPilot = System.getenv("GAON_SIGN_PILOT") == "1"

android {
    // Compress native libraries while retaining all supported CPU architectures.
    packaging { jniLibs { useLegacyPackaging = true } }

    namespace = "in.aapnogaon.mobile"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = if (hostedPilot) "in.aapnogaon.preview" else "in.aapnogaon.mobile"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 28
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    if (hostedPilot) {
        signingConfigs.create("pilot") {
            storeFile = file(requireNotNull(System.getenv("GAON_KEYSTORE")))
            storePassword = requireNotNull(System.getenv("GAON_STORE_PASSWORD"))
            keyAlias = requireNotNull(System.getenv("GAON_KEY_ALIAS"))
            keyPassword = requireNotNull(System.getenv("GAON_KEY_PASSWORD"))
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (hostedPilot) "pilot" else "debug")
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
    implementation("com.google.firebase:firebase-messaging:24.1.2")
}
