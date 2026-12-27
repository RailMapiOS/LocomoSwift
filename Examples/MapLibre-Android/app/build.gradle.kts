plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.plugin.compose")
}

android {
    namespace = "com.example.locomoswift"
    compileSdk = 36
    defaultConfig {
        applicationId = "com.example.locomoswift"
        minSdk = 28
        targetSdk = 36
        versionCode = 1
        versionName = "1.0"
        ndk { abiFilters += "arm64-v8a" }
    }
    buildFeatures { compose = true }
    // MapLibre and Swift both bring the same C++ library.
    packaging { jniLibs { pickFirsts += "**/libc++_shared.so" } }
}

val buildSwift by tasks.registering(Exec::class) {
    description = "Builds LocomoSwift for Android."
    commandLine(rootProject.file("build-swift.sh").path)
}
tasks.named("preBuild") { dependsOn(buildSwift) }

dependencies {
    implementation(platform("androidx.compose:compose-bom:2026.02.01"))
    implementation("androidx.compose.material3:material3")
    implementation("androidx.activity:activity-compose:1.12.4")
    implementation("org.maplibre.gl:android-sdk:13.8.1")
}
