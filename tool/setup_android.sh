
#!/usr/bin/env bash
# Genere le dossier android/ (non versionne) puis applique nos reglages.
set -euo pipefail

if [ ! -d android ]; then
  flutter create --project-name lumio --org com.lumio.app --platforms=android .
fi

rm -rf test
python3 tool/patch_manifest.py
python3 tool/patch_gradle.py

# Signature fixe : memes cles a chaque compilation.
mkdir -p "$HOME/.android"
cp tool/lumio-debug.keystore "$HOME/.android/debug.keystore"

# Compile tous les plugins avec Android API 36 minimum.
mkdir -p "$HOME/.gradle/init.d"

cat > "$HOME/.gradle/init.d/force-compile-sdk.gradle" <<'GRADLE'
allprojects { proj ->
    try {
        proj.repositories {
            maven {
                url 'https://jitpack.io'
                content { includeGroupByRegex 'com\\.github\\..*' }
            }
        }
    } catch (Throwable t) {
        println "jitpack non ajoute pour ${proj.name}: ${t.message}"
    }

    proj.afterEvaluate {
        if (proj.hasProperty('android')) {
            try {
                // Anciens plugins sans namespace : lecture du manifeste XML.
                def ns = proj.android.hasProperty('namespace') ? proj.android.namespace : 'ok'

                if (!ns) {
                    def mf = new File(proj.projectDir, 'src/main/AndroidManifest.xml')
                    if (mf.exists()) {
                        def pkg = javax.xml.parsers.DocumentBuilderFactory.newInstance()
                            .newDocumentBuilder().parse(mf).documentElement.getAttribute('package')

                        if (pkg) {
                            proj.android.namespace = pkg
                            println "namespace -> ${pkg} pour ${proj.name}"
                        }
                    }
                }

                def cur = proj.android.compileSdkVersion?.toString() ?: ''
                def digits = cur.replaceAll('[^0-9]', '')
                def num = digits ? digits.toInteger() : 0

                if (num < 36) {
                    proj.android.compileSdkVersion(36)
                    println "compileSdk -> 36 pour ${proj.name}"
                }

                proj.android.compileOptions {
                    sourceCompatibility JavaVersion.VERSION_17
                    targetCompatibility JavaVersion.VERSION_17
                }
                println "jvmTarget -> 17 pour ${proj.name}"
            } catch (Throwable t) {
                println "reglages Android inchanges pour ${proj.name}: ${t.message}"
            }
        }

                        // Aligner les options Android Java et Kotlin sur JVM 17.
        if (proj.hasProperty('android')) {
            proj.android.compileOptions {
                sourceCompatibility JavaVersion.VERSION_17
                targetCompatibility JavaVersion.VERSION_17
            }
        }

        proj.tasks.withType(
            org.gradle.api.tasks.compile.JavaCompile
        ).configureEach { task ->
            task.sourceCompatibility = '17'
            task.targetCompatibility = '17'
        }

        proj.tasks.matching {
            it.name.startsWith('compile') &&
            it.name.endsWith('Kotlin')
        }.configureEach { task ->
            task.kotlinOptions.jvmTarget = '17'
        }
    }
}
GRADLE
