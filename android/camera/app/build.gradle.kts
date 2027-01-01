import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

// The key an installable version is signed with is never in the repository: RIME_ANDROID_KEYS names a properties file with
// storeFile, storePassword, keyAlias and keyPassword. Without it the release build stays unsigned.
val keys = System.getenv("RIME_ANDROID_KEYS")?.let { path -> Properties().apply { file(path).inputStream().use { load(it) } } to file(path).parentFile }

android {
    namespace = "org.rimeos.camera"
    compileSdk = 36
    buildToolsVersion = "36.1.0"
    ndkVersion = "28.2.13676358"
    defaultConfig {
        applicationId = "org.rimeos.camera"
        minSdk = 31
        targetSdk = 36
        versionCode = 2
        versionName = "0.2"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        // x86_64 is for the emulator only: -Pabi=x86_64
        ndk { abiFilters += (findProperty("abi") as String? ?: "arm64-v8a").split(",") }
        externalNativeBuild { cmake { arguments += "-DANDROID_STL=c++_static" } }
    }
    externalNativeBuild { cmake { path = file("src/main/cpp/CMakeLists.txt"); version = "3.31.6" } }
    signingConfigs {
        if (keys != null) create("rime") {
            storeFile = keys.second.resolve(keys.first.getProperty("storeFile"))
            storePassword = keys.first.getProperty("storePassword")
            keyAlias = keys.first.getProperty("keyAlias")
            keyPassword = keys.first.getProperty("keyPassword")
        }
    }
    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "rules.pro")
            signingConfig = signingConfigs.findByName("rime")
        }
    }
    buildFeatures { compose = true }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
    packaging { resources.excludes += "META-INF/**" }
    lint { abortOnError = true; disable += "GradleDependency" }
}

dependencies {
    implementation(platform("androidx.compose:compose-bom:2025.11.01"))
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.activity:activity-compose:1.11.0")
    implementation("androidx.core:core-ktx:1.17.0")
    implementation("androidx.exifinterface:exifinterface:1.4.1")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20250517")
    androidTestImplementation("androidx.test:runner:1.7.0")
    androidTestImplementation("androidx.test:rules:1.7.0")
    androidTestImplementation("androidx.test.ext:junit:1.3.0")
    androidTestImplementation("androidx.test.uiautomator:uiautomator:2.3.0")
}

kotlin { compilerOptions { jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17 } }
