"""Reglages Gradle : minSdk 24 (audio/appels) et regles R8 pour WebRTC (version release)."""
import pathlib
import re

RULES = """-keep class org.webrtc.** { *; }
-keep class com.cloudwebrtc.webrtc.** { *; }
-keep class io.livekit.** { *; }
-dontwarn org.webrtc.**
-dontwarn org.chromium.build.BuildHooksAndroid
"""

rules_file = pathlib.Path('android/app/proguard-rules.pro')
if rules_file.parent.exists():
    rules_file.write_text(RULES, encoding='utf-8')
    print('proguard-rules.pro ecrit')

for name in ('android/app/build.gradle.kts', 'android/app/build.gradle'):
    p = pathlib.Path(name)
    if not p.exists():
        continue
    s = p.read_text(encoding='utf-8')
    orig = s
    if name.endswith('.kts'):
        s = re.sub(r'minSdk\s*=\s*flutter\.minSdkVersion', 'minSdk = 24', s)
        s = re.sub(
            r'(sourceCompatibility\s*=\s*)[^\n]+',
            r'\1JavaVersion.VERSION_17',
            s)
        s = re.sub(
            r'(targetCompatibility\s*=\s*)[^\n]+',
            r'\1JavaVersion.VERSION_17',
            s)
        s = re.sub(
            r'(jvmTarget\s*=\s*)[^\n]+',
            r'\1JavaVersion.VERSION_17.toString()',
            s)
        if 'compileOptions {' not in s:
            s = re.sub(
                r'(android\s*\{)',
                r'\1\n    compileOptions {\n        sourceCompatibility = JavaVersion.VERSION_17\n        targetCompatibility = JavaVersion.VERSION_17\n    }',
                s, count=1)
        if 'proguard-rules.pro' not in s:
            s = re.sub(
                r'(signingConfig\s*=\s*signingConfigs\.getByName\("debug"\))',
                r'\1\n            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")',
                s, count=1)
    else:
        s = re.sub(r'minSdkVersion\s+flutter\.minSdkVersion', 'minSdkVersion 24', s)
        s = re.sub(
            r'(sourceCompatibility\s*(?:=|\b)\s*)[^\n]+',
            r'\1JavaVersion.VERSION_17',
            s)
        s = re.sub(
            r'(targetCompatibility\s*(?:=|\b)\s*)[^\n]+',
            r'\1JavaVersion.VERSION_17',
            s)
        s = re.sub(
            r'(jvmTarget\s*(?:=|\b)\s*)[^\n]+',
            r"\1'17'",
            s)
        if 'compileOptions {' not in s:
            s = re.sub(
                r'(android\s*\{)',
                r'\1\n    compileOptions {\n        sourceCompatibility JavaVersion.VERSION_17\n        targetCompatibility JavaVersion.VERSION_17\n    }',
                s, count=1)
        if 'proguard-rules.pro' not in s:
            s = re.sub(
                r'(signingConfig\s+signingConfigs\.debug)',
                r"\1\n            proguardFiles getDefaultProguardFile('proguard-android-optimize.txt'), 'proguard-rules.pro'",
                s, count=1)
    if s != orig:
        p.write_text(s, encoding='utf-8')
        print('Gradle modifie :', name)
