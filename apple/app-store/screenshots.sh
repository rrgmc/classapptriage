#!/bin/bash
# Takes the pictures for the Mac App Store from a debug build, in both languages.
#
#   bash apple/app-store/screenshots.sh "<path of the debug .app>"
#
# The app runs with its invented server, so every school, person and message is invented. Its windows stay out
# of sight. Each picture is 2880x1800 without transparency, with the window on a plain background. Needs ffmpeg,
# and a screen with the double resolution of a Mac display.

set -euo pipefail

APP=$1
PROGRAM="$APP/Contents/MacOS/$(basename "$APP" .app)"
FOLDER=$(cd "$(dirname "$0")" && pwd)/screenshots
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

picture() { # <language> <region> <name> <arguments of the app>
    local language=$1 region=$2 name=$3
    shift 3
    local window="$WORK/$language-$name.png"
    "$PROGRAM" -AppleLanguages "($language)" -AppleLocale "$region" --invented --picture --active --demo-rules \
        "--data=store-$language-$name" --wait=3 "$@" > "$window"
    mkdir -p "$FOLDER/$language"
    ffmpeg -v error -y -f lavfi -i "color=0x14406B:size=2880x1800" -i "$window" \
        -filter_complex "[0]format=rgb24[back];[back][1]overlay=(W-w)/2:(H-h)/2:format=rgb" \
        -frames:v 1 -update 1 -pix_fmt rgb24 "$FOLDER/$language/$name.png"
}

pictures() { # <language> <region> <inbox> <trip> <poll> <moment> <menu>
    picture "$1" "$2" 1-message --size=1280x800 "--inbox=$3" "--message=$4"
    picture "$1" "$2" 2-routine --size=1280x800 "--inbox=$3" --mailbox=routine "--message=$7"
    picture "$1" "$2" 3-poll --size=1280x800 "--inbox=$3" "--message=$5"
    picture "$1" "$2" 4-moments --size=1280x800 "--inbox=$3" --mailbox=moments "--moment=$6"
    picture "$1" "$2" 5-rules --settings=1
}

# The ids are in TriageKit/Sources/InventedClassApp/Resources/demo/content.json.
pictures en-US en_US 102 2005 2006 3101 2003 &
english=$!
pictures pt-BR pt_BR 101 1002 1003 3001 1004
wait "$english"
