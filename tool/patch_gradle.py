
"""Fixe compileSdk a 36 et minSdk a 24."""
import pathlib
import re

for name in ('android/app/build.gradle.kts', 'android/app/build.gradle'):
    p = pathlib.Path(name)
    if not p.exists():
        continue

    s = p.read_text(encoding='utf-8')

    if name.endswith('.kts'):
        s = re.sub(
            r'compileSdk\s*=\s*flutter\.compileSdkVersion',
            'compileSdk = 36',
            s
        )
        s = re.sub(
            r'minSdk\s*=\s*flutter\.minSdkVersion',
            'minSdk = 24',
            s
        )
    else:
        s = re.sub(
            r'compileSdkVersion\s+flutter\.compileSdkVersion',
            'compileSdkVersion 36',
            s
        )
        s = re.sub(
            r'minSdkVersion\s+flutter\.minSdkVersion',
            'minSdkVersion 24',
            s
        )

    p.write_text(s, encoding='utf-8')
    print('Gradle configure:', name)
