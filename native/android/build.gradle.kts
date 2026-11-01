plugins {
    alias(libs.plugins.android.application) apply false
    alias(libs.plugins.kotlin.jvm) apply false
    alias(libs.plugins.kotlin.compose) apply false
    alias(libs.plugins.kotlin.serialization) apply false
}

// The repo sits in iCloud Documents, which evicts and duplicates build files, so output goes to Caches.
allprojects {
    layout.buildDirectory.set(File(System.getProperty("user.home"), "Library/Caches/jade-android/$name"))
}
