"""Fixe minSdk a 24 (requis par le plugin d'enregistrement audio)."""
import pathlib
import re

for name in ('android/app/build.gradle.kts', 'android/app/build.gradle'):
    p = pathlib.Path(name)
    if not p.exists():
        continue
    s = p.read_text(encoding='utf-8')
    if name.endswith('.kts'):
        s2 = re.sub(r'minSdk\s*=\s*flutter\.minSdkVersion', 'minSdk = 24', s)
    else:
        s2 = re.sub(r'minSdkVersion\s+flutter\.minSdkVersion', 'minSdkVersion 24', s)
    if s2 != s:
        p.write_text(s2, encoding='utf-8')
        print('minSdk fixe a 24 dans', name)
