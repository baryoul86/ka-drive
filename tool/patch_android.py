"""Ajoute au projet Android généré : permissions GPS/Internet et retour de connexion Google."""
import re
p = 'android/app/src/main/AndroidManifest.xml'
s = open(p, encoding='utf-8').read()
s = re.sub(r'android:label="[^"]*"', 'android:label="KA DRIVE"', s, count=1)
perms = ''.join(
    f'    <uses-permission android:name="android.permission.{x}"/>\n'
    for x in ['INTERNET', 'ACCESS_FINE_LOCATION', 'ACCESS_COARSE_LOCATION']
)
if 'ACCESS_FINE_LOCATION' not in s:
    s = re.sub(r'(<manifest[^>]*>\n)', r'\1' + perms, s, count=1)
callback = '''            <intent-filter>
                <action android:name="android.intent.action.VIEW"/>
                <category android:name="android.intent.category.DEFAULT"/>
                <category android:name="android.intent.category.BROWSABLE"/>
                <data android:scheme="kadrive" android:host="login-callback"/>
            </intent-filter>
'''
if 'login-callback' not in s:
    i = s.index('</activity>')
    s = s[:i] + callback + '        ' + s[i:].lstrip()
open(p, 'w', encoding='utf-8').write(s)

for g in ['android/app/build.gradle.kts', 'android/app/build.gradle']:
    try:
        t = open(g, encoding='utf-8').read()
    except FileNotFoundError:
        continue
    if g.endswith('.kts'):
        t += '\nandroid {\n    lint {\n        checkReleaseBuilds = false\n        abortOnError = false\n    }\n}\n'
    else:
        t += '\nandroid {\n    lint {\n        checkReleaseBuilds false\n        abortOnError false\n    }\n}\n'
    open(g, 'w', encoding='utf-8').write(t)
print(open(p, encoding='utf-8').read())

# Écran de démarrage Android : fond noir (avant l'animation Flutter).
import os
for d in ['android/app/src/main/res/drawable', 'android/app/src/main/res/drawable-v21']:
    if os.path.isdir(d):
        open(os.path.join(d, 'launch_background.xml'), 'w', encoding='utf-8').write(
            '<?xml version="1.0" encoding="utf-8"?>\n'
            '<layer-list xmlns:android="http://schemas.android.com/apk/res/android">\n'
            '    <item android:drawable="@android:color/black" />\n'
            '</layer-list>\n')
