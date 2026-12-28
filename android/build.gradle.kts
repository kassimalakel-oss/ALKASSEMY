allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory = rootProject.layout.buildDirectory.dir("../../build").get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

/*
 * Keep every Android subproject's Kotlin compiler target aligned with the
 * app's Java 17 bytecode target. This includes Flutter plugins that apply
 * Kotlin Gradle Plugin independently (for example file_picker on AGP 9).
 * The CI JDK may be 21; that is the toolchain runtime, not the bytecode target.
 */
subprojects {
    pluginManager.withPlugin("org.jetbrains.kotlin.android") {
        tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompile>().configureEach {
            compilerOptions {
                jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
            }
        }
    }
}

/*
 * AGP 9 / Flutter plugin compatibility:
 * Some Flutter Android libraries (notably mobile_scanner) assign compileSdk
 * in their own build script. Configure the Android library extension when
 * its plugin is applied; do not register afterEvaluate callbacks, because
 * the plugin may already have completed project evaluation.
 */
subprojects {
    pluginManager.withPlugin("com.android.library") {
        // file_picker 11.0.3 skips applying Kotlin Gradle Plugin on AGP 9,
        // even when android.builtInKotlin=false. Its Android implementation
        // is Kotlin, so explicitly apply KGP to compile FilePickerPlugin.
        if (project.name == "file_picker") {
            pluginManager.apply("org.jetbrains.kotlin.android")
        }

        // Some Flutter plugins assign compileSdk = 33 in their own build
        // scripts. finalizeDsl runs after their DSL configuration but before
        // AGP reads/finalizes compileSdk for variant and AAR metadata tasks.
        // Align Java bytecode with the Kotlin JVM 17 target for every Android
        // library, including plugins such as flutter_tts (previously Java 11).
        extensions.configure<com.android.build.api.variant.LibraryAndroidComponentsExtension> {
            finalizeDsl { libraryExtension ->
                libraryExtension.compileSdk = 36
                libraryExtension.compileOptions.sourceCompatibility = JavaVersion.VERSION_17
                libraryExtension.compileOptions.targetCompatibility = JavaVersion.VERSION_17
            }
        }
    }
}
