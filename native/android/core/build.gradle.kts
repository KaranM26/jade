// The Android counterpart of JadeCore: every decision about money, no view on how it looks.
// Plain JVM so `./gradlew :core:test` runs on the Mac with no emulator.
plugins {
    alias(libs.plugins.kotlin.jvm)
    alias(libs.plugins.kotlin.serialization)
}

dependencies {
    implementation(libs.serialization.json)
    testImplementation(libs.junit)
}

kotlin { compilerOptions { jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17) } }
java { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }

tasks.test {
    // The SAME vector files the Swift tests read, in place: a copy could go stale unnoticed.
    systemProperty("jade.vectors", rootDir.resolve("../ios/JadeApp/Tests/JadeCoreTests").canonicalPath)
    systemProperty("jade.store.vectors", rootDir.resolve("../ios/JadeStore/Tests/JadeStoreTests").canonicalPath)
    // The other platforms' files for the interop check (scratchpad/verify_android_interop.sh). Absent is skipped.
    System.getenv("JADE_INTEROP_IN")?.let { systemProperty("jade.interop.in", it) }
    System.getenv("JADE_INTEROP_OUT")?.let { systemProperty("jade.interop.out", it) }
    // The differential fixtures live outside the repo: never let an old pass stand in for a run against fresh ones.
    outputs.upToDateWhen { false }
    testLogging { events("failed"); exceptionFormat = org.gradle.api.tasks.testing.logging.TestExceptionFormat.FULL }
}
