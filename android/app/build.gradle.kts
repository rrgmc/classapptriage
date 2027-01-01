plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.android)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.kotlin.serialization)
    // Writes the licenses of the libraries into res/raw of release builds, for the Licenses screen.
    alias(libs.plugins.oss.licenses)
}

// Release signing comes from SIGNING_* environment variables (see android/README.md).
// Without them, release builds use the debug key; CI refuses to publish such an APK.
val releaseStoreFile: String? = System.getenv("SIGNING_STORE_FILE")

// The version is the release tag: CI passes -PappVersion=X.Y.Z[-rc.N]. Never hand-edit it.
val appVersion = (findProperty("appVersion") as String?) ?: "0.0.0-dev"
val appVersionCode = appVersion.substringBefore('-').split('.').map { it.toInt() }
    .let { (major, minor, patch) -> major * 10_000 + minor * 100 + patch }
    .coerceAtLeast(1)

android {
    namespace = "com.rrgmc.classapptriage"
    compileSdk = 36

    defaultConfig {
        applicationId = "com.rrgmc.classapptriage"
        minSdk = 26
        targetSdk = 36
        versionCode = appVersionCode
        versionName = appVersion
    }

    signingConfigs {
        // Committed debug key (standard "android" passwords, not a secret) so
        // debug APKs built on any machine update each other.
        getByName("debug") {
            storeFile = rootProject.file("debug.keystore")
            storePassword = "android"
            keyAlias = "androiddebugkey"
            keyPassword = "android"
        }
        if (releaseStoreFile != null) {
            create("release") {
                storeFile = file(releaseStoreFile)
                storePassword = System.getenv("SIGNING_STORE_PASSWORD")
                keyAlias = System.getenv("SIGNING_KEY_ALIAS")
                keyPassword = System.getenv("SIGNING_KEY_PASSWORD")
            }
        }
    }

    // The invented messages and files of the demo, which the Mac app owns.
    val demoFiles = "../../apple/TriageKit/Sources/InventedClassApp/Resources"
    sourceSets {
        getByName("main").assets.directories.add(demoFiles)
        getByName("test").resources.directories.add(demoFiles)
    }

    buildTypes {
        debug {
            // Installs next to the release app. Its name ends in "(debug)": src/debug/res.
            applicationIdSuffix = ".debug"
        }
        release {
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
            isMinifyEnabled = false
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
    // Google Play installs parts of the bundle. The app has its own choice of language, so each phone gets both.
    bundle { language { enableSplit = false } }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions {
        jvmTarget = "17"
    }
    buildFeatures {
        compose = true
        buildConfig = true
    }
}

// APK files are named after the app: ClassAppTriage-<version>-<buildType>.apk
base {
    archivesName = "ClassAppTriage-${android.defaultConfig.versionName}"
}

dependencies {
    implementation(libs.classapp)
    implementation(libs.classapp.triage)
    implementation(libs.personal.ai.shared.update.check)
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.lifecycle.runtime.compose)
    implementation(libs.androidx.lifecycle.viewmodel.compose)
    implementation(libs.androidx.activity.compose)
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.ui.tooling.preview)
    implementation(libs.androidx.compose.material3)
    implementation(libs.androidx.compose.material.icons)
    implementation(libs.androidx.navigation.compose)
    implementation(libs.kotlinx.serialization.json)
    implementation(libs.kotlinx.coroutines.android)
    implementation(libs.okhttp)
    implementation(libs.coil.compose)
    implementation(libs.androidx.credentials)
    implementation(libs.androidx.credentials.play.services)
    implementation(libs.coil.network.okhttp)
    implementation(libs.androidx.work.runtime)
    debugImplementation(libs.androidx.compose.ui.tooling)

    testImplementation(libs.junit)
    testImplementation(libs.android.json)
    testImplementation(libs.kotlinx.coroutines.test)
    testImplementation(libs.okhttp.mockwebserver)
}
