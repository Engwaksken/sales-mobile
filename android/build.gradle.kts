allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()

rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}

subprojects {
    project.evaluationDependsOn(":app")
}

// Release builds run Android lint ("lintVital") over every plugin too. Under
// AGP 9.3.1 lint itself crashes on image_picker_android (NoSuchMethodError in
// JavaDocParser), failing `flutter build apk --release`. Plugins are third-party
// code we don't change, so skip their release lint; the app's own still runs.
// Remove once a newer AGP or image_picker_android builds cleanly without it.
subprojects {
    if (project.name != "app") {
        tasks.matching { it.name.startsWith("lintVital") }.configureEach {
            enabled = false
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
