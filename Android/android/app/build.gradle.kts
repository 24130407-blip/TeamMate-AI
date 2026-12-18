plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val demoKey = System.getenv("TEAMMATE_DEMO_SIGN_STORE")
val demoPassword = System.getenv("TEAMMATE_DEMO_SIGN_PASSWORD")
android {
    namespace = "vn.teammate.teammate_ai"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "vn.teammate.teammate_ai"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (demoKey != null && demoPassword != null) {
            create("presentation") {
                storeFile = file(demoKey)
                storePassword = demoPassword
                keyAlias = "teammatePresentation"
                keyPassword = demoPassword
            }
        }
    }

    buildTypes {
        release {
            // This optional presentation build installs alongside the debug app.
            if (demoKey != null && demoPassword != null) {
                applicationIdSuffix = ".presentation"
                signingConfig = signingConfigs.getByName("presentation")
            }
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
