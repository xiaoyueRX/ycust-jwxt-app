import os
import re

# 1. Patch AndroidManifest.xml (permissions, label, networkSecurityConfig, AppWidget receiver)
p = 'android/app/src/main/AndroidManifest.xml'
s = open(p, encoding='utf-8').read()
if 'android.permission.INTERNET' not in s:
    s = s.replace('<application', '<uses-permission android:name="android.permission.INTERNET"/>\n    <application', 1)
s = s.replace('android:label="ycust_jwxt_app"', 'android:label="银科教务"')
if 'networkSecurityConfig' not in s:
    s = s.replace('<application', '<application\n        android:networkSecurityConfig="@xml/network_security_config"', 1)
if 'TodayScheduleWidgetProvider' not in s:
    receiver = """        <receiver
            android:name=".TodayScheduleWidgetProvider"
            android:label="银科教务 · 今日课表"
            android:exported="true">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE" />
            </intent-filter>
            <meta-data
                android:name="android.appwidget.provider"
                android:resource="@xml/widget_today_schedule_info" />
        </receiver>
    </application>"""
    s = s.replace('</application>', receiver, 1)
open(p, 'w', encoding='utf-8').write(s)

has_release_key = os.path.exists('android/key.properties')

# 2. Patch build.gradle.kts (or build.gradle) for pure arm64-v8a + R8 + jniLibs ZIP compression + persistent release signing
kts = 'android/app/build.gradle.kts'
groovy = 'android/app/build.gradle'
if os.path.exists(kts):
    g = open(kts, encoding='utf-8').read()
    if has_release_key and 'import java.util.Properties' not in g:
        g = 'import java.util.Properties\nimport java.io.FileInputStream\n' + g
    if 'abiFilters' not in g:
        g = re.sub(
            r'(defaultConfig\s*\{)',
            r'\1\n        ndk {\n            abiFilters += listOf("arm64-v8a")\n        }',
            g,
            count=1,
        )
    if 'useLegacyPackaging' not in g:
        g = g.replace(
            'buildTypes {',
            'packaging {\n        jniLibs {\n            useLegacyPackaging = true\n        }\n    }\n\n    buildTypes {',
            1,
        )
    if has_release_key and 'signingConfigs' not in g:
        signing_block = """    signingConfigs {
        create("release") {
            val props = Properties()
            props.load(FileInputStream(rootProject.file("key.properties")))
            storeFile = file(props.getProperty("storeFile"))
            storePassword = props.getProperty("storePassword")
            keyAlias = props.getProperty("keyAlias")
            keyPassword = props.getProperty("keyPassword")
        }
    }

    buildTypes {"""
        g = g.replace('    buildTypes {', signing_block, 1)
        g = g.replace('signingConfig = signingConfigs.getByName("debug")', 'signingConfig = signingConfigs.getByName("release")')
    if 'isMinifyEnabled' not in g:
        g = re.sub(
            r'(release\s*\{)',
            r'\1\n            isMinifyEnabled = true\n            isShrinkResources = true',
            g,
            count=1,
        )
    open(kts, 'w', encoding='utf-8').write(g)
    print(f'PATCHED_KTS (release_key={has_release_key})')
elif os.path.exists(groovy):
    g = open(groovy, encoding='utf-8').read()
    if 'abiFilters' not in g:
        g = re.sub(
            r'(defaultConfig\s*\{)',
            r'\1\n        ndk {\n            abiFilters "arm64-v8a"\n        }',
            g,
            count=1,
        )
    if 'useLegacyPackaging' not in g:
        g = g.replace(
            'buildTypes {',
            'packagingOptions {\n        jniLibs {\n            useLegacyPackaging true\n        }\n    }\n\n    buildTypes {',
            1,
        )
    if 'minifyEnabled' not in g:
        g = re.sub(
            r'(release\s*\{)',
            r'\1\n            minifyEnabled true\n            shrinkResources true',
            g,
            count=1,
        )
    open(groovy, 'w', encoding='utf-8').write(g)
    print('PATCHED_GROOVY')
