plugins {
    id("com.android.application")
    kotlin("android")
}

android {
    compileSdk = 31

    defaultConfig {
        applicationId = "com.example.app"
        minSdk = 21
        targetSdk = 31
        versionCode = 1
        versionName = "1.0"
        ndkVersion = "26.3.11579264"
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
}

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

// Remove the duplicate 'clean' task definition
// tasks.register<Delete>("clean") {
//     delete(rootProject.layout.buildDirectory)
// }