import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The key releases are signed with: environment variables, or else android/key.properties.
// Neither is versioned: without them, the debug key is used.
val signingSettings: Map<String, String> = run {
    val names = mapOf(
        "storeFile" to "GALETTE_KEYSTORE",
        "storePassword" to "GALETTE_KEYSTORE_PASSWORD",
        "keyAlias" to "GALETTE_KEY_ALIAS",
    )
    // an absent secret is an empty variable in GitHub Actions
    val variables = names.mapValues { System.getenv(it.value).orEmpty() }.filterValues { it.isNotBlank() }
    val file = rootProject.file("key.properties")
    val fromFile = variables.isEmpty() && file.exists()
    val settings = if (fromFile) {
        val properties = Properties().apply { file.reader().use { load(it) } }
        names.keys.associateWith { properties.getProperty(it).orEmpty() }.filterValues { it.isNotBlank() }
    } else {
        variables
    }

    if (settings.isNotEmpty() || fromFile) {
        val missing = listOf("storeFile", "storePassword").filter { it !in settings }
        if (missing.isNotEmpty()) {
            val labels = missing.map { if (fromFile) it else names.getValue(it) }
            val source = if (fromFile) "android/key.properties" else "the environment"
            throw GradleException("Incomplete signing settings: ${labels.joinToString()} missing from $source.")
        }
        val store = rootProject.file(settings.getValue("storeFile"))
        if (!store.isFile) {
            throw GradleException("The signing keystore does not exist: $store")
        }
    }
    settings
}

android {
    namespace = "eu.galette"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "eu.galette"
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
        if (signingSettings.isNotEmpty()) {
            create("release") {
                storeFile = rootProject.file(signingSettings.getValue("storeFile"))
                storePassword = signingSettings.getValue("storePassword")
                keyAlias = signingSettings["keyAlias"] ?: "galette"
                // a PKCS12 keystore has a single password
                keyPassword = storePassword
            }
        }
    }

    buildTypes {
        release {
            val releaseSigning = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
            // F-Droid removes this line, and the block above: no space in the value
            signingConfig = releaseSigning
        }
    }
}

androidComponents {
    onVariants(selector().withBuildType("release")) { variant ->
        // Releases only contain Flutter for arm64-v8a. Some plugins bring libraries for other
        // architectures: Android would install the application there, and it could not start.
        variant.packaging.jniLibs.excludes.addAll("lib/armeabi-v7a/**", "lib/x86/**", "lib/x86_64/**")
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
