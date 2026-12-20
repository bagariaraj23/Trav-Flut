import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android plugin.
    id("dev.flutter.flutter-gradle-plugin")
}

// google-services.json is gitignored. Apply the plugin when the file is present
// so a checkout without it can still produce an APK. The Dart app does not
// initialize Firebase; App Distribution upload does not need this file.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
} else {
    println("google-services.json is missing; building without the Google Services plugin")
}

// Load .env file
val envFile = project.rootProject.file("../.env")
val envProperties = Properties()
if (envFile.exists()) {
    if (envFile.exists()) {
        try {
            envProperties.load(FileInputStream(envFile))
            println("✅ Loaded .env file successfully")
        } catch (e: Exception) {
            println("⚠️ Error loading .env file: ${e.message}")
        }
    } else {
        println("⚠️ .env file not found at: ${envFile.absolutePath}")
    }
}

// Permanent release key, gitignored. Android only installs an update over an
// app signed with the same key, so every released APK must use this one.
val keyFile = project.rootProject.file("key.properties")
val keyProperties = Properties()
if (keyFile.exists()) {
    FileInputStream(keyFile).use { keyProperties.load(it) }
}

android {
    namespace = "com.example.tripthread"
    // permission_handler_android 14 requires compileSdk 37. Flutter 3.50
    // still defaults the app to 36, and compileSdk can be higher than targetSdk.
    compileSdk = 37
    ndkVersion = "27.0.12077973"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        resValues = true
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.tripthread"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // Inject Mapbox token from .env
        resValue("string", "mapbox_access_token", 
            envProperties.getProperty("MAPBOX_ACCESS_TOKEN", ""))
    }

    signingConfigs {
        if (keyFile.exists()) {
            create("release") {
                storeFile = file(keyProperties.getProperty("storeFile"))
                storePassword = keyProperties.getProperty("storePassword")
                keyAlias = keyProperties.getProperty("keyAlias")
                keyPassword = keyProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // Without key.properties this falls back to the debug key, which is
            // fine for local runs. distribute_apk.sh refuses to ship that.
            signingConfig = signingConfigs.findByName("release")
                ?: signingConfigs.getByName("debug")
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

// Ensure shared_preferences_android uses the Java legacy plugin in the registrant, but avoid double-replacing
tasks.whenTaskAdded {
    if (name == "compileDebugJavaWithJavac" || name == "compileReleaseJavaWithJavac") {
        val registrant = layout.projectDirectory.file("src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java")
        doFirst {
            val file = registrant.asFile
            if (file.exists()) {
                val original = "new io.flutter.plugins.sharedpreferences.SharedPreferencesPlugin()"
                val legacy = "new io.flutter.plugins.sharedpreferences.LegacySharedPreferencesPlugin()"
                val text = file.readText()
                if (text.contains(original)) {
                    file.writeText(text.replace(original, legacy))
                }
            }
        }
    }
}
