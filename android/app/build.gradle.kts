import java.util.Properties

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

// Optional release signing: android/key.properties (storeFile, storePassword,
// keyAlias, keyPassword). Without it, release builds are signed with the debug key.
val keyProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}

// The versionCode of Android, derived from the version of pubspec.yaml
// (versionName): ((major * 1000 + minor) * 1000 + patch) * 100 + stage, the
// stage being 99 for a release and the number of a pre-release (0.19.0-beta.2:
// 2) - so every version is above the one before it, and a pre-release below its
// release: 0.18.0 is 1800099. Not the build number, which counts commits (see
// .github/workflows/build.yml) and is shown in the app. With --split-per-abi,
// Flutter adds 1000 times the number of the ABI to it.
fun versionCodeOf(versionName: String?): Int {
    val match = Regex("""^(\d+)\.(\d+)\.(\d+)(?:-([^+]+))?(?:\+.*)?$""")
        .find(versionName ?: "") ?: return 1
    val (major, minor, patch) = match.destructured
    val pre = match.groupValues[4]
    val stage = if (pre.isEmpty()) {
        99
    } else {
        Regex("""(\d+)$""").find(pre)?.value?.toIntOrNull()?.coerceIn(0, 98) ?: 0
    }
    return ((major.toInt() * 1000 + minor.toInt()) * 1000 + patch.toInt()) * 100 + stage
}

android {
    namespace = "com.cathive.edna"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.cathive.edna"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = versionCodeOf(flutter.versionName)
        versionName = flutter.versionName
    }

    signingConfigs {
        if (keyProperties.containsKey("storeFile")) {
            create("release") {
                storeFile = rootProject.file(keyProperties.getProperty("storeFile"))
                storePassword = keyProperties.getProperty("storePassword")
                keyAlias = keyProperties.getProperty("keyAlias")
                keyPassword = keyProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release")
                ?: signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
