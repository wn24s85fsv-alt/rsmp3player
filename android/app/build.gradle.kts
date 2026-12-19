plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
    id("org.jetbrains.kotlin.plugin.serialization")
}

// CI passes the GitHub run number, so every build is a newer update.
val buildNumber = (System.getenv("BUILD_NUMBER") ?: "1").toInt()

android {
    namespace = "com.rsmp3.player"
    compileSdk = 35

    defaultConfig {
        applicationId = "com.rsmp3.player"
        minSdk = 29          // Quest 3S runs Horizon OS (Android 14)
        targetSdk = 34
        versionCode = buildNumber
        versionName = "0.1.$buildNumber"
        // Firebase Realtime Database URL for live sync (GitHub secret SYNC_DB_URL; can also be typed in Settings › Sync)
        val syncUrl = (System.getenv("SYNC_DB_URL") ?: "").trim().replace("\"", "")
        buildConfigField("String", "SYNC_DB_URL", "\"$syncUrl\"")
    }

    signingConfigs {
        // A fixed key so a new APK installs over the old one and keeps your data.
        // If the KEYSTORE_FILE env var is set (from a GitHub secret), that key is used instead.
        create("sideload") {
            val custom = System.getenv("KEYSTORE_FILE")
            storeFile = if (custom != null) file(custom) else rootProject.file("keystore/sideload.jks")
            storePassword = System.getenv("KEYSTORE_PASSWORD") ?: "rsmp3sideload"
            keyAlias = System.getenv("KEY_ALIAS") ?: "rsmp3"
            keyPassword = System.getenv("KEY_PASSWORD") ?: System.getenv("KEYSTORE_PASSWORD") ?: "rsmp3sideload"
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            signingConfig = signingConfigs.getByName("sideload")
        }
        debug {
            signingConfig = signingConfigs.getByName("sideload")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
    packaging { resources.excludes.add("META-INF/LICENSE") }
    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }
    buildFeatures {
        compose = true
        buildConfig = true
    }
}

dependencies {
    val composeBom = platform("androidx.compose:compose-bom:2024.12.01")
    implementation(composeBom)
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")
    implementation("androidx.compose.ui:ui-tooling-preview")
    debugImplementation("androidx.compose.ui:ui-tooling")

    implementation("androidx.core:core-ktx:1.15.0")
    implementation("androidx.activity:activity-compose:1.9.3")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.8.7")
    implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.8.7")
    implementation("androidx.navigation:navigation-compose:2.8.5")
    implementation("androidx.documentfile:documentfile:1.0.1")

    val media3 = "1.5.1"
    implementation("androidx.media3:media3-exoplayer:$media3")
    implementation("androidx.media3:media3-session:$media3")
    implementation("com.google.guava:guava:33.3.1-android")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-guava:1.9.0")

    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.7.3")
    implementation("io.coil-kt:coil-compose:2.7.0")

    // Meta Spatial SDK: mixed-reality mode (mr/MixedRealityActivity.kt)
    val spatial = "0.15.0"
    implementation("com.meta.spatial:meta-spatial-sdk:$spatial")
    implementation("com.meta.spatial:meta-spatial-sdk-toolkit:$spatial")
    implementation("com.meta.spatial:meta-spatial-sdk-vr:$spatial")
    implementation("com.meta.spatial:meta-spatial-sdk-compose:$spatial")
}
