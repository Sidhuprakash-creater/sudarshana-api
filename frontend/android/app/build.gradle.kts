plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.misinfo_guard"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.example.misinfo_guard"
        minSdk = flutter.minSdkVersion   
        targetSdk = 33 
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // MASTER FIX: Programmatically strip 'specialUse' to allow installation on Android 13
    applicationVariants.all {
        outputs.all {
            val output = this as com.android.build.gradle.internal.api.ApkVariantOutputImpl
            output.processManifestProvider.get().doLast {
                val manifestFile = output.processResourcesProvider.get().manifestFile
                if (manifestFile.exists()) {
                    var content = manifestFile.readText()
                    // Remove both the attribute and any potentially conflicting permission
                    content = content.replace("android:foregroundServiceType=\"specialUse\"", "")
                    content = content.replace("android:foregroundServiceType=\"none\"", "")
                    manifestFile.writeText(content)
                }
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}
