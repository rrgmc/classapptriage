#!/bin/bash
# Makes the icon and the banners for Google Play again. Needs rsvg-convert and ffmpeg.

set -euo pipefail
cd "$(dirname "$0")"

# Google Play rounds the corners itself, so this copy of the icon has none.
sed 's/ rx="16"//' ../../docs/icon.svg | rsvg-convert -w 512 -h 512 -o icon-512.png

for language in en-US pt-BR; do
    name=$(cat "listing/$language/title.txt")
    first=${name%% *}
    mkdir -p "graphics/$language"
    # Google Play wants no transparency: rgb24.
    sed -e "s/>NAME_1</>$first</" -e "s/>NAME_2</>${name#* }</" feature-graphic.svg | rsvg-convert -w 1024 -h 500 |
        ffmpeg -v error -y -f png_pipe -i - -pix_fmt rgb24 -update 1 -frames:v 1 "graphics/$language/feature-graphic.png"
done
