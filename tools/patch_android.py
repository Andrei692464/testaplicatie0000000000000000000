import os, re, sys

app = os.path.join("android", "app")

# ---------- AndroidManifest ----------
mf = os.path.join(app, "src", "main", "AndroidManifest.xml")
s = open(mf, encoding="utf-8").read()

perms = """    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
    <uses-permission android:name="android.permission.VIBRATE"/>
"""
receivers = """        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.QUICKBOOT_POWERON" />
                <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>
            </intent-filter>
        </receiver>
"""
if "POST_NOTIFICATIONS" not in s:
    s = s.replace("<application", perms + "    <application", 1)
    s = s.replace("</application>", receivers + "    </application>", 1)
s = re.sub(r'android:label="[^"]*"', 'android:label="Obiceiuri"', s, count=1)
open(mf, "w", encoding="utf-8").write(s)

# ---------- build.gradle(.kts): core library desugaring ----------
kts = os.path.join(app, "build.gradle.kts")
groovy = os.path.join(app, "build.gradle")

if os.path.exists(kts):
    g = open(kts, encoding="utf-8").read()
    if "isCoreLibraryDesugaringEnabled" not in g:
        g = g.replace("compileOptions {", "compileOptions {\n        isCoreLibraryDesugaringEnabled = true", 1)
        g += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
    open(kts, "w", encoding="utf-8").write(g)
elif os.path.exists(groovy):
    g = open(groovy, encoding="utf-8").read()
    if "coreLibraryDesugaringEnabled" not in g:
        g = g.replace("compileOptions {", "compileOptions {\n        coreLibraryDesugaringEnabled true", 1)
        g += "\ndependencies {\n    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'\n}\n"
    open(groovy, "w", encoding="utf-8").write(g)
else:
    sys.exit("Nu am gasit build.gradle(.kts) in android/app")

print("Patch Android OK")
