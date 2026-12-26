group = "com.core.bg_location"
version = "1.0-SNAPSHOT"

// The engine is a prebuilt binary: an AAR in the Maven repository at android/repo, which ships inside the plugin.
// Replace it with scripts/update-engine.sh, which also updates this version.
val bgLocationCoreVersion = "1.5.5"
val bundledRepo = file("repo")
check(bundledRepo.resolve("com/core/bg-location-core/$bgLocationCoreVersion").isDirectory) {
    "bg_location_core: engine $bgLocationCoreVersion is missing from $bundledRepo"
}

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

// The app provides the Android Gradle Plugin and Kotlin; a plugin must not pin its own copies
// (a second AGP on the classpath breaks hosts on a different AGP version).

// The app, not this plugin, resolves the AAR's dependency graph, so the repository must be visible to it too.
rootProject.allprojects {
    repositories {
        maven { url = uri(bundledRepo) }
    }
}

plugins {
    id("com.android.library")
}

android {
    namespace = "com.core.bg_location"

    compileSdk = 36

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    sourceSets {
        getByName("main") {
            java.srcDirs("src/main/kotlin")
        }
        getByName("test") {
            java.srcDirs("src/test/kotlin")
        }
    }

    defaultConfig {
        // The engine needs API 26; an app using this plugin must set minSdk to 26 or higher.
        minSdk = 26
    }

    testOptions {
        unitTests {
            isIncludeAndroidResources = true
            all {
                it.useJUnitPlatform()

                it.outputs.upToDateWhen { false }

                it.testLogging {
                    events("passed", "skipped", "failed", "standardOut", "standardError")
                    showStandardStreams = true
                }
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    implementation("com.core:bg-location-core:$bgLocationCoreVersion")
    implementation("androidx.startup:startup-runtime:1.2.0")
    implementation("androidx.lifecycle:lifecycle-process:2.8.7")

    testImplementation("org.jetbrains.kotlin:kotlin-test")
}
