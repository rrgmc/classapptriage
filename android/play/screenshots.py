"""Takes the phone pictures for Google Play on a running emulator, in both languages.

    python3 android/play/screenshots.py <serial> <release.apk>

They show the demo of the app, so every school, person and message is invented. The bar of the demo is at the
bottom of the screen, below the part that the pictures keep. The emulator gets its own size back at the end.
The app must not be installed there before. Needs adb and ffmpeg on the PATH.
"""

import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ElementTree
from pathlib import Path

PACKAGE = "com.rrgmc.classapptriage"
WIDTH, HEIGHT = 1080, 1920
DEMO_BAR = 290  # pixels below the picture, enough for the bar with two lines
DEMO_MODE = "am broadcast -a com.android.systemui.demo -e command"  # of the status bar
FOLDER = Path(__file__).resolve().parent / "screenshots"
# What to tap: the texts of the app and of demo/content.json.
TEXTS = {
    "en-US": {
        "demo": "Try the demo", "note": "Demo: ", "important": "Important (", "routine": "Routine (", "back": "Back",
        "trip": "Field trip to the park", "poll": "Poll: which day", "rules": "Rules", "moments": "Moments",
    },
    "pt-BR": {
        "demo": "Ver a demonstração", "note": "Demonstração: ", "important": "Importantes (", "routine": "Rotina (",
        "back": "Voltar", "trip": "Passeio ao parque", "poll": "Enquete: qual dia", "rules": "Regras",
        "moments": "Momentos",
    },
}

serial, apk = sys.argv[1:]
if not serial.startswith("emulator-"):
    sys.exit("Only an emulator: this changes the settings of the device.")


def adb(*args, text=True):
    return subprocess.run(["adb", "-s", serial, *args], check=True, capture_output=True, text=text).stdout


def shell(command):
    return adb("shell", command)


def find(start):
    """The bounds of the first thing on the screen whose text or description begins with `start`."""
    for _ in range(15):
        shell("uiautomator dump /sdcard/window.xml")
        for node in ElementTree.fromstring(shell("cat /sdcard/window.xml")).iter("node"):
            if any(node.get(name, "").startswith(start) for name in ("text", "content-desc")):
                return [int(number) for number in re.findall(r"\d+", node.get("bounds"))]
        time.sleep(0.5)
    texts = [node.get("text") for node in ElementTree.fromstring(shell("cat /sdcard/window.xml")).iter("node")]
    sys.exit(f"Not on the screen: {start}. It has: {[text for text in texts if text]}")


def tap(start):
    left, top, right, bottom = find(start)
    shell(f"input tap {(left + right) // 2} {(top + bottom) // 2}")
    time.sleep(1.5)


def picture(language, name):
    (FOLDER / language).mkdir(parents=True, exist_ok=True)
    # Google Play wants no transparency: rgb24.
    subprocess.run(
        ["ffmpeg", "-v", "error", "-y", "-f", "png_pipe", "-i", "-", "-vf", f"crop={WIDTH}:{HEIGHT}:0:0",
         "-pix_fmt", "rgb24", "-frames:v", "1", "-update", "1", str(FOLDER / language / f"{name}.png")],
        input=adb("exec-out", "screencap", "-p", text=False), check=True)


def take(language):
    texts = TEXTS[language]
    shell(f"pm clear {PACKAGE}")
    # Without notifications and without the question about them: the demo sends one after 30 seconds.
    shell(f"pm revoke {PACKAGE} android.permission.POST_NOTIFICATIONS")
    shell(f"pm set-permission-flags {PACKAGE} android.permission.POST_NOTIFICATIONS user-fixed")
    shell(f"cmd locale set-app-locales {PACKAGE} --locales {language}")
    shell(f"monkey -p {PACKAGE} -c android.intent.category.LAUNCHER 1")
    tap(texts["demo"])
    # The bar of the demo starts a little above its text.
    if find(texts["note"])[1] < HEIGHT + 40:
        sys.exit("The bar of the demo is inside the picture: make the screen higher")
    tap(texts["important"])
    picture(language, "1-important")
    tap(texts["routine"])
    picture(language, "2-routine")
    tap(texts["important"])
    tap(texts["trip"])
    picture(language, "3-message")
    tap(texts["back"])
    tap(texts["poll"])
    picture(language, "4-poll")
    tap(texts["back"])
    tap(texts["rules"])
    picture(language, "5-rules")
    tap(texts["back"])
    tap(texts["moments"])
    picture(language, "6-moments")


if PACKAGE in shell("pm list packages").replace("package:", "").split():
    sys.exit(f"{PACKAGE} is already installed there")
# As a copy from Google Play, which shows no notice of a new version.
adb("install", "-i", "com.android.vending", apk)
try:
    # A status bar without the state of this emulator.
    shell("settings put global sysui_demo_allowed 1")
    shell(f"wm size {WIDTH}x{HEIGHT + DEMO_BAR}")
    shell(f"{DEMO_MODE} enter; {DEMO_MODE} clock -e hhmm 0900")
    shell(f"{DEMO_MODE} battery -e level 100 -e plugged false; {DEMO_MODE} network -e wifi show -e level 4 -e mobile hide")
    time.sleep(2)
    for language in TEXTS:
        take(language)
finally:
    shell(f"{DEMO_MODE} exit")
    shell("wm size reset")
    adb("uninstall", PACKAGE)
