import java.util.zip.ZipFile

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
}

android {
    namespace = "app.finly.mobile"
    compileSdk = 37
    defaultConfig {
        // Same id as iOS. Permanent once on Play.
        applicationId = "app.finly.mobile"
        minSdk = 26   // AES-GCM, variable fonts and java.time without desugaring
        targetSdk = 37
        versionCode = 1
        versionName = "0.1"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
    buildFeatures { compose = true }
    // Slim Swift answers for DeviceDifferentialTest (scratchpad/verify_android_classifier.sh), outside the repo. Absent, that test skips.
    sourceSets.getByName("androidTest").assets.directories.add(File(System.getProperty("user.home"), "Library/Caches/jade-android/fixtures/device").path)
}

dependencies {
    implementation(project(":core"))
    implementation(libs.serialization.json)
    implementation(platform(libs.compose.bom))
    implementation(libs.compose.ui)
    implementation(libs.compose.material3)
    implementation(libs.litert) // runs the on-device name model (NameModel)
    implementation(libs.pdfbox) // a PDF statement's own text, on the phone (PdfText)
    implementation(libs.mlkit.text) // scans and photos, bundled so nothing is fetched at run time (PdfText)
    implementation(libs.work.runtime) // background bank refresh and rung B (BackgroundWork); already pulled in by ML Kit at this version
    implementation(libs.biometric)
    implementation(libs.fragment) // biometric alone brings 1.2.5, whose FragmentActivity crashes every Activity Result launcher
    implementation(libs.compose.icons)
    implementation(libs.compose.preview)
    implementation(libs.activity.compose)
    debugImplementation(libs.compose.tooling)
    androidTestImplementation(libs.android.test.junit)
    androidTestImplementation(libs.android.test.runner)
}

// iCloud Documents has handed this build an empty file (a 0-byte font shipped with no error), so an empty
// resource or asset in the APK fails the build rather than quietly falling back to a system default.
tasks.matching { it.name.startsWith("package") && (it.name.endsWith("Debug") || it.name.endsWith("Release")) }.configureEach {
    doLast {
        outputs.files.asFileTree.matching { include("*.apk") }.forEach { apk ->
            ZipFile(apk).use { z ->
                val empty = z.entries().asSequence()
                    .filter { !it.isDirectory && it.size == 0L && (it.name.startsWith("res/") || it.name.startsWith("assets/")) }
                    .map { it.name }.toList()
                check(empty.isEmpty()) { "${apk.name} has empty files: $empty. Clean and rebuild." }
            }
        }
    }
}
