import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val releaseSigningPropertyToEnvironment =
    linkedMapOf(
        "storeFile" to "ANDROID_KEYSTORE_PATH",
        "storePassword" to "ANDROID_KEYSTORE_PASSWORD",
        "keyAlias" to "ANDROID_KEY_ALIAS",
        "keyPassword" to "ANDROID_KEY_PASSWORD",
    )
val releaseSigningPropertiesFile = rootProject.file("key.properties")
val releaseSigningProperties =
    Properties().apply {
        if (releaseSigningPropertiesFile.isFile) {
            releaseSigningPropertiesFile.inputStream().use(::load)
        }
    }

fun releaseSigningValue(
    propertyName: String,
    environmentName: String,
): String? =
    providers.environmentVariable(environmentName).orNull?.takeIf { it.isNotBlank() }
        ?: releaseSigningProperties.getProperty(propertyName)?.takeIf { it.isNotBlank() }

val releaseSigningValues =
    releaseSigningPropertyToEnvironment.mapValues { (propertyName, environmentName) ->
        releaseSigningValue(propertyName, environmentName)
    }
val missingReleaseSigningValues =
    releaseSigningValues.filterValues { it == null }.keys.sorted()
val releaseKeystoreFile =
    releaseSigningValues.getValue("storeFile")?.let { rootProject.file(it) }
val releaseSigningProblem =
    when {
        missingReleaseSigningValues.isNotEmpty() ->
            "missing ${missingReleaseSigningValues.joinToString()}."
        releaseKeystoreFile?.isFile != true ->
            "the configured storeFile does not exist or is not a regular file."
        else -> null
    }

android {
    namespace = "com.woori.markspeak"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.woori.markspeak"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (releaseSigningProblem == null) {
            create("release") {
                storeFile = requireNotNull(releaseKeystoreFile)
                storePassword = requireNotNull(releaseSigningValues.getValue("storePassword"))
                keyAlias = requireNotNull(releaseSigningValues.getValue("keyAlias"))
                keyPassword = requireNotNull(releaseSigningValues.getValue("keyPassword"))
            }
        }
    }

    buildTypes {
        release {
            // An incomplete configuration stays unsigned. The task-graph guard below
            // then rejects every release artifact instead of falling back to a debug key.
            signingConfig = signingConfigs.findByName("release")
        }
    }
}

val androidApplicationProject = project
gradle.taskGraph.whenReady {
    val hasReleaseTask =
        allTasks.any { task ->
            task.project == androidApplicationProject &&
                task.name.contains("Release", ignoreCase = true)
        }
    if (hasReleaseTask && releaseSigningProblem != null) {
        throw GradleException(
            "Release signing is not configured: $releaseSigningProblem " +
                "Provide app/android/key.properties or the ANDROID_KEYSTORE_PATH, " +
                "ANDROID_KEYSTORE_PASSWORD, ANDROID_KEY_ALIAS, and ANDROID_KEY_PASSWORD " +
                "environment variables.",
        )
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
