import os
import re

# 1. Patch AndroidManifest.xml (permissions, label, networkSecurityConfig, AppWidget receiver, FileProvider)
p = 'android/app/src/main/AndroidManifest.xml'
s = open(p, encoding='utf-8').read()
if 'android.permission.INTERNET' not in s:
    s = s.replace('<application', '<uses-permission android:name="android.permission.INTERNET"/>\n    <application', 1)
if 'android.permission.REQUEST_INSTALL_PACKAGES' not in s:
    s = s.replace('<application', '<uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES"/>\n    <application', 1)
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
if 'androidx.core.content.FileProvider' not in s:
    provider = """        <provider
            android:name="androidx.core.content.FileProvider"
            android:authorities="${applicationId}.fileprovider"
            android:exported="false"
            android:grantUriPermissions="true">
            <meta-data
                android:name="android.support.FILE_PROVIDER_PATHS"
                android:resource="@xml/file_paths" />
        </provider>
    </application>"""
    s = s.replace('</application>', provider, 1)
open(p, 'w', encoding='utf-8').write(s)

has_release_key = os.path.exists('android/key.properties')

# 2. Patch build.gradle.kts for pure arm64-v8a + R8 + jniLibs ZIP compression + persistent release signing
kts = 'android/app/build.gradle.kts'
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
    if has_release_key and 'create("release")' not in g:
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
        if '    buildTypes {' not in g:
            raise RuntimeError('Could not find buildTypes block in build.gradle.kts')
        g = g.replace('    buildTypes {', signing_block, 1)
        g = re.sub(
            r'signingConfig\s*=\s*signingConfigs\.getByName\("debug"\)',
            'signingConfig = signingConfigs.getByName("release")',
            g,
        )
    if has_release_key:
        if 'create("release")' not in g or 'signingConfigs.getByName("release")' not in g:
            raise RuntimeError('Release signing config was NOT applied to build.gradle.kts!')
        if 'signingConfigs.getByName("debug")' in g:
            raise RuntimeError('Debug signingConfig still present in build.gradle.kts!')
    if 'isMinifyEnabled' not in g:
        g = re.sub(
            r'(release\s*\{)',
            r'\1\n            isMinifyEnabled = true\n            isShrinkResources = true',
            g,
            count=1,
        )
    open(kts, 'w', encoding='utf-8').write(g)
    print(f'PATCHED_KTS (release_key={has_release_key})')
else:
    raise RuntimeError('Unexpected missing android/app/build.gradle.kts')
