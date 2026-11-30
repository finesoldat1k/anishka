#!/usr/bin/env python3
"""Check window creation and rendering in every quadrant under xvfb-run."""

import argparse
import ctypes
import ctypes.util
import os
from pathlib import Path
import re
import signal
import shlex
import subprocess
import sys


def check_rendering(window_id, width, height):
    """Read pixels without extra screenshot dependencies or saved user data."""
    x11 = ctypes.CDLL(ctypes.util.find_library("X11"))
    x11.XOpenDisplay.argtypes = [ctypes.c_char_p]
    x11.XOpenDisplay.restype = ctypes.c_void_p
    x11.XGetImage.argtypes = [
        ctypes.c_void_p, ctypes.c_ulong, ctypes.c_int, ctypes.c_int,
        ctypes.c_uint, ctypes.c_uint, ctypes.c_ulong, ctypes.c_int,
    ]
    x11.XGetImage.restype = ctypes.c_void_p
    x11.XGetPixel.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_int]
    x11.XGetPixel.restype = ctypes.c_ulong
    x11.XDestroyImage.argtypes = [ctypes.c_void_p]
    x11.XCloseDisplay.argtypes = [ctypes.c_void_p]
    display = x11.XOpenDisplay(None)
    if not display:
        raise RuntimeError("Cannot open the X11 display for rendering checks")
    image = None
    try:
        # XGetImage: all color planes, ZPixmap.
        image = x11.XGetImage(display, window_id, 0, 0, width, height, ctypes.c_ulong(-1), 2)
        if not image:
            raise RuntimeError("Cannot capture the application window")
        for row in range(2):
            for column in range(2):
                painted = 0
                samples = 16
                for y in range(samples):
                    for x in range(samples):
                        px = int(width * (column + (x + 0.5) / samples) / 2)
                        py = int(height * (row + (y + 0.5) / samples) / 2)
                        # The app background is dark but nonblack; the broken
                        # compositor leaves three quadrants completely black.
                        if x11.XGetPixel(image, px, py) & 0xFFFFFF:
                            painted += 1
                coverage = painted / (samples * samples)
                if coverage < 0.5:
                    raise RuntimeError(
                        f"Content is missing from quadrant ({column}, {row}): "
                        f"{coverage:.0%} painted. Check flutter/flutter#195885."
                    )
                print(f"Quadrant ({column}, {row}): {coverage:.0%} painted")
    finally:
        if image:
            x11.XDestroyImage(image)
        x11.XCloseDisplay(display)


arguments = argparse.ArgumentParser(description=__doc__)
arguments.add_argument("executable", type=Path)
arguments.add_argument("--force-shader", action="store_true")
args = arguments.parse_args()
executable = args.executable.resolve()
environment = os.environ | {
    "GDK_BACKEND": "x11",
    "LIBGL_ALWAYS_SOFTWARE": "1",
    "APPIMAGE_EXTRACT_AND_RUN": "1",
    "LC_ALL": "C.UTF-8",
    "LANG": "C.UTF-8",
}
if args.force_shader:
    override = executable.parent / "test-force-shader.so"
    flags = shlex.split(subprocess.check_output(
        ["pkg-config", "--cflags", "--libs", "epoxy"], text=True,
    ))
    subprocess.run([
        "cc", "-shared", "-fPIC", str(Path(__file__).with_name("force_shader_compositor.c")),
        "-o", str(override), *flags,
    ], check=True)
    environment["LD_PRELOAD"] = str(override)
process = subprocess.Popen(
    [str(executable)],
    env=environment,
    stdout=subprocess.PIPE,
    stderr=subprocess.STDOUT,
    text=True,
    start_new_session=True,
)
try:
    try:
        output = process.communicate(timeout=8)[0]
        raise RuntimeError(f"Application exited with {process.returncode}:\n{output}")
    except subprocess.TimeoutExpired:
        windows = subprocess.check_output(
            ["xwininfo", "-root", "-tree"], env=environment, text=True
        )
        window = re.search(r'(0x[0-9a-f]+) "анишка".*? (\d+)x(\d+)\+', windows)
        if not window:
            raise RuntimeError(f"Application window was not created:\n{windows}")
        check_rendering(int(window[1], 16), int(window[2]), int(window[3]))
        print(f"Window created successfully: {executable.name}")
finally:
    if process.poll() is None:
        os.killpg(process.pid, signal.SIGTERM)
    try:
        output = process.communicate(timeout=5)[0]
    except subprocess.TimeoutExpired:
        os.killpg(process.pid, signal.SIGKILL)
        output = process.communicate()[0]
    print(output)
if args.force_shader and "anishka-test: forcing NVIDIA shader compositor" not in output:
    sys.exit("The shader compositor test override was not loaded")
