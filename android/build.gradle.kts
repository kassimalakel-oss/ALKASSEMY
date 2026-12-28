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
 * AGP 9 no longer applies Kotlin to third-party Flutter plugins consistently.
 * file_picker 11.0.3 skips its own Kotlin Gradle Plugin when AGP 9 is detected,
 * even though this app deliberately keeps android.builtInKotlin=false.
 * Apply KGP directly to that subproject (before its evaluation), and force
 * bytecode compatibility with the app's Java 17 target.
 *
 * Android library plugins also compile against API 36; otherwise mobile_scanner
 * remains at its template default (33) and fails AndroidX AAR metadata checks.
 */
subprojects {
    if (name == "file_picker") {
        pluginManager.apply("org.jetbrains.kotlin.android")
        tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompile>().configureEach {
            compilerOptions {
                jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
            }
        }
    }

    pluginManager.withPlugin("com.android.library") {
        extensions.configure<com.android.build.gradle.LibraryExtension> {
            compileSdk = 36
        }
    }
}
