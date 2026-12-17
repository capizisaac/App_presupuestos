import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Llave de publicación (fuera del repositorio). Se crea con
// android/crear_llave.ps1, que escribe android/key.properties.
val archivoLlave = rootProject.file("key.properties")
val llave = Properties().apply {
    if (archivoLlave.exists()) archivoLlave.inputStream().use { load(it) }
}

android {
    namespace = "io.github.capizisaac.finanzas"
    // flutter_local_notifications exige compileSdk 37.
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // No cambiar tras publicar: Android lo trataría como otra app.
        applicationId = "io.github.capizisaac.finanzas"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (archivoLlave.exists()) {
            create("release") {
                storeFile = file(llave.getProperty("storeFile"))
                storePassword = llave.getProperty("storePassword")
                keyAlias = llave.getProperty("keyAlias")
                keyPassword = llave.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

flutter {
    source = "../.."
}

// Sin llave no se genera un APK de publicación: así nunca se reparte uno
// firmado con la llave de pruebas.
gradle.taskGraph.whenReady {
    val publica = allTasks.any { it.project == project && it.name.endsWith("Release") }
    if (publica && !archivoLlave.exists()) {
        throw GradleException(
            "Falta android/key.properties. Crea tu llave con android/crear_llave.ps1"
        )
    }
}
