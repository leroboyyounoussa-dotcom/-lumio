
"""Configure Android compileSdk 36 et minSdk 24."""
import pathlib
import re

for name in (
    'android/app/build.gradle.kts',
    'android/app/build.gradle'
):
    p = pathlib.Path(name)

    if not p.exists():
        continue

    s = p.read_text(encoding='utf-8')

    if name.endswith('.kts'):
        s, c = re.subn(
            r'(?m)^(\s*compileSdk\s*=\s*).+$',
            r'\g<1>36',
            s,
            count=1
        )
        s, m = re.subn(
            r'(?m)^(\s*minSdk\s*=\s*).+$',
            r'\g<1>24',
            s,
            count=1
        )
    else:
        s, c = re.subn(
            r'(?m)^(\s*compileSdkVersion\s+).+$',
            r'\g<1>36',
            s,
            count=1
        )
        s, m = re.subn(
            r'(?m)^(\s*minSdkVersion\s+).+$',
            r'\g<1>24',
            s,
            count=1
        )

    if c == 0 or m == 0:
        raise SystemExit(f'Configuration Gradle introuvable: {name}')

    p.write_text(s, encoding='utf-8')
    print(f'Configuration réussie: {name}')
