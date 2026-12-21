import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// android/key.properties is git-ignored; key.properties.example is the committed template.
// When it is absent, release builds are refused (see the guard below) unless
// you pass -PallowDebugSigning=true for a local, never-published build.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

android {
    namespace = "com.example.mpesa_planner"
    // Plugins (flutter_local_notifications, androidx.core 1.19) require API 37.
    // compileSdk only unlocks newer APIs; targetSdk and minSdk are unchanged.
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // Required by flutter_local_notifications (java.time on older Android).
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // Play Store rejects the reserved "com.example" prefix. This is the
        // published identity, so change it BEFORE the first release only:
        // a different ID installs as a separate app with its own data.
        // The source `namespace` above is independent and stays unchanged.
        applicationId = "com.pesaplanner.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            if (keystorePropertiesFile.exists()) {
                val storeFilePath = keystoreProperties.getProperty("storeFile")
                    ?: throw GradleException("key.properties is missing 'storeFile'")
                val storePasswordValue = keystoreProperties.getProperty("storePassword")
                    ?: throw GradleException("key.properties is missing 'storePassword'")
                val keyAliasValue = keystoreProperties.getProperty("keyAlias")
                    ?: throw GradleException("key.properties is missing 'keyAlias'")
                val keyPasswordValue = keystoreProperties.getProperty("keyPassword")
                    ?: throw GradleException("key.properties is missing 'keyPassword'")

                storeFile = rootProject.file(storeFilePath)
                storePassword = storePasswordValue
                keyAlias = keyAliasValue
                keyPassword = keyPasswordValue
            }
        }
    }

    buildTypes {
        release {
            // Release keystore when key.properties exists. The debug fallback is
            // only reachable with -PallowDebugSigning=true; never publish that.
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }
}

// Refuse to produce a debug-signed release artifact by accident.
gradle.taskGraph.whenReady {
    val buildingRelease = allTasks.any {
        it.name.matches(Regex("(assemble|bundle|package)(.*)Release"))
    }
    val allowDebug = project.hasProperty("allowDebugSigning")
    if (buildingRelease && !keystorePropertiesFile.exists() && !allowDebug) {
        throw GradleException(
            "Release build requires android/key.properties (see key.properties.example). " +
                "For a local-only build, add -PallowDebugSigning=true."
        )
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}

flutter {
    source = "../.."
}
