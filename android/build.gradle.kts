import groovy.json.JsonSlurper
import java.io.File
import java.util.Properties
import org.jetbrains.kotlin.gradle.dsl.JvmTarget
import org.jetbrains.kotlin.gradle.tasks.KotlinCompile

allprojects {
    repositories {
        google()
        mavenCentral()
        maven { url = uri("https://storage.googleapis.com/download.flutter.io") }
    }
}

// Flutter engine version, read from your Flutter SDK (path is in android/local.properties)
val localProps = Properties()
File(rootDir, "local.properties").inputStream().use { localProps.load(it) }
val flutterSdkPath: String = localProps.getProperty("flutter.sdk")
val engineHash: String? = listOf("bin/internal/engine.version", "bin/cache/engine.stamp")
    .map { File(flutterSdkPath, it) }
    .firstOrNull { it.exists() }
    ?.readText()?.trim()

val newBuildDir: Directory = rootProject.layout.buildDirectory.dir("../../build").get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}

// Give every plugin access to Flutter's own classes
subprojects {
    val sub = this
    if (sub.name != "app" && engineHash != null) {
        sub.plugins.withId("com.android.library") {
            sub.dependencies.add("compileOnly", "io.flutter:flutter_embedding_debug:1.0.0-$engineHash")
        }
    }
}

// Connect plugins to the other plugins they depend on
// (the list comes from .flutter-plugins-dependencies in the project folder)
val pluginsFile = File(rootDir.parentFile, ".flutter-plugins-dependencies")
if (pluginsFile.exists()) {
    @Suppress("UNCHECKED_CAST")
    val json = JsonSlurper().parseText(pluginsFile.readText()) as Map<String, Any?>
    @Suppress("UNCHECKED_CAST")
    val androidPlugins = ((json["plugins"] as? Map<String, Any?>)?.get("android") as? List<Map<String, Any?>>)
        ?: emptyList()
    for (entry in androidPlugins) {
        val pluginName = entry["name"] as String
        @Suppress("UNCHECKED_CAST")
        val deps = (entry["dependencies"] as? List<String>) ?: emptyList()
        subprojects {
            val sub = this
            if (sub.name == pluginName) {
                sub.plugins.withId("com.android.library") {
                    for (dep in deps) {
                        if (dep != pluginName && rootProject.findProject(":$dep") != null) {
                            sub.dependencies.add("implementation", sub.project(":$dep"))
                        }
                    }
                }
            }
        }
    }
}

// Force every plugin to use Kotlin target 17
subprojects {
    tasks.withType<KotlinCompile>().configureEach {
        compilerOptions.jvmTarget.set(JvmTarget.JVM_17)
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}