"""Ajoute les permissions Android et le nom de l'application."""
import pathlib
import re

p = pathlib.Path('android/app/src/main/AndroidManifest.xml')
s = p.read_text(encoding='utf-8')
perms = [
    'android.permission.INTERNET',
    'android.permission.CAMERA',
    'android.permission.RECORD_AUDIO',
    'android.permission.MODIFY_AUDIO_SETTINGS',
    'android.permission.BLUETOOTH',
    'android.permission.BLUETOOTH_CONNECT',
    'android.permission.ACCESS_NETWORK_STATE',
    'android.permission.CHANGE_NETWORK_STATE',
    'android.permission.POST_NOTIFICATIONS',
    'android.permission.READ_MEDIA_IMAGES',
    'android.permission.READ_MEDIA_VIDEO',
    'android.permission.VIBRATE',
]
add = ''
for perm in perms:
    if perm not in s:
        add += f'    <uses-permission android:name="{perm}"/>\n'
if add and '<application' in s:
    s = s.replace('<application', add + '    <application', 1)
s = re.sub(r'android:label="[^"]*"', 'android:label="Lumio"', s, count=1)
p.write_text(s, encoding='utf-8')
print('Manifest patched')
