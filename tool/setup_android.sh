#!/usr/bin/env bash
# Genere le dossier android/ (non versionne) puis applique nos reglages.
set -euo pipefail
if [ ! -d android ]; then
  flutter create --project-name lumio --org com.lumio.app --platforms=android .
fi
rm -rf test
python3 tool/patch_manifest.py
python3 tool/patch_gradle.py

# Signature fixe : memes cles a chaque compilation, pour que les mises a jour
# s'installent par-dessus la version precedente (sans desinstaller).
mkdir -p "$HOME/.android"
cp tool/lumio-debug.keystore "$HOME/.android/debug.keystore"

# Compile tous les plugins avec Android API 36 minimum
mkdir -p "$HOME/.gradle/init.d"
cat > "$HOME/.gradle/init.d/force-compile-sdk.gradle" <<'GRADLE'
allprojects { proj ->
    proj.afterEvaluate {
        if (proj.hasProperty('android')) {
            try {
                def cur = proj.android.compileSdkVersion?.toString() ?: ''
                def digits = cur.replaceAll('[^0-9]', '')
                def num = digits ? digits.toInteger() : 0
                if (num < 36) {
                    proj.android.compileSdkVersion(36)
                    println "compileSdk -> 36 pour ${proj.name}"
                }
            } catch (Throwable t) {
                println "compileSdk inchange pour ${proj.name}: ${t.message}"
            }
        }
    }
}
GRADLE
