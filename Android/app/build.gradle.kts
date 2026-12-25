import java.time.LocalDate
import java.time.ZoneOffset

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
    id("org.jetbrains.kotlin.plugin.serialization")
}

// Android shares the Mac's (and Windows') version: Resources/Info.plist CFBundleShortVersionString. (The iPhone runs its
// own number in iOS/project.yml, one behind, since the App Store had already taken 1.0.)
val sharedVersion: String = rootDir.parentFile.resolve("Resources/Info.plist").takeIf { it.exists() }?.readText()
    ?.let { Regex("CFBundleShortVersionString</key>\\s*<string>([0-9.]+)").find(it)?.groupValues?.get(1) } ?: "1.0"
val buildDay: String = LocalDate.now(ZoneOffset.UTC).toString()
val buildTime: Long = System.currentTimeMillis() / 1000

// The release key never lives in the repo: CI decodes the ANDROID_KEYSTORE_B64 secret to a temp file and passes its path
// (plus ANDROID_KEYSTORE_PASSWORD, ANDROID_KEY_ALIAS, ANDROID_KEY_PASSWORD) in the environment.
val releaseKeystore = System.getenv("ANDROID_KEYSTORE_PATH")?.takeIf { it.isNotBlank() && file(it).exists() }

// versionCode only ever goes up, so each published APK installs over the last: the CI run number of this workflow
// (monotonic per workflow), else the commit count for a local build.
val ciRun: Int? = System.getenv("GITHUB_RUN_NUMBER")?.toIntOrNull()
val commitCount: Int = runCatching {
    providers.exec { commandLine("git", "rev-list", "--count", "HEAD"); workingDir = rootDir; isIgnoreExitValue = true }
        .standardOutput.asText.get().trim().toInt()
}.getOrDefault(1)

// Which GitHub release the in-app update check reads: the one this build's branch publishes to.
val updateTag: String = if (System.getenv("GITHUB_REF_NAME") == "main") "android-latest" else "android-beta"

// Firebase (push for AI alerts) without a google-services.json in the repo: the app's Firebase settings come from Gradle
// properties (-PFIREBASE_APP_ID=…, or ~/.gradle/gradle.properties) or the environment (CI secrets). Empty: push stays off.
fun setting(name: String, default: String = ""): String =
    (findProperty(name) as String?)?.takeIf { it.isNotBlank() } ?: System.getenv(name)?.takeIf { it.isNotBlank() } ?: default

android {
    namespace = "com.alenlvovich.triage"
    compileSdk = 35

    defaultConfig {
        applicationId = "com.alenlvovich.triage"
        minSdk = 29
        targetSdk = 35
        // CI stamps these: the run number as the version code, the shared version + commit as the name
        versionCode = ciRun ?: commitCount
        versionName = "$sharedVersion · " + (System.getenv("GITHUB_SHA")?.take(7) ?: "local")
        // License keys cover builds made before their updates-until date (same rule as the Mac and PC)
        buildConfigField("String", "BUILD_DATE", "\"$buildDay\"")
        // Sideloaded builds look for a newer APK on GitHub; a Play build (TRIAGE_PLAY_BUILD=1) leaves updates to Play
        buildConfigField("long", "BUILD_TIME", "${buildTime}L")
        buildConfigField("boolean", "UPDATE_CHECK", if (System.getenv("TRIAGE_PLAY_BUILD") == "1") "false" else "true")
        buildConfigField("String", "UPDATE_TAG", "\"$updateTag\"")
        // Sideloaded APKs sell Pro like the iPhone does (Paddle checkout on the website); a Play build doesn't
        buildConfigField("boolean", "PURCHASE_UI", if (System.getenv("TRIAGE_PLAY_BUILD") == "1") "false" else "true")
        // The Triage relay (Tools/license/worker/src/relay.js) and the Firebase app it pushes to
        buildConfigField("String", "RELAY_URL", "\"${setting("TRIAGE_RELAY_URL", "https://triage.fyi/api/relay")}\"")
        // Where opt-in crash reports go; empty: no crash reports (Tools/CRASH_REPORTS.md)
        buildConfigField("String", "CRASH_DSN", "\"${setting("TRIAGE_CRASH_DSN")}\"")
        for (k in listOf("FIREBASE_APP_ID", "FIREBASE_API_KEY", "FIREBASE_PROJECT_ID", "FIREBASE_SENDER_ID")) buildConfigField("String", k, "\"${setting(k)}\"")
    }

    // Release builds are signed only with the private key from repo secrets (ANDROID_KEYSTORE_PATH and friends).
    // Without it a release build stops instead of quietly using a debug key. Debug builds use the SDK's own debug key.
    signingConfigs {
        if (releaseKeystore != null) {
            create("release") {
                storeFile = file(releaseKeystore)
                storePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("ANDROID_KEY_ALIAS")
                keyPassword = System.getenv("ANDROID_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            // Never debuggable: no attaching a debugger or run-as into a user's data on a published build.
            isDebuggable = false
            isJniDebuggable = false
            // R8 stays off for now: Bouncy Castle (JCA provider), kwik, pdfbox and kotlinx.serialization lean on
            // reflection and resources, and a shrunk build can't be checked on a device from CI. Turn it on with keep rules
            // once a release APK has been tried by hand.
            isMinifyEnabled = false
            if (releaseKeystore != null) signingConfig = signingConfigs.getByName("release")
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // the QUIC library uses newer Java collection APIs: older Androids get them from the desugaring library
        isCoreLibraryDesugaringEnabled = true
    }
    kotlinOptions { jvmTarget = "17" }
    buildFeatures { compose = true; buildConfig = true }
    packaging {
        resources {
            excludes += setOf("META-INF/versions/9/OSGI-INF/MANIFEST.MF", "META-INF/{AL2.0,LGPL2.1}", "META-INF/DEPENDENCIES",
                "module-info.class", "META-INF/versions/*/module-info.class", "META-INF/LICENSE*", "META-INF/NOTICE*")
        }
    }
    lint {
        abortOnError = true
        checkReleaseBuilds = false
        // version nags need the network and say nothing about this app
        disable += setOf("GradleDependency", "NewerVersionAvailable", "AndroidGradlePluginVersion", "ObsoleteLintCustomCheck",
            // the QUIC library (kwik) references javax.naming for certificate host names, which Triage never checks
            "InvalidPackage")
    }
    testOptions { unitTests.isReturnDefaultValues = true }
}

// A release build with no release key stops here, so a debug-signed APK never goes out as a release.
gradle.taskGraph.whenReady {
    val wantsRelease = allTasks.any { it.project == project && Regex("^(assemble|bundle|package)Release$").matches(it.name) }
    if (wantsRelease && releaseKeystore == null) {
        throw GradleException("No release key: set ANDROID_KEYSTORE_PATH, ANDROID_KEYSTORE_PASSWORD, ANDROID_KEY_ALIAS and ANDROID_KEY_PASSWORD, or build the debug variant.")
    }
}

dependencies {
    val bom = platform("androidx.compose:compose-bom:2024.10.01")
    implementation(bom)
    implementation("androidx.core:core-ktx:1.13.1")
    implementation("androidx.activity:activity-compose:1.9.3")
    implementation("androidx.lifecycle:lifecycle-runtime-ktx:2.8.7")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.8.7")
    implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.8.7")
    implementation("androidx.lifecycle:lifecycle-process:2.8.7")
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")
    implementation("androidx.navigation:navigation-compose:2.8.4")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.9.0")
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.7.3")
    // the link: WebSocket (plain or TLS) to the computer
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
    // the same primitives as CryptoKit / the PC's BouncyCastle: P-256 ECDH, HKDF-SHA256, ChaChaPoly, HMAC, Ed25519
    implementation("org.bouncycastle:bcprov-jdk18on:1.79")
    // pairing secrets and the license key, sealed by a key in the Android Keystore
    implementation("androidx.security:security-crypto:1.1.0-alpha06")
    // scanning the pairing QR
    val camerax = "1.4.0"
    implementation("androidx.camera:camera-camera2:$camerax")
    implementation("androidx.camera:camera-lifecycle:$camerax")
    implementation("androidx.camera:camera-view:$camerax")
    implementation("com.google.mlkit:barcode-scanning:17.3.0")
    // Files: the PDF editor reads words and writes marks, pages and forms (Android's PdfRenderer only draws)
    // (its own Bouncy Castle is left out: the app's newer one above has the same classes)
    implementation("com.tom-roush:pdfbox-android:2.0.27.0") { exclude(group = "org.bouncycastle") }
    // alerts and widget readings while the app is closed, and the home-screen widgets
    implementation("androidx.work:work-runtime-ktx:2.9.1")
    implementation("androidx.glance:glance-appwidget:1.1.1")
    // Remote: a half-folded phone puts the computer above the hinge and the keyboard below (like the iPhone Duo)
    implementation("androidx.window:window:1.3.0")
    // Buying Pro on sideloaded builds: the website's checkout in a Custom Tab
    implementation("androidx.browser:browser:1.8.0")

    // the QUIC door (the iPhone's first way in from away): pure-Java QUIC + TLS 1.3, no platform QUIC on Android
    implementation("tech.kwik:kwik:0.12.5")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.3")
    // pushes from the Triage relay (AI alerts with the app closed); set up from build settings, see FIREBASE_* above
    implementation("com.google.firebase:firebase-messaging:24.1.0")

    testImplementation("junit:junit:4.13.2")
    testImplementation("org.jetbrains.kotlinx:kotlinx-coroutines-test:1.9.0")
}

// The shared theme kit (icons, fonts, and theme.json for every theme) ships as assets: "vitalos/theme.json", "fonts/…"
android.sourceSets.getByName("main").assets.srcDir(rootDir.parentFile.resolve("Themes"))

// A Play build drops the install-packages permission (Play updates it); see src/play/AndroidManifest.xml
if (System.getenv("TRIAGE_PLAY_BUILD") == "1") {
    android.sourceSets.getByName("release").manifest.srcFile("src/play/AndroidManifest.xml")
}
