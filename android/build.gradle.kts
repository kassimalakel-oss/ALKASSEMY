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
        extensions.configure<com.android.build.api.variant.LibraryAndroidComponentsExtension> {
            finalizeDsl { libraryExtension ->
                libraryExtension.compileSdk = 36
            }
        }
    }
}
