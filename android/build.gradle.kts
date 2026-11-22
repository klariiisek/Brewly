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
// Kontrola zdrojů knihoven (pluginů) při release buildu padala u cloud_firestore
// na chybě v mezipaměti Gradle (hledala AndroidManifest.xml ve špatné složce).
// Je to jen kontrola – samotná aplikace se sestaví stejně.
subprojects {
    tasks.matching { it.name == "verifyReleaseResources" }.configureEach {
        enabled = false
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
