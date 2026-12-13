plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
}

// One VERSION for the whole repo (../VERSION). versionCode = MAJOR*10000 + MINOR*100 + PATCH.
// -Pnovrin.versionName / -Pnovrin.versionCode override both, as in novrin-kids.
val repoVersion = providers.fileContents(rootProject.layout.projectDirectory.file("../VERSION")).asText.get().trim()
val repoVersionParts = Regex("""(\d+)\.(\d+)\.(\d+)""").matchEntire(repoVersion)?.groupValues?.drop(1)?.map { it.toInt() }
    ?: error("VERSION must be MAJOR.MINOR.PATCH, found \"$repoVersion\"")
val repoVersionCode = repoVersionParts[0] * 10000 + repoVersionParts[1] * 100 + repoVersionParts[2]

android {
    namespace = "org.novrin.shield"
    compileSdk = 35

    defaultConfig {
        applicationId = "org.novrin.shield"
        minSdk = 29
        targetSdk = 35
        versionCode = providers.gradleProperty("novrin.versionCode").map { it.toInt() }.getOrElse(repoVersionCode)
        versionName = providers.gradleProperty("novrin.versionName").getOrElse(repoVersion)
    }

    buildFeatures {
        compose = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    testOptions {
        unitTests.all { test ->
            test.useJUnitPlatform()
            // The check engine's sources, for the test that keeps them free of Android types.
            val checkupSources = layout.projectDirectory.dir("src/main/kotlin/org/novrin/shield/checkup")
            test.systemProperty("novrin.checkupSources", checkupSources.asFile.absolutePath)
            test.inputs.dir(checkupSources).withPropertyName("checkupSources").withPathSensitivity(PathSensitivity.RELATIVE)
            // The app's text, for the test that keeps banned words out of it.
            val stringsXml = layout.projectDirectory.file("src/main/res/values/strings.xml")
            test.systemProperty("novrin.stringsXml", stringsXml.asFile.absolutePath)
            test.inputs.file(stringsXml).withPropertyName("stringsXml").withPathSensitivity(PathSensitivity.RELATIVE)
            test.testLogging {
                events("skipped", "failed")
                exceptionFormat = org.gradle.api.tasks.testing.logging.TestExceptionFormat.FULL
            }
            test.afterSuite(KotlinClosure2<TestDescriptor, TestResult, Unit>({ desc, result ->
                if (desc.parent == null) {
                    println("APP TESTS: ${result.testCount} run, ${result.successfulTestCount} passed, ${result.failedTestCount} failed, ${result.skippedTestCount} skipped")
                }
            }))
        }
    }
}

dependencies {
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.activity.compose)
    implementation(platform(libs.compose.bom))
    implementation(libs.compose.ui)
    implementation(libs.compose.material3)

    testImplementation(platform(libs.junit.bom))
    testImplementation(libs.junit.jupiter)
    testRuntimeOnly(libs.junit.platform.launcher)
}
