import java.util.Base64
import java.net.URI
import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// CI and local builds without the private configuration keep push disabled.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}

val signingProperties = Properties()
val signingFile = rootProject.file("key.properties")
if (signingFile.exists()) signingProperties.load(FileInputStream(signingFile))
val releaseRequested = gradle.startParameter.taskNames.any { it.contains("release", ignoreCase = true) }
if (releaseRequested) {
    val defines = (project.findProperty("dart-defines") as? String).orEmpty()
        .split(",").filter { it.isNotBlank() }
        .map { String(Base64.getDecoder().decode(it)) }
    val api = defines.firstOrNull { it.startsWith("API_BASE_URL=") }
        ?.substringAfter("=").orEmpty()
    val uri = runCatching { URI(api) }.getOrNull()
    val host = uri?.host.orEmpty()
    if (uri?.scheme != "https" || !host.contains(".") ||
        host.matches(Regex("[0-9.]+")) || host.endsWith(".local") ||
        host.endsWith(".internal") || host.endsWith(".localhost") ||
        uri?.userInfo != null || uri?.query != null || uri?.fragment != null) {
        throw GradleException("Release requires --dart-define=API_BASE_URL=https://public-gateway-domain")
    }
}
if (releaseRequested && !signingFile.exists()) throw GradleException("Release requires private android/key.properties and a production keystore. See docs/DEPLOYMENT.md.")

android {
    namespace = "com.alumvid.mobile"
    // flutter_local_notifications 21 requiere compilar con el SDK 36.
    compileSdk = maxOf(flutter.compileSdkVersion, 36)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.alumvid.mobile"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (signingFile.exists()) create("production") {
            keyAlias = signingProperties.getProperty("keyAlias")
            keyPassword = signingProperties.getProperty("keyPassword")
            storeFile = file(signingProperties.getProperty("storeFile"))
            storePassword = signingProperties.getProperty("storePassword")
        }
    }
    buildTypes {
        debug {
            if (signingFile.exists()) signingConfig = signingConfigs.getByName("production")
        }
        release {
            // Release uses only the private production signing configuration.
            signingConfig = if (signingFile.exists()) signingConfigs.getByName("production") else null
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
