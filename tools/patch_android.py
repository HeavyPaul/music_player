"""Patch the freshly generated Android project so the music app builds and runs."""
import os
import pathlib
import re
import shutil
import subprocess
import sys

# 手機桌面上顯示的 App 名稱（太長會被桌面截斷，所以用短名字）。
# 改名時，lib/theme.dart 裡的 kAppName 也要一起改。
APP_NAME = "SoundLife"

HERE = pathlib.Path(__file__).resolve().parent
root = pathlib.Path("android")

# 這一版有沒有「影片」功能？看 pubspec.yaml 有沒有 video_player。
# 精簡版（lite）沒有它，就不放任何影片相關的原生程式。
_pubspec = pathlib.Path("pubspec.yaml").read_text(encoding="utf-8")
VIDEO = re.search(r"^\s*video_player\s*:", _pubspec, re.M) is not None
print("video feature:", "ON" if VIDEO else "off (lite build)")

# 這一版有沒有「等化器／刪除歌曲／分享」這些原生功能？看 lib/config.dart 的 kNativeEnabled。
# 精簡版（lite）會把它設成 false，就不放任何自己寫的原生程式。
_config_file = pathlib.Path("lib/config.dart")
_config = _config_file.read_text(encoding="utf-8") if _config_file.exists() else ""
TOOLS = re.search(r"const\s+bool\s+kNativeEnabled\s*=\s*true\s*;", _config) is not None
print("native tools (equalizer / trash / share):", "ON" if TOOLS else "off")

# ---- AndroidManifest.xml: music permissions and the audio service ----
manifest = root / "app/src/main/AndroidManifest.xml"
text = manifest.read_text(encoding="utf-8")

# (權限名稱, 額外屬性)。每一個都單獨檢查，已經有的就不重複加。
WANTED_PERMISSIONS = [
    ("INTERNET", ""),  # 上網找歌詞
    ("ACCESS_NETWORK_STATE", ""),
    ("READ_MEDIA_AUDIO", ""),
    ("READ_EXTERNAL_STORAGE", ' android:maxSdkVersion="32"'),
    ("WAKE_LOCK", ""),
    ("FOREGROUND_SERVICE", ""),
    ("FOREGROUND_SERVICE_MEDIA_PLAYBACK", ""),
]
if VIDEO:
    WANTED_PERMISSIONS.append(("READ_MEDIA_VIDEO", ""))
    # Android 14+: "Select photos and videos" (partial access). Without this line the app cannot tell a partial grant
    # from a full one, so the "some videos are hidden" banner could never appear.
    WANTED_PERMISSIONS.append(("READ_MEDIA_VISUAL_USER_SELECTED", ""))
if TOOLS:
    # 等化器／重低音要用（一般權限，安裝時自動給，不會跳出詢問）。
    WANTED_PERMISSIONS.append(("MODIFY_AUDIO_SETTINGS", ""))
    # 鬧鐘（準時響、開機後重排、鎖定畫面時顯示）和錄音。
    # 準時鬧鐘：新版 Android 連 setAlarmClock 也要這個權限，沒有的話會被拒絕，鬧鐘就遲到、還只響系統音。
    # USE_EXACT_ALARM（Android 13+）安裝時自動給，不能被關掉，專給鬧鐘類 App；
    # SCHEDULE_EXACT_ALARM 只給 Android 12 用。
    WANTED_PERMISSIONS.append(("USE_EXACT_ALARM", ""))
    # 合併、剪影片、存片段時，背景工作用的前景服務（Android 14 起要宣告類型）。
    WANTED_PERMISSIONS.append(("FOREGROUND_SERVICE_DATA_SYNC", ""))
    WANTED_PERMISSIONS.append(("SCHEDULE_EXACT_ALARM", ' android:maxSdkVersion="32"'))
    for _p in ("RECORD_AUDIO", "POST_NOTIFICATIONS",
               "USE_FULL_SCREEN_INTENT", "RECEIVE_BOOT_COMPLETED", "VIBRATE", "WRITE_SETTINGS"):
        WANTED_PERMISSIONS.append((_p, ""))

permissions = ""
for _name, _extra in WANTED_PERMISSIONS:
    if f'android.permission.{_name}"' not in text:
        permissions += f'    <uses-permission android:name="android.permission.{_name}"{_extra}/>\n'

app_children = """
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

if permissions:
    text = text.replace("<application", permissions + "    <application", 1)
# Lets the app find the phone's speech recognizer (recording to text).
if "android.speech.RecognitionService" not in text:
    q = '<intent><action android:name="android.speech.RecognitionService"/></intent>'
    if "</queries>" in text:
        text = text.replace("</queries>", "    " + q + "\n    </queries>", 1)
    else:
        text = text.replace("<application", "<queries>\n        " + q + "\n    </queries>\n    <application", 1)
if "com.ryanheise.audioservice.AudioService" not in text:
    text = re.sub(r"(<application[^>]*>)", lambda m: m.group(1) + app_children, text, count=1)

# App name shown under the icon on the home screen (first android:label is <application>).
text, n_label = re.subn(r'android:label="[^"]*"', f'android:label="{APP_NAME}"', text, count=1)
print("app label set to", APP_NAME if n_label else "(label not found!)")
# Android's automatic cloud backup would copy our song-id based data onto a different phone,
# where the ids point at other songs. The backup file in Settings is the safe way to move data.
if 'android:allowBackup="false"' not in text:
    text = re.sub(r'\sandroid:allowBackup="[^"]*"', '', text)
    text = re.sub(r"<application\b", '<application android:allowBackup="false"', text, count=1)
# Radio stations and podcast hosts often still use plain http (Android blocks that unless the app says it is fine).
if 'android:usesCleartextTraffic="true"' not in text:
    text = re.sub(r'\sandroid:usesCleartextTraffic="[^"]*"', '', text)
    text = re.sub(r"<application\b", '<application android:usesCleartextTraffic="true"', text, count=1)
manifest.write_text(text, encoding="utf-8")

# ---- MainActivity -> AudioServiceActivity (+ our own native helpers) ----
def _register_lines(kotlin):
    """Lines that go inside configureFlutterEngine (empty when there is nothing to register)."""
    lines = []
    if VIDEO:
        lines.append("MediaChannel.register(flutterEngine, this)" + ("" if kotlin else ";"))
    if TOOLS:
        # A failure here must never stop the app from starting, so it is wrapped.
        if kotlin:
            lines += [
                "try {",
                "    flutterEngine.plugins.add(ToolsChannel(flutterEngine))",
                "} catch (t: Throwable) {",
                '    android.util.Log.w("Soundlight", "tools channel not started", t)',
                "}",
            ]
        else:
            lines += [
                "try {",
                "    flutterEngine.getPlugins().add(new ToolsChannel(flutterEngine));",
                "} catch (Throwable t) {",
                '    android.util.Log.w("Soundlight", "tools channel not started", t);',
                "}",
            ]
    return lines


def _oncreate_kotlin():
    """An alarm starts the app: show it over the lock screen and turn the screen on (Android 8.1+)."""
    if not TOOLS:
        return ""
    return (
        "    override fun onCreate(savedInstanceState: android.os.Bundle?) {\n"
        "        super.onCreate(savedInstanceState)\n"
        "        if (android.os.Build.VERSION.SDK_INT >= 27 &&\n"
        '            intent?.getBooleanExtra("soundlight_alarm", false) == true) {\n'
        "            setShowWhenLocked(true)\n"
        "            setTurnScreenOn(true)\n"
        "        }\n"
        "    }\n\n"
        # The app may already be running when an alarm rings: the alarm then arrives here, not in onCreate.
        "    override fun onNewIntent(intent: android.content.Intent) {\n"
        "        super.onNewIntent(intent)\n"
        "        if (android.os.Build.VERSION.SDK_INT >= 27 &&\n"
        '            intent.getBooleanExtra("soundlight_alarm", false)) {\n'
        "            setShowWhenLocked(true)\n"
        "            setTurnScreenOn(true)\n"
        "        }\n"
        "    }\n\n"
        # Once the screen goes off and no alarm is ringing, stop showing the app over the lock screen.
        "    override fun onStop() {\n"
        "        super.onStop()\n"
        "        if (android.os.Build.VERSION.SDK_INT >= 27 && !AlarmService.isRinging()) {\n"
        "            setShowWhenLocked(false)\n"
        "            setTurnScreenOn(false)\n"
        "        }\n"
        "    }\n\n"
    )


def _oncreate_java():
    if not TOOLS:
        return ""
    return (
        "    @Override\n"
        "    protected void onCreate(android.os.Bundle savedInstanceState) {\n"
        "        super.onCreate(savedInstanceState);\n"
        "        if (android.os.Build.VERSION.SDK_INT >= 27 && getIntent() != null\n"
        '                && getIntent().getBooleanExtra("soundlight_alarm", false)) {\n'
        "            setShowWhenLocked(true);\n"
        "            setTurnScreenOn(true);\n"
        "        }\n"
        "    }\n\n"
        "    @Override\n"
        "    protected void onNewIntent(@NonNull android.content.Intent intent) {\n"
        "        super.onNewIntent(intent);\n"
        "        if (android.os.Build.VERSION.SDK_INT >= 27\n"
        '                && intent.getBooleanExtra("soundlight_alarm", false)) {\n'
        "            setShowWhenLocked(true);\n"
        "            setTurnScreenOn(true);\n"
        "        }\n"
        "    }\n\n"
        "    @Override\n"
        "    protected void onStop() {\n"
        "        super.onStop();\n"
        "        if (android.os.Build.VERSION.SDK_INT >= 27 && !AlarmService.isRinging()) {\n"
        "            setShowWhenLocked(false);\n"
        "            setTurnScreenOn(false);\n"
        "        }\n"
        "    }\n\n"
    )


main_pkg = None
for f in root.glob("app/src/main/**/MainActivity.*"):
    src = f.read_text(encoding="utf-8")
    pkg = re.search(r"^package\s+([\w.]+)", src, re.M).group(1)
    main_pkg = pkg
    if f.suffix == ".kt":
        reg = _register_lines(True)
        if reg:
            body = "".join("        " + ln + "\n" for ln in reg)
            f.write_text(
                f"package {pkg}\n\n"
                "import com.ryanheise.audioservice.AudioServiceActivity\n"
                "import io.flutter.embedding.engine.FlutterEngine\n\n"
                "class MainActivity : AudioServiceActivity() {\n"
                + _oncreate_kotlin() +
                "    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {\n"
                "        super.configureFlutterEngine(flutterEngine)\n"
                + body +
                "    }\n"
                "}\n",
                encoding="utf-8",
            )
        else:
            f.write_text(
                f"package {pkg}\n\n"
                "import com.ryanheise.audioservice.AudioServiceActivity\n\n"
                "class MainActivity : AudioServiceActivity()\n",
                encoding="utf-8",
            )
    elif f.suffix == ".java":
        reg = _register_lines(False)
        if reg:
            body = "".join("        " + ln + "\n" for ln in reg)
            f.write_text(
                f"package {pkg};\n\n"
                "import androidx.annotation.NonNull;\n"
                "import com.ryanheise.audioservice.AudioServiceActivity;\n"
                "import io.flutter.embedding.engine.FlutterEngine;\n\n"
                "public class MainActivity extends AudioServiceActivity {\n"
                + _oncreate_java() +
                "    @Override\n"
                "    public void configureFlutterEngine(@NonNull FlutterEngine flutterEngine) {\n"
                "        super.configureFlutterEngine(flutterEngine);\n"
                + body +
                "    }\n"
                "}\n",
                encoding="utf-8",
            )
        else:
            f.write_text(
                f"package {pkg};\n\n"
                "import com.ryanheise.audioservice.AudioServiceActivity;\n\n"
                "public class MainActivity extends AudioServiceActivity {}\n",
                encoding="utf-8",
            )

if VIDEO or TOOLS:
    if main_pkg is None:
        raise SystemExit("MainActivity not found - cannot install the native helpers")
    java_dir = root / "app/src/main/java" / main_pkg.replace(".", "/")
    java_dir.mkdir(parents=True, exist_ok=True)
    for _flag, _name in ((VIDEO, "MediaChannel"), (TOOLS, "ToolsChannel"),
                         (TOOLS, "AlarmReceiver"), (TOOLS, "BootReceiver"),
                         (TOOLS, "AlarmService"), (TOOLS, "JobService"), (TOOLS, "SoundlightWidget")):
        if not _flag:
            continue
        tmpl = HERE / "android_native" / f"{_name}.java.tmpl"
        (java_dir / f"{_name}.java").write_text(
            tmpl.read_text(encoding="utf-8").replace("__PACKAGE__", main_pkg),
            encoding="utf-8",
        )
        print("native helper installed:", java_dir / f"{_name}.java")

if TOOLS and main_pkg:
    # 鬧鐘用的 receiver 要寫進 AndroidManifest（用完整類別名稱）。
    _m = manifest.read_text(encoding="utf-8")
    if "AlarmReceiver" not in _m:
        # directBootAware: the alarms are set again, and ring, after a restart even before the first unlock
        _recv = (
            f'        <receiver android:name="{main_pkg}.AlarmReceiver" android:exported="false"\n'
            '                  android:directBootAware="true"/>\n'
            f'        <service android:name="{main_pkg}.AlarmService" android:exported="false"\n'
            '                 android:directBootAware="true"\n'
            '                 android:foregroundServiceType="mediaPlayback"/>\n'
            f'        <receiver android:name="{main_pkg}.BootReceiver" android:exported="true"\n'
            '                  android:directBootAware="true">\n'
            '            <intent-filter>\n'
            '                <action android:name="android.intent.action.LOCKED_BOOT_COMPLETED"/>\n'
            '                <action android:name="android.intent.action.BOOT_COMPLETED"/>\n'
            '                <action android:name="android.intent.action.QUICKBOOT_POWERON"/>\n'
            '                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>\n'
            '                <action android:name="android.intent.action.TIMEZONE_CHANGED"/>\n'
            '                <action android:name="android.intent.action.TIME_SET"/>\n'
            '            </intent-filter>\n'
            '        </receiver>\n'
        )
        _m = _m.replace("</application>", _recv + "    </application>", 1)
        manifest.write_text(_m, encoding="utf-8")
        print("alarm receivers added to the manifest")
    _m = manifest.read_text(encoding="utf-8")
    if "JobService" not in _m:
        _m = _m.replace(
            "</application>",
            f'        <service android:name="{main_pkg}.JobService" android:exported="false"\n'
            '                 android:foregroundServiceType="dataSync"/>\n    </application>',
            1,
        )
        manifest.write_text(_m, encoding="utf-8")
        print("job service added to the manifest")
    # 桌面小工具：receiver 要寫進 manifest，版面／背景／設定檔放進 res。
    _m = manifest.read_text(encoding="utf-8")
    if "SoundlightWidget" not in _m:
        _w = (
            f'        <receiver android:name="{main_pkg}.SoundlightWidget" android:exported="true"\n'
            '                  android:label="SoundLife">\n'
            '            <intent-filter>\n'
            '                <action android:name="android.appwidget.action.APPWIDGET_UPDATE"/>\n'
            '            </intent-filter>\n'
            '            <meta-data android:name="android.appwidget.provider"\n'
            '                       android:resource="@xml/soundlight_widget_info"/>\n'
            '        </receiver>\n'
        )
        _m = _m.replace("</application>", _w + "    </application>", 1)
        manifest.write_text(_m, encoding="utf-8")
        print("widget receiver added to the manifest")
    _wres = HERE / "android_res"
    if _wres.is_dir():
        for _sub in ("layout", "drawable", "xml"):
            _src = _wres / _sub
            if _src.is_dir():
                _dst = root / "app/src/main/res" / _sub
                _dst.mkdir(parents=True, exist_ok=True)
                for _f in sorted(_src.glob("*.xml")):
                    shutil.copyfile(_f, _dst / _f.name)
        print("widget resources installed")
    # 內建的早晨鈴聲（自己合成的原創音樂）放進 res/raw，通知可以直接用。
    _tunes = HERE / "alarm_tunes"
    if _tunes.is_dir():
        _raw = root / "app/src/main/res/raw"
        _raw.mkdir(parents=True, exist_ok=True)
        for _f in sorted(_tunes.glob("*.ogg")):
            shutil.copyfile(_f, _raw / _f.name)
        print("alarm tunes installed:", len(list(_tunes.glob("*.ogg"))))

# ---- App icon (own artwork; adaptive icon for Android 8+, plain PNG for older) ----
icons = HERE / "icons"
res = root / "app/src/main/res"
DENSITIES = ("mdpi", "hdpi", "xhdpi", "xxhdpi", "xxxhdpi")
ICON_FILES = (
    "ic_launcher.png",
    "ic_launcher_background.png",
    "ic_launcher_foreground.png",
    "ic_launcher_monochrome.png",
)
missing = [f"{d}/{n}" for d in DENSITIES for n in ICON_FILES if not (icons / d / n).is_file()]
if missing:
    # Never half-install an icon: a missing layer would break the whole build.
    print(f"icon files incomplete ({len(missing)} missing) - keeping the default icon")
else:
    for density in DENSITIES:
        out_dir = res / f"mipmap-{density}"
        out_dir.mkdir(parents=True, exist_ok=True)
        for name in ICON_FILES:
            shutil.copyfile(icons / density / name, out_dir / name)
    v26 = res / "mipmap-anydpi-v26"
    v26.mkdir(parents=True, exist_ok=True)
    (v26 / "ic_launcher.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@mipmap/ic_launcher_background"/>\n'
        '    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>\n'
        '    <monochrome android:drawable="@mipmap/ic_launcher_monochrome"/>\n'
        '</adaptive-icon>\n',
        encoding="utf-8",
    )
    print("launcher icons installed:", len(DENSITIES) * len(ICON_FILES), "png files")

# ---- Fixed test signing key ----
# A fresh CI machine would otherwise create a NEW random debug key on every build,
# and Android refuses to update an app signed with a different key (you would have to
# uninstall first and lose your favourites/playlists). This key is for testing only.
# Google Play releases must use a separate, private upload key.
ks = HERE / "dev.keystore"
if ks.exists():
    targets = [pathlib.Path.home() / ".android" / "debug.keystore"]
    # Android Gradle Plugin looks here first when this variable is set.
    user_home = os.environ.get("ANDROID_USER_HOME")
    if user_home:
        targets.append(pathlib.Path(user_home) / "debug.keystore")
    for dst in targets:
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(ks, dst)
        print("fixed test keystore installed at", dst)

# ---- App module: minSdk, no lint on release, no R8 shrinking ----
for name in ("build.gradle.kts", "build.gradle"):
    g = root / "app" / name
    if not g.exists():
        continue
    s = g.read_text(encoding="utf-8")
    # 影片播放器需要 Android 7.0（API 24）以上。Flutter 預設更高的話就維持預設。
    if name.endswith(".kts"):
        min_line = "minSdk = maxOf(flutter.minSdkVersion, 24)"
    else:
        min_line = "minSdkVersion Math.max(flutter.minSdkVersion, 24)"
    s, n_min = re.subn(r"minSdk(?:Version)?\s*=?\s*flutter\.minSdkVersion", min_line, s)
    print("minSdk line patched:" if n_min else "WARNING: minSdk line not found in", g)

    lint = "\n    lint {\n        checkReleaseBuilds = false\n        abortOnError = false\n    }"
    s, n = re.subn(r"(\n\s*android\s*\{)", lambda x: x.group(1) + lint, s, count=1)
    if n:
        print("lint disabled for release in", g)

    if name.endswith(".kts"):
        shrink = "\n            isMinifyEnabled = false\n            isShrinkResources = false"
    else:
        shrink = "\n            minifyEnabled false\n            shrinkResources false"
    s, n = re.subn(
        r"(buildTypes\s*\{\s*(?:release|getByName\(\"release\"\))\s*\{)",
        lambda x: x.group(1) + shrink,
        s,
        count=1,
    )
    if n:
        print("R8 shrinking disabled in", g)
    g.write_text(s, encoding="utf-8")

# ---- Google Play release build (only when the release workflow sets these variables) ----
# The normal test build never sets them, so it keeps the old package name and the public test key.
#   SOUNDLIGHT_APP_ID                                   final package name (permanent once uploaded to Google Play)
#   SOUNDLIGHT_KEYSTORE                                 path of the private upload key file (.jks)
#   SOUNDLIGHT_KEYSTORE_PASSWORD / SOUNDLIGHT_KEY_ALIAS / SOUNDLIGHT_KEY_PASSWORD
# The package name (applicationId) changes, the internal "namespace" stays, so the generated MainActivity still matches.
STORE_ID = os.environ.get("SOUNDLIGHT_APP_ID", "").strip()
STORE_KS = os.environ.get("SOUNDLIGHT_KEYSTORE", "").strip()
if STORE_ID or STORE_KS:
    problems = []
    if not re.fullmatch(r"[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+", STORE_ID):
        problems.append("SOUNDLIGHT_APP_ID is not a valid package name: %r" % STORE_ID)
    elif STORE_ID.startswith("com.example."):
        problems.append("Google Play does not accept package names that start with com.example")
    if not STORE_KS or not pathlib.Path(STORE_KS).is_file():
        problems.append("the upload key file is missing: %r" % STORE_KS)
    for var in ("SOUNDLIGHT_KEYSTORE_PASSWORD", "SOUNDLIGHT_KEY_ALIAS", "SOUNDLIGHT_KEY_PASSWORD"):
        if not os.environ.get(var):
            problems.append("%s is empty" % var)
    if problems:
        sys.exit("Release build setup problem:\n  " + "\n  ".join(problems))

    KTS_KEYS = """
    signingConfigs {
        create("upload") {
            storeFile = file(System.getenv("SOUNDLIGHT_KEYSTORE"))
            storePassword = System.getenv("SOUNDLIGHT_KEYSTORE_PASSWORD")
            keyAlias = System.getenv("SOUNDLIGHT_KEY_ALIAS")
            keyPassword = System.getenv("SOUNDLIGHT_KEY_PASSWORD")
        }
    }"""
    GROOVY_KEYS = """
    signingConfigs {
        upload {
            storeFile = file(System.getenv("SOUNDLIGHT_KEYSTORE"))
            storePassword = System.getenv("SOUNDLIGHT_KEYSTORE_PASSWORD")
            keyAlias = System.getenv("SOUNDLIGHT_KEY_ALIAS")
            keyPassword = System.getenv("SOUNDLIGHT_KEY_PASSWORD")
        }
    }"""
    patched = False
    for name in ("build.gradle.kts", "build.gradle"):
        g = root / "app" / name
        if not g.exists():
            continue
        kts = name.endswith(".kts")
        s = g.read_text(encoding="utf-8")
        s, n_id = re.subn(r'applicationId\s*=?\s*["\'][^"\']*["\']', f'applicationId = "{STORE_ID}"', s, count=1)
        keys = KTS_KEYS if kts else GROOVY_KEYS
        s, n_keys = re.subn(r"(\n\s*android\s*\{)", lambda x: x.group(1) + keys, s, count=1)
        use = 'signingConfig = signingConfigs.getByName("upload")' if kts else "signingConfig = signingConfigs.upload"
        s, n_sig = re.subn(r'signingConfig\s*=?\s*signingConfigs\.(?:getByName\("debug"\)|debug)', use, s, count=1)
        if not n_sig:
            s, n_sig = re.subn(
                r'(buildTypes\s*\{\s*(?:release|getByName\("release"\))\s*\{)',
                lambda x: x.group(1) + "\n            " + use,
                s,
                count=1,
            )
        if not (n_id and n_keys and n_sig):
            sys.exit("Could not set the package name / upload key in %s (id=%d keys=%d sign=%d)" % (g, n_id, n_keys, n_sig))
        g.write_text(s, encoding="utf-8")
        print("release build: package name", STORE_ID, "and upload-key signing set in", g)
        patched = True
    if not patched:
        sys.exit("No android/app/build.gradle(.kts) found for the release build")

# ---- Old plugins need fixes for the new Android build tools ----
# Download the packages first so their Gradle files exist, then patch them.
subprocess.run(["flutter", "pub", "get"], check=True)
cache = pathlib.Path(os.environ.get("PUB_CACHE", str(pathlib.Path.home() / ".pub-cache")))

for name in ("build.gradle", "build.gradle.kts"):
    # 1) Plugins without a namespace (required by the new Android Gradle Plugin).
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

    # 2) on_audio_query: Java/Kotlin JVM targets, and a newer compileSdk.
    for g in cache.glob(f"hosted/pub.dev/on_audio_query*/android/{name}"):
        s = g.read_text(encoding="utf-8")
        s = re.sub(r"JavaVersion\.VERSION_\w+", "JavaVersion.VERSION_17", s)
        s = re.sub(r"jvmTarget\s*=\s*['\"][^'\"]+['\"]", "jvmTarget = '17'", s)
        sdk = "compileSdk = 36" if name.endswith(".kts") else "compileSdkVersion 36"
        s2, n = re.subn(r"compileSdk(?:Version)?\s*=?\s*\d+", sdk, s)
        if not n:
            s2, n = re.subn(r"(\n\s*android\s*\{)", lambda x: x.group(1) + "\n    " + sdk, s, count=1)
        g.write_text(s2, encoding="utf-8")
        print("on_audio_query patched:", g)

# ---- Let a Java/Kotlin JVM target mismatch in old plugins pass as a warning ----
gp = root / "gradle.properties"
with gp.open("a", encoding="utf-8") as f:
    f.write("\nkotlin.jvm.target.validation.mode=warning\n")

print("Android project patched.")
