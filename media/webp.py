"""Turns the video into an animated WebP, which GitHub plays right in a README."""

import subprocess
import sys

from PIL import Image

W, H, FPS = 1320, 930, 20
source, target = sys.argv[1:]
ffmpeg = subprocess.Popen(
    ["ffmpeg", "-v", "error", "-i", source, "-vf", f"fps={FPS},scale={W}:{H}:flags=lanczos", "-f", "rawvideo", "-pix_fmt", "rgb24", "-"],
    stdout=subprocess.PIPE,
)


def frames():
    while data := ffmpeg.stdout.read(W * H * 3):
        yield Image.frombytes("RGB", (W, H), data)


rest = frames()
next(rest).save(target, save_all=True, append_images=rest, duration=1000 // FPS, loop=0, quality=70, method=3)
