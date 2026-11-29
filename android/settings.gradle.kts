pluginManagement {
    val flutterSdkPath =
        run {
            val properties = java.util.Properties()
            file("local.properties").inputStream().use { properties.load(it) }
            val flutterSdkPath = properties.getProperty("flutter.sdk")
            require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
            flutterSdkPath
        }

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
<<<<<<< HEAD
    id("com.android.application") version "8.8.2" apply false
    id("org.jetbrains.kotlin.android") version "2.1.0" apply false // <-- Update from 2.1.0 to 2.2.0
    id("com.google.gms.google-services") version "4.4.2" apply false
=======
    id("com.android.application") version "8.11.1" apply false
    // 2.3 or newer: the Firebase Android SDKs carry Kotlin 2.4 metadata, which 2.2 cannot read.
    id("org.jetbrains.kotlin.android") version "2.3.20" apply false
>>>>>>> priyanshu-admin
}

include(":app")

