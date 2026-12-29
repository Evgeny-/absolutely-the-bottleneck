#!/bin/bash
# Draws the pictures and the video for the README, with made-up projects.
# Needs ffmpeg and uv (for Pillow, which saves the animated WebP).
set -euo pipefail
cd "$(dirname "$0")/.."

mkdir -p build
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos14" Sources/*.swift -o build/demo
build/demo --demo media

build/demo --demo-video |
	ffmpeg -y -v error -f rawvideo -pix_fmt rgba -s 1760x1240 -r 30 -i - \
		-c:v libx264 -crf 17 -preset medium -pix_fmt yuv420p -movflags +faststart media/demo.mp4
uv run --quiet --with pillow python3 media/webp.py media/demo.mp4 media/demo.webp
rm build/demo
ls -lh media
