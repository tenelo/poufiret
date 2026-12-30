import java.util.Properties
import java.io.FileInputStream

val localProps = Properties()
val localPropsFile = rootProject.file("local.properties")
if (localPropsFile.exists()) {
    localProps.load(FileInputStream(localPropsFile))
}
val mapsApiKey: String = localProps.getProperty("MAPS_API_KEY") ?: ""

plugins {
    id("com.android.application")
    id("com.google.gms.google-services")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Cle de signature TCHILMIN : gardee HORS du depot (D:/App/Bloc/cles).
// Absente (autre poste) : l'APK est signee avec la cle de test, a ne pas
// distribuer.
val cleFichier = rootProject.file("../../cles/key.properties")
val cleDisponible = cleFichier.exists()
val cleProps = Properties()
if (cleDisponible) {
    cleFichier.reader(Charsets.UTF_8).use { cleProps.load(it) }
} else {
    logger.warn("ATTENTION : cles/key.properties absent, APK signee avec la cle de TEST.")
}

android {
    namespace = "cloud.tenelo.tchilmin"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "cloud.tenelo.tchilmin"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["MAPS_API_KEY"] = mapsApiKey
    }

    signingConfigs {
        if (cleDisponible) {
            create("release") {
                storeFile = cleFichier.resolveSibling(cleProps.getProperty("storeFile"))
                storePassword = cleProps.getProperty("storePassword")
                keyAlias = cleProps.getProperty("keyAlias")
                keyPassword = cleProps.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (cleDisponible) "release" else "debug")
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // Detection des Google Play Services (repli OpenStreetMap si absents).
    // Deja embarquee via google_maps_flutter ; declaree ici pour l'utiliser
    // directement depuis MainActivity.
    implementation("com.google.android.gms:play-services-base:18.5.0")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
