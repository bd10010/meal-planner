import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The signing key lives outside the repo (B:/Personal/MealPlanner_Keys); see docs/DECISIONS.md D-003.
// Its key.properties (the passwords) is read from that folder, so every worktree builds without a
// copy; android/key.properties is the fallback (D-131). No key at all stops the build: one signed
// with another key can't go over the phone's app, and uninstalling it would wipe the owner's data.
val keystorePropertiesFile =
    listOf(
        file("B:/Personal/MealPlanner_Keys/key.properties"),
        rootProject.file("key.properties"),
    ).firstOrNull { it.exists() }
        ?: throw GradleException(
            "No signing key: neither B:/Personal/MealPlanner_Keys/key.properties nor " +
                "android/key.properties exists. Never build with another key (D-003, D-131).",
        )
val keystoreProperties = Properties()
keystoreProperties.load(FileInputStream(keystorePropertiesFile))
logger.lifecycle("Meal Planner signing: ${keystorePropertiesFile.path}")

android {
    namespace = "com.personal.meal_planner"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // flutter_local_notifications (timers) needs Java's newer date classes.
        isCoreLibraryDesugaringEnabled = true
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    signingConfigs {
        create("personal") {
            keyAlias = keystoreProperties["keyAlias"] as String?
            keyPassword = keystoreProperties["keyPassword"] as String?
            storeFile = (keystoreProperties["storeFile"] as String?)?.let { file(it) }
            storePassword = keystoreProperties["storePassword"] as String?
        }
    }

    defaultConfig {
        // NEVER CHANGE: a different applicationId is a different app (data loss). See D-003.
        applicationId = "com.personal.meal_planner"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        multiDexEnabled = true
    }

    // Debug and release are signed with the SAME personal key, so any build can be
    // installed over any other without uninstalling (which would wipe the data).
    buildTypes {
        val signing = signingConfigs.getByName("personal")
        debug {
            signingConfig = signing
        }
        release {
            signingConfig = signing
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    // The same version as the Reminders app, proven on the same phone.
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
