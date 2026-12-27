#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
python3 tools/check.py --video
python3 tools/render.py
mkdir -p previews
for name in home lagoon violet moonlight favorites tangerine page2 page3; do
    cp "build/frames/$name.png" previews/
done
ffmpeg -v error -y -framerate 24 -start_number 1 -i build/frames/clip%03d.png -frames:v 360 \
    -c:v libx264 -crf 16 -pix_fmt yuv420p -movflags +faststart previews/Nightwave.mp4
