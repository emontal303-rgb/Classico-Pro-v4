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
subprojects {
    if (project.name != "app") {
        val applySdkFloor = {
            val androidExt = project.extensions.findByName("android")
            if (androidExt != null) {
                val setCompileSdk = androidExt.javaClass.methods.firstOrNull {
                    (it.name == "setCompileSdk" || it.name == "compileSdkVersion") &&
                        it.parameterCount == 1 &&
                        (it.parameterTypes[0] == Int::class.javaPrimitiveType ||
                            it.parameterTypes[0] == Int::class.javaObjectType)
                }
                val getCompileSdk = androidExt.javaClass.methods.firstOrNull {
                    it.name == "getCompileSdkVersion" && it.parameterCount == 0
                }
                val currentSdk = (getCompileSdk?.invoke(androidExt) as? String)
                    ?.removePrefix("android-")
                    ?.toIntOrNull()
                if (currentSdk == null || currentSdk < 36) {
                    setCompileSdk?.invoke(androidExt, 36)
                }
            }
        }
        if (project.state.executed) {
            applySdkFloor()
        } else {
            project.afterEvaluate { applySdkFloor() }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
