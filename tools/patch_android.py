"""Patch the freshly generated Android project so audio playback, music access and ads work."""
import pathlib
import re

root = pathlib.Path("android")

# ---- AndroidManifest.xml ----
manifest = root / "app/src/main/AndroidManifest.xml"
text = manifest.read_text(encoding="utf-8")

permissions = """    <uses-permission android:name="android.permission.READ_MEDIA_AUDIO"/>
    <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="32"/>
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.WAKE_LOCK"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK"/>
"""

app_children = """
        <meta-data android:name="com.google.android.gms.ads.APPLICATION_ID"
                   android:value="ca-app-pub-3940256099942544~3347511713"/>
        <service android:name="com.ryanheise.audioservice.AudioService"
                 android:foregroundServiceType="mediaPlayback"
                 android:exported="true">
            <intent-filter>
                <action android:name="android.media.browse.MediaBrowserService"/>
            </intent-filter>
        </service>
        <receiver android:name="com.ryanheise.audioservice.MediaButtonReceiver"
                  android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MEDIA_BUTTON"/>
            </intent-filter>
        </receiver>
"""

if "READ_MEDIA_AUDIO" not in text:
    text = text.replace("<application", permissions + "    <application", 1)
    text = re.sub(r"(<application[^>]*>)", lambda m: m.group(1) + app_children, text, count=1)
manifest.write_text(text, encoding="utf-8")

# ---- MainActivity -> AudioServiceActivity ----
for f in root.glob("app/src/main/**/MainActivity.*"):
    src = f.read_text(encoding="utf-8")
    pkg = re.search(r"^package\s+([\w.]+)", src, re.M).group(1)
    if f.suffix == ".kt":
        f.write_text(
            f"package {pkg}\n\n"
            "import com.ryanheise.audioservice.AudioServiceActivity\n\n"
            "class MainActivity : AudioServiceActivity()\n",
            encoding="utf-8",
        )
    elif f.suffix == ".java":
        f.write_text(
            f"package {pkg};\n\n"
            "import com.ryanheise.audioservice.AudioServiceActivity;\n\n"
            "public class MainActivity extends AudioServiceActivity {}\n",
            encoding="utf-8",
        )

# ---- minSdk ----
for name in ("build.gradle.kts", "build.gradle"):
    g = root / "app" / name
    if g.exists():
        s = g.read_text(encoding="utf-8")
        s = re.sub(r"minSdk(?:Version)?\s*=?\s*flutter\.minSdkVersion", "minSdk = 23", s)
        g.write_text(s, encoding="utf-8")

# ---- Old plugins without a namespace (AGP 8 requires one) ----
import os
import subprocess

subprocess.run(["flutter", "pub", "get"], check=True)
cache = pathlib.Path(os.environ.get("PUB_CACHE", str(pathlib.Path.home() / ".pub-cache")))
for name in ("build.gradle", "build.gradle.kts"):
    for g in cache.glob(f"hosted/pub.dev/*/android/{name}"):
        s = g.read_text(encoding="utf-8")
        if re.search(r"^\s*namespace\b", s, re.M):
            continue
        mf = g.parent / "src/main/AndroidManifest.xml"
        if not mf.exists():
            continue
        m = re.search(r'package\s*=\s*"([^"]+)"', mf.read_text(encoding="utf-8"))
        if not m:
            continue
        line = f'namespace = "{m.group(1)}"' if name.endswith(".kts") else f'namespace "{m.group(1)}"'
        s2, n = re.subn(r"(\n\s*android\s*\{)", lambda x: x.group(1) + "\n    " + line, s, count=1)
        if n:
            g.write_text(s2, encoding="utf-8")
            print("namespace added:", g)

print("Android project patched.")
# ---- Match Java and Kotlin JVM targets for on_audio_query ----
for name in ("build.gradle", "build.gradle.kts"):
    for g in cache.glob(f"hosted/pub.dev/on_audio_query*/android/{name}"):
        s = g.read_text(encoding="utf-8")
        s = re.sub(r"JavaVersion\.VERSION_\w+", "JavaVersion.VERSION_17", s)
        s = re.sub(r"jvmTarget\s*=\s*['\"][^'\"]+['\"]", "jvmTarget = '17'", s)
        g.write_text(s, encoding="utf-8")
        print("jvm target set to 17:", g)

# ---- Let a Java/Kotlin JVM target mismatch in old plugins pass as a warning ----
gp = root / "gradle.properties"
with gp.open("a", encoding="utf-8") as f:
    f.write("\nkotlin.jvm.target.validation.mode=warning\n")
print("gradle.properties updated")
# ---- on_audio_query was built for Android 33; its dependencies need 34 or newer ----
for name in ("build.gradle", "build.gradle.kts"):
    for g in cache.glob(f"hosted/pub.dev/on_audio_query*/android/{name}"):
        s = g.read_text(encoding="utf-8")
        new = "compileSdk = 36" if name.endswith(".kts") else "compileSdkVersion 36"
        s2, n = re.subn(r"compileSdk(?:Version)?\s*=?\s*\d+", new, s)
        if not n:
            s2, n = re.subn(r"(\n\s*android\s*\{)", lambda x: x.group(1) + "\n    " + new, s, count=1)
        g.write_text(s2, encoding="utf-8")
        print("compileSdk raised to 36:", g)
# ---- Skip the Android lint check on release builds (it crashes on this old plugin set) ----
for name in ("build.gradle.kts", "build.gradle"):
    g = root / "app" / name
    if g.exists():
        s = g.read_text(encoding="utf-8")
        block = "\n    lint {\n        checkReleaseBuilds = false\n        abortOnError = false\n    }"
        s2, n = re.subn(r"(\n\s*android\s*\{)", lambda x: x.group(1) + block, s, count=1)
        if n:
            g.write_text(s2, encoding="utf-8")
            print("lint disabled for release in", g)
