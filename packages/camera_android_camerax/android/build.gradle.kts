import java.io.File
import java.util.Properties

group = "io.flutter.plugins.camerax"
version = "1.0"

plugins {
    id("com.android.library")
    id("org.jetbrains.kotlin.android")
}

// Find the Flutter engine version from your Flutter SDK (path is in android/local.properties)
val localProps = Properties()
File(rootProject.projectDir, "local.properties").inputStream().use { localProps.load(it) }
val flutterSdkPath: String = localProps.getProperty("flutter.sdk")
val engineHash: String? = listOf("bin/internal/engine.version", "bin/cache/engine.stamp")
    .map { File(flutterSdkPath, it) }
    .firstOrNull { it.exists() }
    ?.readText()?.trim()

repositories {
    google()
    mavenCentral()
    maven { url = uri("https://storage.googleapis.com/download.flutter.io") }
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

android {
    namespace = "io.flutter.plugins.camerax"
    compileSdk = 36

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        minSdk = 23
    }

    lint {
        checkAllWarnings = false
        warningsAsErrors = false
        abortOnError = false
    }
}

dependencies {
    if (engineHash != null) {
        compileOnly("io.flutter:flutter_embedding_debug:1.0.0-$engineHash")
    }
    val cameraxVersion = "1.6.2"
    implementation("androidx.camera:camera-core:$cameraxVersion")
    implementation("androidx.camera:camera-camera2:$cameraxVersion")
    implementation("androidx.camera:camera-lifecycle:$cameraxVersion")
    implementation("androidx.camera:camera-video:$cameraxVersion")
    implementation("com.google.guava:guava:33.8.0-android")
}