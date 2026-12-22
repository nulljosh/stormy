plugins {
    kotlin("multiplatform") version "2.2.20"
}

repositories { mavenCentral() }

kotlin {
    jvm()
    listOf(iosArm64(), iosSimulatorArm64(), macosArm64()).forEach {
        it.binaries.framework { baseName = "StormyShared" }
    }
    sourceSets {
        commonTest.dependencies { implementation(kotlin("test")) }
    }
}
